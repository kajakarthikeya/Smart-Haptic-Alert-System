import 'operating_mode.dart';
import 'sound_category.dart';

/// Represents a validated sound recognition event recorded by the system.
class SoundDetection {
  final String id;
  final String soundId;
  final String soundLabel;
  final double confidence; // 0.0 to 1.0
  final DateTime timestamp;
  final AlertPriority priority;
  final OperatingMode modeAtDetection;
  final bool vibrationTriggered;

  String get soundName => soundLabel;

  SoundDetection({
    required this.id,
    required this.soundId,
    required this.soundLabel,
    required this.confidence,
    required this.timestamp,
    required this.priority,
    required this.modeAtDetection,
    this.vibrationTriggered = true,
  });

  /// Factory helper for creating detection from classification output
  factory SoundDetection.fromClassification({
    required String id,
    required String soundId,
    required double confidence,
    required AlertPriority priority,
    required OperatingMode mode,
    bool vibrationTriggered = true,
    DateTime? timestamp,
  }) {
    final category = SoundCategory.get(soundId);
    return SoundDetection(
      id: id,
      soundId: soundId,
      soundLabel: category.label,
      confidence: confidence,
      timestamp: timestamp ?? DateTime.now(),
      priority: priority,
      modeAtDetection: mode,
      vibrationTriggered: vibrationTriggered,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'soundId': soundId,
      'soundLabel': soundLabel,
      'confidence': confidence,
      'timestamp': timestamp.toIso8601String(),
      'priority': priority.name,
      'modeAtDetection': modeAtDetection.name,
      'vibrationTriggered': vibrationTriggered,
    };
  }

  factory SoundDetection.fromJson(Map<String, dynamic> json) {
    return SoundDetection(
      id: json['id'] as String,
      soundId: json['soundId'] as String,
      soundLabel: json['soundLabel'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      timestamp: DateTime.parse(json['timestamp'] as String),
      priority: AlertPriority.fromString(json['priority'] as String),
      modeAtDetection: OperatingMode.fromString(json['modeAtDetection'] as String),
      vibrationTriggered: json['vibrationTriggered'] as bool? ?? true,
    );
  }
}

