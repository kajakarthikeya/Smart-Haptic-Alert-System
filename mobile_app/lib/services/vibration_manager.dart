import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import '../models/sound_category.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';
import '../utils/vibration_patterns.dart';

/// Outcome of a vibration dispatch request.
class VibrationResult {
  final bool success;
  final String soundId;
  final AlertPriority priority;
  final String message;
  final int durationMs;
  final String backendUsed;

  const VibrationResult({
    required this.success,
    required this.soundId,
    required this.priority,
    required this.message,
    this.durationMs = 0,
    this.backendUsed = 'none',
  });

  @override
  String toString() =>
      'VibrationResult(success: $success, soundId: $soundId, priority: ${priority.displayName}, backend: $backendUsed, durationMs: $durationMs, message: $message)';
}

/// Centralized VibrationManager responsible for ALL device vibration operations.
///
/// Handles:
/// - Initialization & persistent settings loading.
/// - Hardware capability probing (native Android VibratorManager + `vibration` plugin).
/// - Distinct pattern selection for supported sound classes.
/// - Priority preemption (CRITICAL alerts interrupt lower-priority patterns).
/// - Cooldown and duplicate vibration suppression (per sound category).
/// - Safe cancellation of previous patterns with race-free operation tokens.
/// - Detailed error handling and structured `[Vibration]` logging.
class VibrationManager {
  static const String _keyVibrationEnabled = 'setting_vibration_enabled';
  static const String _keyDurationMultiplier = 'setting_duration_multiplier';
  static const MethodChannel _nativeChannel = MethodChannel('com.smarthaptic.alert/vibration');

  static const Duration defaultCriticalCooldown = Duration(milliseconds: 1200);
  static const Duration defaultStandardCooldown = Duration(milliseconds: 1500);

  bool _isInitialized = false;
  bool _isEnabled = true;
  double _durationMultiplier = 1.0;

  // Hardware capabilities
  bool _hasVibrator = false;
  bool _hasAmplitudeControl = false;
  bool _hasCustomVibrationsSupport = false;
  bool _nativeChannelAvailable = false;
  String? _lastError;

  // Active execution state
  bool _isCurrentlyVibrating = false;
  AlertPriority? _activePriority;
  String? _activeSoundId;
  int _activeOperationId = 0;
  Timer? _completionTimer;

  // Per-sound cooldown tracking to prevent uncontrolled duplicate vibrations
  final Map<String, DateTime> _lastVibratedAtBySound = {};
  String? _lastSoundId;

  bool get isInitialized => _isInitialized;
  bool get isEnabled => _isEnabled;
  double get durationMultiplier => _durationMultiplier;
  bool get hasVibrator => _hasVibrator;
  bool get hasAmplitudeControl => _hasAmplitudeControl;
  bool get hasCustomVibratorSupport => _hasCustomVibrationsSupport;
  bool get isCurrentlyVibrating => _isCurrentlyVibrating;
  bool get nativeChannelAvailable => _nativeChannelAvailable;
  AlertPriority? get activePriority => _activePriority;
  String? get lastError => _lastError;

  /// Initialize preferences and probe actual device vibration hardware.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isEnabled = prefs.getBool(_keyVibrationEnabled) ?? true;
      _durationMultiplier = (prefs.getDouble(_keyDurationMultiplier) ?? 1.0).clamp(0.5, 2.0);
    } catch (e) {
      AppLogger.vibration('Preferences load warning: $e');
    }

    await refreshCapabilities();
    _isInitialized = true;
  }

  /// Query real hardware capabilities from Android native channel and `vibration` plugin.
  Future<void> refreshCapabilities() async {
    _lastError = null;

    // 1. Probe native Android VibratorManager / Vibrator channel
    try {
      final caps = await _nativeChannel.invokeMapMethod<String, dynamic>('getCapabilities');
      if (caps != null) {
        _nativeChannelAvailable = true;
        _hasVibrator = caps['hasVibrator'] as bool? ?? false;
        _hasAmplitudeControl = caps['hasAmplitudeControl'] as bool? ?? false;
        _hasCustomVibrationsSupport = caps['hasCustomVibrationsSupport'] as bool? ?? _hasVibrator;
        AppLogger.vibration(
          'Native hardware capabilities: hasVibrator=$_hasVibrator, amplitude=$_hasAmplitudeControl, custom=$_hasCustomVibrationsSupport, sdk=${caps['sdkInt']}',
        );
        return;
      }
    } on MissingPluginException {
      _nativeChannelAvailable = false;
    } catch (e) {
      _nativeChannelAvailable = false;
      AppLogger.vibration('Native capability probe failed: $e');
    }

    // 2. Fallback to `vibration` plugin checks
    try {
      _hasVibrator = await Vibration.hasVibrator();
      _hasAmplitudeControl = await Vibration.hasAmplitudeControl();
      _hasCustomVibrationsSupport = await Vibration.hasCustomVibrationsSupport();
      AppLogger.vibration(
        'Plugin capabilities: hasVibrator=$_hasVibrator, amplitude=$_hasAmplitudeControl, custom=$_hasCustomVibrationsSupport',
      );
    } on MissingPluginException {
      // Headless unit test environment without native plugin registration
      _hasVibrator = true;
      _hasAmplitudeControl = false;
      _hasCustomVibrationsSupport = true;
      AppLogger.vibration('Running in headless/test mode without native vibration plugin.');
    } catch (e) {
      _hasVibrator = false;
      _hasAmplitudeControl = false;
      _hasCustomVibrationsSupport = false;
      _lastError = 'Vibration capability check error: $e';
      AppLogger.vibration(_lastError!);
    }
  }

  Future<void> setEnabled(bool enabled) async {
    _isEnabled = enabled;
    if (!enabled) {
      await cancel();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyVibrationEnabled, enabled);
    } catch (e) {
      AppLogger.vibration('Failed to persist enabled state: $e');
    }
    AppLogger.vibration('Master vibration ${enabled ? "ENABLED" : "DISABLED"}.');
  }

  Future<void> setDurationMultiplier(double multiplier) async {
    _durationMultiplier = multiplier.clamp(0.5, 2.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyDurationMultiplier, _durationMultiplier);
    } catch (e) {
      AppLogger.vibration('Failed to persist duration multiplier: $e');
    }
    AppLogger.vibration('Duration multiplier updated to ${_durationMultiplier.toStringAsFixed(2)}x.');
  }

  /// Trigger vibration for a detected environmental sound with priority, cooldown,
  /// and duplicate suppression enforcement.
  Future<VibrationResult> vibrateForSound(
    String soundId, {
    AlertPriority? priority,
    bool bypassCooldown = false,
  }) async {
    final effectivePriority = priority ?? SoundCategory.get(soundId).defaultPriority;
    final pattern = VibrationPatterns.getPattern(soundId);

    if (!_isEnabled) {
      const msg = 'Vibration skipped: haptic feedback disabled by user.';
      AppLogger.vibration(msg);
      return VibrationResult(
        success: false,
        soundId: soundId,
        priority: effectivePriority,
        message: msg,
      );
    }

    if (!_isInitialized) {
      await init();
    }

    // Re-check capabilities if previously false (e.g., transient error)
    if (!_hasVibrator) {
      await refreshCapabilities();
      if (!_hasVibrator) {
        const msg = 'Operation failed: device reports no hardware vibrator.';
        _lastError = msg;
        AppLogger.vibration(msg);
        return VibrationResult(
          success: false,
          soundId: soundId,
          priority: effectivePriority,
          message: msg,
        );
      }
    }

    final now = DateTime.now();
    final isCritical = effectivePriority == AlertPriority.critical;

    // Switching to a different sound resets cooldown so rapid transitions always vibrate immediately.
    if (_lastSoundId != null && _lastSoundId != soundId) {
      _lastVibratedAtBySound.remove(soundId);
      _lastVibratedAtBySound.remove(_lastSoundId);
    }

    // Cooldown / duplicate suppression (critical alerts use shorter emergency cooldown
    // and are never suppressed by other categories' cooldowns).
    if (!bypassCooldown) {
      final lastTime = _lastVibratedAtBySound[soundId];
      final cooldown = isCritical ? defaultCriticalCooldown : defaultStandardCooldown;
      if (lastTime != null && now.difference(lastTime) < cooldown) {
        final remainingMs = (cooldown - now.difference(lastTime)).inMilliseconds;
        final msg = 'Duplicate $soundId vibration suppressed (cooldown ${remainingMs}ms remaining).';
        AppLogger.vibration(msg);
        return VibrationResult(
          success: false,
          soundId: soundId,
          priority: effectivePriority,
          message: msg,
        );
      }
    }

    // Priority preemption check if motor is currently busy.
    // Whenever a different sound arrives, allow immediate switching so continuous sound
    // changes generate immediate vibrations; only defer same-sound lower priority repeats.
    if (_isCurrentlyVibrating && _activePriority != null) {
      final bool isDifferentSound = _activeSoundId != null && _activeSoundId != soundId;
      if (!isDifferentSound && effectivePriority.index > _activePriority!.index) {
        final msg =
            'Lower priority ${effectivePriority.displayName} ($soundId) deferred because ${_activePriority!.displayName} vibration is active.';
        AppLogger.vibration(msg);
        return VibrationResult(
          success: false,
          soundId: soundId,
          priority: effectivePriority,
          message: msg,
        );
      }
      AppLogger.vibration(
        'Preempting active ${_activePriority!.displayName} vibration for ${effectivePriority.displayName} ($soundId).',
      );
    }

    AppLogger.vibration(
      'Pattern selected for $soundId (${pattern.soundName}): ${pattern.description}',
    );

    final timings = VibrationPatterns.getScaledTimings(
      soundId,
      multiplier: _durationMultiplier,
    );
    final intensities = VibrationPatterns.getIntensities(soundId);

    final result = await _dispatchPattern(
      soundId: soundId,
      priority: effectivePriority,
      timings: timings,
      intensities: intensities,
      isCritical: isCritical,
    );

    if (result.success) {
      _lastVibratedAtBySound[soundId] = now;
      _lastSoundId = soundId;
    }
    return result;
  }

  /// Play a manual test pattern for a specific sound category (bypasses cooldown).
  Future<VibrationResult> testPattern(String soundId) async {
    final category = SoundCategory.get(soundId);
    final timings = VibrationPatterns.getScaledTimings(
      soundId,
      multiplier: _durationMultiplier,
    );
    final intensities = VibrationPatterns.getIntensities(soundId);

    if (!_isInitialized) {
      await init();
    }

    AppLogger.vibration(
      'Manual pattern test requested for $soundId (${category.label}), timings=$timings.',
    );

    return _dispatchPattern(
      soundId: soundId,
      priority: category.defaultPriority,
      timings: timings,
      intensities: intensities,
      isCritical: category.defaultPriority == AlertPriority.critical,
    );
  }

  /// Play an unsaved or custom timing pattern directly from customization UI.
  Future<VibrationResult> testCustomTimings({
    required String label,
    required List<int> timings,
    required List<int> intensities,
    required AlertPriority priority,
  }) async {
    if (!_isInitialized) {
      await init();
    }
    final scaledTimings = _durationMultiplier == 1.0
        ? List<int>.from(timings)
        : timings.asMap().entries.map((entry) {
            if (entry.key == 0) return 0;
            return (entry.value * _durationMultiplier).round().clamp(50, 3000);
          }).toList();

    AppLogger.vibration(
      'Custom pattern test requested ($label, priority=${priority.displayName}), timings=$scaledTimings.',
    );

    return _dispatchPattern(
      soundId: label,
      priority: priority,
      timings: scaledTimings,
      intensities: intensities,
      isCritical: priority == AlertPriority.critical,
    );
  }

  /// Read-only diagnostic query of system ringer & audio mode (never modifies settings).
  Future<Map<String, dynamic>> getAudioRingerState() async {
    if (!_nativeChannelAvailable) {
      return const {'ringerMode': 'UNKNOWN', 'audioMode': 'MODE_NORMAL'};
    }
    try {
      final state = await _nativeChannel.invokeMapMethod<String, dynamic>('getAudioState');
      if (state != null) {
        AppLogger.audio(
          'System audio state (read-only): ringerMode=${state['ringerMode']}, audioMode=${state['audioMode']}, ringVol=${state['ringVolume']}, notifVol=${state['notificationVolume']}.',
        );
        return state;
      }
    } catch (e) {
      AppLogger.audio('Read-only audio state query warning: $e');
    }
    return const {'ringerMode': 'UNKNOWN', 'audioMode': 'MODE_NORMAL'};
  }

  /// Temporary/diagnostic hardware motor verification test (does not depend on sound detection).
  Future<VibrationResult> triggerDiagnosticTestVibration() async {
    return testRepeatedVibration();
  }

  /// Manual Test 1: Short single-pulse vibration (200 ms).
  Future<VibrationResult> testShortVibration() async {
    if (!_isInitialized) await init();
    AppLogger.vibration('Manual diagnostic SHORT vibration test (200ms).');
    return _dispatchDuration(durationMs: 200, amplitude: 220, label: 'short_test');
  }

  /// Manual Test 2: Long single-pulse vibration (1000 ms).
  Future<VibrationResult> testLongVibration() async {
    if (!_isInitialized) await init();
    AppLogger.vibration('Manual diagnostic LONG vibration test (1000ms).');
    return _dispatchDuration(durationMs: 1000, amplitude: 255, label: 'long_test');
  }

  /// Manual Test 3: Repeated emergency pulse vibration.
  Future<VibrationResult> testRepeatedVibration() async {
    if (!_isInitialized) await init();
    AppLogger.vibration('Manual diagnostic REPEATED vibration test.');
    return _dispatchPattern(
      soundId: AppConstants.soundFireAlarm,
      priority: AlertPriority.critical,
      timings: const [0, 350, 150, 350, 150, 350],
      intensities: const [0, 255, 0, 255, 0, 255],
      isCritical: true,
    );
  }

  Future<VibrationResult> _dispatchDuration({
    required int durationMs,
    required int amplitude,
    required String label,
  }) async {
    if (!_hasVibrator) {
      await refreshCapabilities();
      if (!_hasVibrator) {
        const msg = 'Operation failed: device reports no hardware vibrator.';
        _lastError = msg;
        AppLogger.vibration(msg);
        return VibrationResult(
          success: false,
          soundId: label,
          priority: AlertPriority.high,
          message: msg,
        );
      }
    }

    await cancel();
    final opId = ++_activeOperationId;
    _isCurrentlyVibrating = true;
    _activePriority = AlertPriority.high;
    _lastError = null;

    String backendUsed = 'none';
    bool dispatched = false;

    if (_nativeChannelAvailable) {
      try {
        final ok = await _nativeChannel.invokeMethod<bool>('vibrateDuration', {
          'durationMs': durationMs,
          'amplitude': amplitude,
          'isCritical': true,
        });
        if (ok == true) {
          dispatched = true;
          backendUsed = 'android_native_duration';
        }
      } catch (e) {
        AppLogger.vibration('Native duration vibration failed, falling back: $e');
      }
    }

    if (!dispatched) {
      try {
        if (_hasAmplitudeControl) {
          await Vibration.vibrate(duration: durationMs, amplitude: amplitude);
        } else {
          await Vibration.vibrate(duration: durationMs);
        }
        dispatched = true;
        backendUsed = 'vibration_plugin_duration';
      } on MissingPluginException {
        dispatched = false;
      } catch (e) {
        _lastError = 'Vibration plugin duration error: $e';
      }
    }

    if (!dispatched && _lastError == null) {
      try {
        await HapticFeedback.heavyImpact();
        dispatched = true;
        backendUsed = 'flutter_haptic_fallback';
      } catch (e) {
        _lastError = 'All vibration backends failed: $e';
      }
    }

    if (!dispatched) {
      _clearActiveStateIfCurrent(opId);
      final failMsg = _lastError ?? 'Duration vibration failed.';
      AppLogger.vibration('Operation failed: $failMsg');
      return VibrationResult(
        success: false,
        soundId: label,
        priority: AlertPriority.high,
        message: failMsg,
        durationMs: durationMs,
        backendUsed: backendUsed,
      );
    }

    _completionTimer?.cancel();
    _completionTimer = Timer(Duration(milliseconds: durationMs), () {
      _clearActiveStateIfCurrent(opId);
      AppLogger.vibration('Operation completed (op=$opId, label=$label, backend=$backendUsed).');
    });

    return VibrationResult(
      success: true,
      soundId: label,
      priority: AlertPriority.high,
      message: 'Vibration triggered ($backendUsed, ${durationMs}ms)',
      durationMs: durationMs,
      backendUsed: backendUsed,
    );
  }

  Future<VibrationResult> _dispatchPattern({
    required String soundId,
    required AlertPriority priority,
    required List<int> timings,
    required List<int> intensities,
    required bool isCritical,
  }) async {
    if (timings.isEmpty) {
      return VibrationResult(
        success: false,
        soundId: soundId,
        priority: priority,
        message: 'Operation failed: empty vibration pattern.',
      );
    }

    final opId = ++_activeOperationId;
    final totalMs = VibrationPatterns.totalDurationMs(timings);
    _isCurrentlyVibrating = true;
    _activePriority = priority;
    _activeSoundId = soundId;
    _lastError = null;

    AppLogger.vibration(
      'Request dispatched (op=$opId, sound=$soundId, priority=${priority.displayName}, totalMs=$totalMs).',
    );

    String backendUsed = 'none';
    bool dispatched = false;

    // Tier 1: Native Android VibratorManager / Vibrator with VibrationAttributes (USAGE_ALARM/ACCESSIBILITY)
    if (_nativeChannelAvailable) {
      try {
        final ok = await _nativeChannel.invokeMethod<bool>('vibratePattern', {
          'timings': timings,
          'amplitudes': intensities,
          'isCritical': isCritical,
        });
        if (ok == true) {
          dispatched = true;
          backendUsed = 'android_native';
        }
      } catch (e) {
        AppLogger.vibration('Native channel dispatch failed, falling back to vibration plugin: $e');
      }
    }

    // Tier 2: Flutter `vibration` plugin (supports custom pattern or duration fallback)
    if (!dispatched) {
      try {
        if (_hasCustomVibrationsSupport) {
          if (_hasAmplitudeControl && intensities.length == timings.length) {
            await Vibration.vibrate(pattern: timings, intensities: intensities);
          } else {
            await Vibration.vibrate(pattern: timings);
          }
          dispatched = true;
          backendUsed = 'vibration_plugin_pattern';
        } else {
          final activeMs = VibrationPatterns.totalActiveVibrationMs(timings).clamp(150, 2000);
          await Vibration.vibrate(duration: activeMs);
          dispatched = true;
          backendUsed = 'vibration_plugin_duration';
        }
      } on MissingPluginException {
        dispatched = false;
      } catch (e) {
        _lastError = 'Vibration plugin error: $e';
        AppLogger.vibration('Operation failed via vibration plugin: $e');
      }
    }

    // Tier 3: Flutter HapticFeedback ONLY when native & plugin are completely absent (e.g., test/desktop)
    if (!dispatched && _lastError == null) {
      try {
        await HapticFeedback.heavyImpact();
        dispatched = true;
        backendUsed = 'flutter_haptic_fallback';
      } catch (e) {
        _lastError = 'All vibration backends failed: $e';
      }
    }

    if (!dispatched) {
      _clearActiveStateIfCurrent(opId);
      final failMsg = _lastError ?? 'Vibration operation failed on all backends.';
      AppLogger.vibration('Operation failed: $failMsg');
      return VibrationResult(
        success: false,
        soundId: soundId,
        priority: priority,
        message: failMsg,
        durationMs: totalMs,
        backendUsed: backendUsed,
      );
    }

    // Schedule clean release of busy flag tied to this specific opId
    _completionTimer?.cancel();
    _completionTimer = Timer(Duration(milliseconds: totalMs.clamp(50, 10000)), () {
      _clearActiveStateIfCurrent(opId);
      AppLogger.vibration('Operation completed (op=$opId, sound=$soundId, backend=$backendUsed).');
    });

    AppLogger.vibration(
      'Operation started successfully (op=$opId, backend=$backendUsed, duration=${totalMs}ms).',
    );

    return VibrationResult(
      success: true,
      soundId: soundId,
      priority: priority,
      message: 'Vibration triggered ($backendUsed)',
      durationMs: totalMs,
      backendUsed: backendUsed,
    );
  }

  void _clearActiveStateIfCurrent(int opId) {
    if (_activeOperationId == opId) {
      _isCurrentlyVibrating = false;
      _activePriority = null;
      _activeSoundId = null;
      _completionTimer?.cancel();
      _completionTimer = null;
    }
  }

  /// Reset cooldown tracking (e.g., when monitoring stops or restarts).
  void resetCooldowns() {
    _lastVibratedAtBySound.clear();
    _lastSoundId = null;
  }

  /// Cancel any active vibration immediately without waiting on timers.
  Future<void> cancel() async {
    _activeOperationId++;
    _completionTimer?.cancel();
    _completionTimer = null;
    _isCurrentlyVibrating = false;
    _activePriority = null;
    _activeSoundId = null;
    if (_nativeChannelAvailable) {
      try {
        await _nativeChannel.invokeMethod('cancel');
      } catch (_) {}
      return;
    }

    try {
      await Vibration.cancel();
    } on MissingPluginException {
      // Ignore in test environments
    } catch (e) {
      AppLogger.vibration('Cancel warning: $e');
    }
  }
}
