import '../models/operating_mode.dart';
import '../models/sound_category.dart';
import '../utils/app_constants.dart';

/// Context Decision Outcome evaluating sound, priority, and whether to trigger vibration.
class DecisionResult {
  final String soundId;
  final AlertPriority priority;
  final bool shouldAlert;
  final bool shouldVibrate;
  final String reason;

  const DecisionResult({
    required this.soundId,
    required this.priority,
    required this.shouldAlert,
    required this.shouldVibrate,
    required this.reason,
  });

  @override
  String toString() =>
      'DecisionResult(soundId: $soundId, priority: ${priority.displayName}, alert: $shouldAlert, vibrate: $shouldVibrate, reason: $reason)';
}

/// Evaluates detected sounds against active operating context, confidence thresholds,
/// and recent detection history to prioritize critical sounds and prevent vibration fatigue.
///
/// Context Prioritization Logic:
/// - **Home Mode**:
///   - Prioritizes Doorbell, Fire Alarm, and Emergency Sirens.
///   - Reduces alerts for less important sounds (e.g. outside car horns).
/// - **Road Mode**:
///   - Highest priority to Ambulance Siren and Car Horns for traffic safety.
///   - Suppresses indoor sounds (e.g. doorbells) to avoid road distractions.
/// - **Office Mode**:
///   - Prioritizes Fire Alarm, Emergency Sirens, and workplace Doorbell chimes.
///   - Suppresses barking and outdoor traffic sounds to avoid workplace disruptions.
class ContextDecisionService {
  String? _lastVibratedSoundId;
  DateTime? _lastVibratedTime;
  static const Duration _debounceInterval = Duration(seconds: 4);

  /// Evaluate sound classification against context mode and confidence threshold
  DecisionResult evaluate({
    required String soundId,
    required double confidence,
    required OperatingMode mode,
    required double confidenceThreshold,
    bool isVibrationEnabled = true,
  }) {
    // 1. Check confidence threshold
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

    // 2. Compute Context-Aware Priority
    final priority = _computePriority(soundId, mode);

    // 3. Determine Mode-Specific Filtering
    final isSuppressedInContext = _isSuppressedInMode(soundId, mode);

    // 4. Check for repetitive vibration fatigue (debounce window)
    final now = DateTime.now();
    bool isWithinDebounceWindow = false;
    if (_lastVibratedSoundId == soundId && _lastVibratedTime != null) {
      if (now.difference(_lastVibratedTime!) < _debounceInterval) {
        isWithinDebounceWindow = true;
      }
    }

    // Determine alert and vibration eligibility
    final bool shouldAlert = !isSuppressedInContext || priority == AlertPriority.critical;
    final bool shouldVibrate = isVibrationEnabled &&
        shouldAlert &&
        !isWithinDebounceWindow &&
        priority != AlertPriority.info;

    if (shouldVibrate) {
      _lastVibratedSoundId = soundId;
      _lastVibratedTime = now;
    }

    String reason;
    if (isSuppressedInContext) {
      reason = 'Sound $soundId suppressed in ${mode.displayName} to avoid unnecessary distraction';
    } else if (isWithinDebounceWindow) {
      reason = 'Continuous $soundId detected (vibration debounced to prevent tactile fatigue)';
    } else {
      reason = 'Alert triggered with ${priority.displayName} priority in ${mode.displayName}';
    }

    return DecisionResult(
      soundId: soundId,
      priority: priority,
      shouldAlert: shouldAlert,
      shouldVibrate: shouldVibrate,
      reason: reason,
    );
  }

  /// Calculates priority mapping based on operating mode
  AlertPriority _computePriority(String soundId, OperatingMode mode) {
    switch (mode) {
      case OperatingMode.home:
        switch (soundId) {
          case AppConstants.soundFireAlarm:
            return AlertPriority.critical;
          case AppConstants.soundAmbulance:
            return AlertPriority.critical;
          case AppConstants.soundDoorbell:
            return AlertPriority.high; // Prioritized in Home
          case AppConstants.soundDogBark:
            return AlertPriority.medium;
          case AppConstants.soundCarHorn:
            return AlertPriority.low; // Demoted inside Home
          default:
            return AlertPriority.info;
        }

      case OperatingMode.road:
        switch (soundId) {
          case AppConstants.soundAmbulance:
            return AlertPriority.critical; // Critical traffic warning
          case AppConstants.soundCarHorn:
            return AlertPriority.critical; // Critical hazard alert
          case AppConstants.soundFireAlarm:
            return AlertPriority.critical;
          case AppConstants.soundDogBark:
            return AlertPriority.low;
          case AppConstants.soundDoorbell:
            return AlertPriority.info; // Irrelevant on road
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
            return AlertPriority.medium; // Office meeting room / visitor chime
          case AppConstants.soundCarHorn:
            return AlertPriority.low; // Demoted inside Office
          case AppConstants.soundDogBark:
            return AlertPriority.info; // Suppressed inside Office
          default:
            return AlertPriority.info;
        }
    }
  }

  /// Determines if a sound category should be filtered/suppressed in a given mode
  bool _isSuppressedInMode(String soundId, OperatingMode mode) {
    switch (mode) {
      case OperatingMode.home:
        // Do not vibrate for distant car horns inside the home
        return soundId == AppConstants.soundCarHorn;

      case OperatingMode.road:
        // Do not vibrate for indoor doorbells while navigating traffic
        return soundId == AppConstants.soundDoorbell;

      case OperatingMode.office:
        // Do not vibrate for outdoor barking or car horns during workplace focus
        return soundId == AppConstants.soundDogBark || soundId == AppConstants.soundCarHorn;
    }
  }

  void resetHistory() {
    _lastVibratedSoundId = null;
    _lastVibratedTime = null;
  }
}
