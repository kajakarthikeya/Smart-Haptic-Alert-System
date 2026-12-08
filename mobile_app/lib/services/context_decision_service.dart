import '../models/operating_mode.dart';
import '../models/sound_category.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';

/// Context Decision Outcome evaluating sound, priority, and whether to trigger vibration.
class DecisionResult {
  final String soundId;
  final AlertPriority priority;
  final bool shouldAlert;
  final bool shouldVibrate;
  final bool isDebounced;
  final String reason;

  const DecisionResult({
    required this.soundId,
    required this.priority,
    required this.shouldAlert,
    required this.shouldVibrate,
    this.isDebounced = false,
    required this.reason,
  });

  @override
  String toString() =>
      'DecisionResult(soundId: $soundId, priority: ${priority.displayName}, alert: $shouldAlert, vibrate: $shouldVibrate, debounced: $isDebounced, reason: $reason)';
}

/// Evaluates detected sounds against active operating context, confidence thresholds,
/// and per-sound cooldown history to prioritize critical sounds and prevent duplicate alerts.
///
/// Context Prioritization Matrix:
/// - **HOME MODE**:
///   - Fire Alarm (`fire_alarm`): CRITICAL (always alerts)
///   - Emergency Siren (`ambulance`): CRITICAL (always alerts)
///   - Doorbell (`doorbell`): HIGH
///   - Dog Barking (`dog_bark`): MEDIUM
///   - Vehicle Horn (`car_horn`): LOW (suppressed inside home)
/// - **ROAD MODE**:
///   - Emergency Siren (`ambulance`): CRITICAL (always alerts)
///   - Vehicle Horn (`car_horn`): CRITICAL (always alerts)
///   - Fire Alarm (`fire_alarm`): CRITICAL (always alerts)
///   - Dog Barking (`dog_bark`): LOW
///   - Doorbell (`doorbell`): INFO (suppressed on road)
/// - **OFFICE MODE**:
///   - Fire Alarm (`fire_alarm`): CRITICAL (always alerts)
///   - Emergency Siren (`ambulance`): CRITICAL (always alerts)
///   - Doorbell (`doorbell`): MEDIUM
///   - Vehicle Horn (`car_horn`): LOW (suppressed inside office)
///   - Dog Barking (`dog_bark`): INFO (suppressed inside office)
class ContextDecisionService {
  static const Duration criticalCooldown = Duration(milliseconds: 1200);
  static const Duration standardCooldown = Duration(milliseconds: 1500);

  final Map<String, DateTime> _lastVibratedAtBySound = {};
  String? _lastEvaluatedSoundId;

  /// Canonical priority lookup shared across the decision engine and UI.
  static AlertPriority getPriorityForMode(String soundId, OperatingMode mode) {
    switch (mode) {
      case OperatingMode.home:
        switch (soundId) {
          case AppConstants.soundFireAlarm:
            return AlertPriority.critical;
          case AppConstants.soundAmbulance:
            return AlertPriority.critical;
          case AppConstants.soundDoorbell:
            return AlertPriority.high;
          case AppConstants.soundDogBark:
            return AlertPriority.medium;
          case AppConstants.soundCarHorn:
            return AlertPriority.low;
          default:
            return AlertPriority.info;
        }

      case OperatingMode.road:
        switch (soundId) {
          case AppConstants.soundAmbulance:
            return AlertPriority.critical;
          case AppConstants.soundCarHorn:
            return AlertPriority.critical;
          case AppConstants.soundFireAlarm:
            return AlertPriority.critical;
          case AppConstants.soundDogBark:
            return AlertPriority.low;
          case AppConstants.soundDoorbell:
            return AlertPriority.info;
          default:
            return AlertPriority.info;
        }

      case OperatingMode.office:
        switch (soundId) {
          case AppConstants.soundFireAlarm:
            return AlertPriority.critical;
          case AppConstants.soundAmbulance:
            return AlertPriority.critical;
          case AppConstants.soundDoorbell:
            return AlertPriority.medium;
          case AppConstants.soundCarHorn:
            return AlertPriority.low;
          case AppConstants.soundDogBark:
            return AlertPriority.info;
          default:
            return AlertPriority.info;
        }
    }
  }

  /// Canonical mode suppression lookup shared across the decision engine and UI.
  static bool isSuppressedInMode(String soundId, OperatingMode mode) {
    switch (mode) {
      case OperatingMode.home:
        return soundId == AppConstants.soundCarHorn;
      case OperatingMode.road:
        return soundId == AppConstants.soundDoorbell;
      case OperatingMode.office:
        return soundId == AppConstants.soundDogBark || soundId == AppConstants.soundCarHorn;
    }
  }

  /// Evaluate sound classification against context mode and confidence threshold.
  DecisionResult evaluate({
    required String soundId,
    required double confidence,
    required OperatingMode mode,
    required double confidenceThreshold,
    bool isVibrationEnabled = true,
    AlertPriority? customPriorityOverride,
  }) {
    AppLogger.context('Current mode: ${mode.displayName} (evaluating $soundId @ ${(confidence * 100).toStringAsFixed(1)}%).');

    // 1. Confidence threshold gating
    if (confidence < confidenceThreshold) {
      return DecisionResult(
        soundId: soundId,
        priority: AlertPriority.info,
        shouldAlert: false,
        shouldVibrate: false,
        reason:
            'Confidence ${(confidence * 100).toStringAsFixed(1)}% below threshold ${(confidenceThreshold * 100).toInt()}%',
      );
    }

    // 2. Compute context-aware priority (respects user-configured priority for custom sounds)
    final isCustomSound = customPriorityOverride != null;
    final priority = customPriorityOverride ?? getPriorityForMode(soundId, mode);
    AppLogger.priority('Alert priority: ${priority.displayName.toUpperCase()} for $soundId in ${mode.displayName}.');

    // 3. Context filtering (CRITICAL alerts and user custom alerts are never suppressed)
    final isSuppressedInContext =
        !isCustomSound && isSuppressedInMode(soundId, mode) && priority != AlertPriority.critical;

    // 4. Per-sound cooldown to prevent duplicate alerts without blocking sound changes.
    // Whenever the detected sound switches to a different category, clear previous
    // cooldowns so continuous sound changes generate immediate vibration feedback.
    if (_lastEvaluatedSoundId != null && _lastEvaluatedSoundId != soundId) {
      _lastVibratedAtBySound.remove(soundId);
      _lastVibratedAtBySound.remove(_lastEvaluatedSoundId);
    }

    final now = DateTime.now();
    final cooldown = priority == AlertPriority.critical ? criticalCooldown : standardCooldown;
    final lastTime = _lastVibratedAtBySound[soundId];
    final bool isWithinCooldown = lastTime != null && now.difference(lastTime) < cooldown;

    final bool shouldAlert = !isSuppressedInContext || priority == AlertPriority.critical;
    final bool shouldVibrate = isVibrationEnabled &&
        shouldAlert &&
        !isWithinCooldown &&
        priority != AlertPriority.info;

    if (shouldVibrate) {
      _lastVibratedAtBySound[soundId] = now;
      _lastEvaluatedSoundId = soundId;
    }

    String reason;
    if (isSuppressedInContext) {
      reason = 'Sound $soundId suppressed in ${mode.displayName} to avoid distraction';
    } else if (isWithinCooldown) {
      reason = 'Continuous $soundId detected (cooldown active to prevent duplicate vibration)';
    } else {
      reason = 'Alert triggered with ${priority.displayName} priority in ${mode.displayName}';
    }

    return DecisionResult(
      soundId: soundId,
      priority: priority,
      shouldAlert: shouldAlert,
      shouldVibrate: shouldVibrate,
      isDebounced: isWithinCooldown,
      reason: reason,
    );
  }

  void resetHistory() {
    _lastVibratedAtBySound.clear();
    _lastEvaluatedSoundId = null;
  }
}
