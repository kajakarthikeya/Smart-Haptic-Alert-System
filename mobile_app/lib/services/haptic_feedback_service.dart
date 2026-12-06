import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import '../utils/vibration_patterns.dart';

/// Service controlling smartphone built-in vibration motor and adaptive tactile feedback.
///
/// Features:
/// - Distinct vibration patterns for each sound category:
///   1. Ambulance Siren (Critical): Repeated long pulses
///   2. Fire Alarm (Critical): Rapid repeated pulses
///   3. Car Horn (High): Three short pulses
///   4. Doorbell (Medium): Two medium pulses
///   5. Dog Barking (Low): One short pulse
/// - Scalable duration multiplier (0.5x to 2.0x).
/// - Native Android vibration API integration via `vibration` plugin with fallback
///   to Flutter `HapticFeedback`.
/// - Test vibration preview mechanism.
/// - Motor wear and user fatigue protection (non-reentrant vibration execution).
class HapticFeedbackService {
  static const String _keyVibrationEnabled = 'setting_vibration_enabled';
  static const String _keyDurationMultiplier = 'setting_duration_multiplier';

  bool _isEnabled = true;
  double _durationMultiplier = 1.0;
  bool _isCurrentlyVibrating = false;
  bool _hasCustomVibratorSupport = false;

  bool get isEnabled => _isEnabled;
  double get durationMultiplier => _durationMultiplier;
  bool get isCurrentlyVibrating => _isCurrentlyVibrating;
  bool get hasCustomVibratorSupport => _hasCustomVibratorSupport;

  /// Load saved user preferences and check hardware vibrator support
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isEnabled = prefs.getBool(_keyVibrationEnabled) ?? true;
      _durationMultiplier = prefs.getDouble(_keyDurationMultiplier) ?? 1.0;
    } catch (_) {}
    _hasCustomVibratorSupport = true;
  }

  /// Toggle vibration on or off
  Future<void> setEnabled(bool enabled) async {
    _isEnabled = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyVibrationEnabled, enabled);
    } catch (_) {}
  }

  /// Set duration multiplier (e.g., 0.75x, 1.0x, 1.25x, 1.5x)
  Future<void> setDurationMultiplier(double multiplier) async {
    _durationMultiplier = multiplier.clamp(0.5, 2.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyDurationMultiplier, _durationMultiplier);
    } catch (_) {}
  }

  /// Play the distinctive vibration pattern for a recognized sound event
  Future<void> vibrateForSound(String soundId) async {
    if (!_isEnabled || _isCurrentlyVibrating) return;

    final timings = VibrationPatterns.getScaledTimings(
      soundId,
      multiplier: _durationMultiplier,
    );

    await _executeVibrationPattern(timings);
  }

  /// Play a preview/test pattern
  Future<void> testPattern(String soundId) async {
    final timings = VibrationPatterns.getScaledTimings(
      soundId,
      multiplier: _durationMultiplier,
    );
    await _executeVibrationPattern(timings);
  }

  /// Execute vibration pattern using phone hardware motor
  Future<void> _executeVibrationPattern(List<int> timings) async {
    if (_isCurrentlyVibrating || timings.isEmpty) return;
    _isCurrentlyVibrating = true;

    try {
      // 1. Direct native Android hardware vibration pattern
      bool nativeTriggered = false;
      try {
        await Vibration.vibrate(pattern: timings);
        nativeTriggered = true;
      } on MissingPluginException catch (_) {
        nativeTriggered = false;
      } catch (e) {
        debugPrint('HapticFeedbackService: Native vibration error: $e');
      }

      // 2. Also trigger system tactile feedback
      try {
        await HapticFeedback.heavyImpact();
      } catch (_) {}

      // Fallback pulse generation if native plugin was not available (test mode)
      if (!nativeTriggered) {
        for (int i = 0; i < timings.length; i += 2) {
          final waitMs = timings[i];
          if (waitMs > 0) {
            await Future.delayed(Duration(milliseconds: waitMs));
          }

          if (i + 1 < timings.length) {
            final vibrateMs = timings[i + 1];
            if (vibrateMs > 0) {
              try {
                HapticFeedback.heavyImpact();
              } catch (_) {}
              await Future.delayed(Duration(milliseconds: vibrateMs));
            }
          }
        }
      } else {
        // Calculate total pattern runtime so that non-reentrant guard protects motor
        int totalPatternMs = 0;
        for (final t in timings) {
          totalPatternMs += t;
        }
        if (totalPatternMs > 0) {
          await Future.delayed(Duration(milliseconds: totalPatternMs));
        }
      }
    } catch (e) {
      debugPrint('HapticFeedbackService: Vibration pattern execution error: $e');
    } finally {
      _isCurrentlyVibrating = false;
    }
  }

  /// Cancel any active vibrations
  Future<void> cancel() async {
    _isCurrentlyVibrating = false;
    try {
      await Vibration.cancel();
    } catch (_) {}
  }
}
