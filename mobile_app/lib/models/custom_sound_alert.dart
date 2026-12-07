import 'dart:convert';
import 'package:flutter/material.dart';
import '../utils/vibration_patterns.dart';
import 'sound_category.dart';

/// Quick-pick environmental sound preset backed by verified 0-based YAMNet indices.
class CustomSoundPreset {
  final String displayName;
  final int yamnetIndex;
  final String yamnetLabel;
  final AlertPriority suggestedPriority;
  final IconData icon;

  const CustomSoundPreset({
    required this.displayName,
    required this.yamnetIndex,
    required this.yamnetLabel,
    required this.suggestedPriority,
    required this.icon,
  });
}

/// Reusable vibration pattern preset template for custom sound alerts.
class VibrationPresetOption {
  final String id;
  final String name;
  final String description;
  final List<int> timings;

  const VibrationPresetOption({
    required this.id,
    required this.name,
    required this.description,
    required this.timings,
  });
}

/// User-defined sound alert with customizable target YAMNet sound, vibration pattern,
/// and priority/critical level (`Low`, `Medium`, or `Critical`).
class CustomSoundAlert {
  final String id;
  final String name;
  final int yamnetIndex;
  final String yamnetLabel;
  final String vibrationPresetId;
  final List<int> vibrationTimings;
  final AlertPriority priority;
  final bool enabled;

  const CustomSoundAlert({
    required this.id,
    required this.name,
    required this.yamnetIndex,
    required this.yamnetLabel,
    required this.vibrationPresetId,
    required this.vibrationTimings,
    required this.priority,
    this.enabled = true,
  });

  static const List<CustomSoundPreset> quickPresets = [
    CustomSoundPreset(
      displayName: 'Baby Crying',
      yamnetIndex: 20,
      yamnetLabel: 'Baby cry, infant cry',
      suggestedPriority: AlertPriority.critical,
      icon: Icons.child_care_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Door Knock',
      yamnetIndex: 353,
      yamnetLabel: 'Knock',
      suggestedPriority: AlertPriority.medium,
      icon: Icons.meeting_room_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Glass Breaking',
      yamnetIndex: 437,
      yamnetLabel: 'Shatter',
      suggestedPriority: AlertPriority.critical,
      icon: Icons.broken_image_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Alarm Clock',
      yamnetIndex: 389,
      yamnetLabel: 'Alarm clock',
      suggestedPriority: AlertPriority.medium,
      icon: Icons.alarm_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Telephone Ring',
      yamnetIndex: 384,
      yamnetLabel: 'Telephone bell ringing',
      suggestedPriority: AlertPriority.medium,
      icon: Icons.phone_in_talk_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Microwave Beep',
      yamnetIndex: 362,
      yamnetLabel: 'Microwave oven',
      suggestedPriority: AlertPriority.low,
      icon: Icons.microwave_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Water Running',
      yamnetIndex: 364,
      yamnetLabel: 'Water tap, faucet',
      suggestedPriority: AlertPriority.low,
      icon: Icons.water_drop_rounded,
    ),
    CustomSoundPreset(
      displayName: 'Screaming',
      yamnetIndex: 11,
      yamnetLabel: 'Screaming',
      suggestedPriority: AlertPriority.critical,
      icon: Icons.campaign_rounded,
    ),
  ];

  static const List<VibrationPresetOption> vibrationPresets = [
    VibrationPresetOption(
      id: 'rapid_emergency',
      name: 'Strong Emergency (4 Pulses)',
      description: '4 rapid urgent vibrations',
      timings: [0, 400, 120, 400, 120, 400, 120, 400],
    ),
    VibrationPresetOption(
      id: 'three_chimes',
      name: 'Three Short Taps',
      description: '3 crisp notification pulses',
      timings: [0, 220, 140, 220, 140, 220],
    ),
    VibrationPresetOption(
      id: 'two_taps',
      name: 'Two Distinct Taps',
      description: '2 quick awareness pulses',
      timings: [0, 200, 150, 200],
    ),
    VibrationPresetOption(
      id: 'long_short',
      name: 'Long + Short Alert',
      description: 'One sustained pulse followed by one short tap',
      timings: [0, 600, 150, 220],
    ),
    VibrationPresetOption(
      id: 'single_long',
      name: 'Single Sustained (1.0s)',
      description: 'Continuous 1-second vibration',
      timings: [0, 1000],
    ),
  ];

  /// Builds a `[0, on, off, ...]` timing pattern from user sliders.
  static List<int> buildCustomTimings({
    required int pulseCount,
    required int pulseMs,
    required int pauseMs,
  }) {
    final count = pulseCount.clamp(1, 6);
    final onMs = pulseMs.clamp(120, 1000);
    final offMs = pauseMs.clamp(100, 500);
    final result = <int>[0];
    for (int i = 0; i < count; i++) {
      result.add(onMs);
      if (i < count - 1) {
        result.add(offMs);
      }
    }
    return result;
  }

  /// Generates block-waveform preview text cleanly from any timings list.
  static String buildVisualWaveform(List<int> timings) {
    final chunks = <String>[];
    for (int i = 1; i < timings.length; i += 2) {
      final ms = timings[i];
      if (ms >= 500) {
        chunks.add('██████');
      } else if (ms >= 320) {
        chunks.add('████');
      } else {
        chunks.add('██');
      }
    }
    return chunks.isEmpty ? '██' : chunks.join('  ');
  }

  List<int> buildIntensities() {
    final amp = priority == AlertPriority.critical
        ? 255
        : (priority == AlertPriority.medium ? 215 : 185);
    return List<int>.generate(
      vibrationTimings.length,
      (idx) => idx.isEven ? 0 : amp,
    );
  }

  SoundCategory toSoundCategory() {
    return SoundCategory(
      id: id,
      label: name,
      category: 'CUSTOM',
      description: 'Custom alert mapped to "$yamnetLabel" (YAMNet #$yamnetIndex).',
      icon: _resolveIcon(),
      defaultPriority: priority,
    );
  }

  IconData _resolveIcon() {
    for (final preset in quickPresets) {
      if (preset.yamnetIndex == yamnetIndex) return preset.icon;
    }
    return Icons.tune_rounded;
  }

  VibrationPatternData toVibrationPatternData() {
    final pulseCount = vibrationTimings.length ~/ 2;
    return VibrationPatternData(
      soundId: id,
      soundName: name,
      description: 'Custom (${priority.displayName} • $pulseCount pulse(s) • $yamnetLabel)',
      timings: List<int>.unmodifiable(vibrationTimings),
      intensities: List<int>.unmodifiable(buildIntensities()),
      visualWaveform: buildVisualWaveform(vibrationTimings),
    );
  }

  CustomSoundAlert copyWith({
    String? name,
    int? yamnetIndex,
    String? yamnetLabel,
    String? vibrationPresetId,
    List<int>? vibrationTimings,
    AlertPriority? priority,
    bool? enabled,
  }) {
    return CustomSoundAlert(
      id: id,
      name: name ?? this.name,
      yamnetIndex: yamnetIndex ?? this.yamnetIndex,
      yamnetLabel: yamnetLabel ?? this.yamnetLabel,
      vibrationPresetId: vibrationPresetId ?? this.vibrationPresetId,
      vibrationTimings: vibrationTimings ?? List<int>.from(this.vibrationTimings),
      priority: priority ?? this.priority,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'yamnetIndex': yamnetIndex,
        'yamnetLabel': yamnetLabel,
        'vibrationPresetId': vibrationPresetId,
        'vibrationTimings': vibrationTimings,
        'priority': priority.name,
        'enabled': enabled,
      };

  factory CustomSoundAlert.fromJson(Map<String, dynamic> json) {
    final rawTimings = (json['vibrationTimings'] as List<dynamic>? ?? [0, 300, 150, 300])
        .map((e) => (e as num).toInt())
        .toList();
    return CustomSoundAlert(
      id: json['id'] as String,
      name: json['name'] as String,
      yamnetIndex: (json['yamnetIndex'] as num).toInt(),
      yamnetLabel: json['yamnetLabel'] as String? ?? 'Custom Sound',
      vibrationPresetId: json['vibrationPresetId'] as String? ?? 'custom',
      vibrationTimings: rawTimings.isEmpty ? [0, 300] : rawTimings,
      priority: AlertPriority.fromString(json['priority'] as String? ?? 'medium'),
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  static String encodeList(List<CustomSoundAlert> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<CustomSoundAlert> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => CustomSoundAlert.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
