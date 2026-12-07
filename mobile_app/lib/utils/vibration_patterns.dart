/// Adaptive vibration patterns tailored for hearing-impaired users
/// to distinguish distinct environmental sound alerts through tactile feedback.
///
/// Only includes sound categories supported by the actual dataset and trained model:
/// 1. Fire Alarm (`fire_alarm`) - Strong repeated emergency vibration
/// 2. Emergency Siren / Ambulance (`ambulance`) - Strong repeated vibration
/// 3. Vehicle / Car Horn (`car_horn`) - Two distinct vibrations
/// 4. Doorbell (`doorbell`) - Three short vibrations
/// 5. Dog Barking (`dog_bark`) - Two short vibrations
class VibrationPatternData {
  final String soundId;
  final String soundName;
  final String description;
  final List<int> timings; // [wait_ms, vibrate_ms, wait_ms, vibrate_ms, ...]
  final List<int> intensities; // Matching Android amplitude [0..255] per timing entry
  final String visualWaveform;

  const VibrationPatternData({
    required this.soundId,
    required this.soundName,
    required this.description,
    required this.timings,
    required this.intensities,
    required this.visualWaveform,
  });
}

class VibrationPatterns {
  VibrationPatterns._();

  // 1. Fire Alarm (Critical): Strong repeated emergency vibration (4 heavy pulses)
  static const VibrationPatternData fireAlarm = VibrationPatternData(
    soundId: 'fire_alarm',
    soundName: 'FIRE ALARM',
    description: 'Strong repeated emergency vibration (4 urgent high-power pulses)',
    timings: [0, 400, 120, 400, 120, 400, 120, 400],
    intensities: [0, 255, 0, 255, 0, 255, 0, 255],
    visualWaveform: '████ ████ ████ ████',
  );

  // 2. Emergency Siren / Ambulance (Critical): Strong repeated vibration (3 sustained pulses)
  static const VibrationPatternData ambulanceSiren = VibrationPatternData(
    soundId: 'ambulance',
    soundName: 'Emergency Siren (Ambulance)',
    description: 'Strong repeated vibration (3 sustained emergency pulses)',
    timings: [0, 650, 200, 650, 200, 650],
    intensities: [0, 255, 0, 255, 0, 255],
    visualWaveform: '██████  ██████  ██████',
  );

  // 3. Vehicle / Car Horn (High): Two distinct vibrations
  static const VibrationPatternData carHorn = VibrationPatternData(
    soundId: 'car_horn',
    soundName: 'Vehicle / Car Horn',
    description: 'Two distinct vibrations (Traffic horn alert)',
    timings: [0, 400, 200, 400],
    intensities: [0, 235, 0, 235],
    visualWaveform: '████   ████',
  );

  // 4. Doorbell (Medium/High): Three short vibrations
  static const VibrationPatternData doorbell = VibrationPatternData(
    soundId: 'doorbell',
    soundName: 'Doorbell',
    description: 'Three short vibrations (Visitor chime rhythm)',
    timings: [0, 220, 140, 220, 140, 220],
    intensities: [0, 205, 0, 205, 0, 205],
    visualWaveform: '██  ██  ██',
  );

  // 5. Dog Barking (Low/Medium): Two short vibrations
  static const VibrationPatternData dogBarking = VibrationPatternData(
    soundId: 'dog_bark',
    soundName: 'Dog Barking',
    description: 'Two short vibrations (Proximity awareness tap)',
    timings: [0, 200, 150, 200],
    intensities: [0, 185, 0, 185],
    visualWaveform: '██  ██',
  );

  // Map of supported dataset/model sound identifiers to vibration pattern specs
  static const Map<String, VibrationPatternData> allPatterns = {
    'fire_alarm': fireAlarm,
    'ambulance': ambulanceSiren,
    'car_horn': carHorn,
    'doorbell': doorbell,
    'dog_bark': dogBarking,
  };

  static final Map<String, VibrationPatternData> _customPatterns = {};

  static void setCustomPatterns(Iterable<VibrationPatternData> custom) {
    _customPatterns
      ..clear()
      ..addEntries(custom.map((p) => MapEntry(p.soundId, p)));
  }

  static void clearCustomPatterns() => _customPatterns.clear();

  static List<VibrationPatternData> get customPatternsList =>
      List.unmodifiable(_customPatterns.values);

  /// Returns pattern data for a sound ID, defaulting to dogBarking if unknown.
  static VibrationPatternData getPattern(String soundId) {
    return allPatterns[soundId] ?? _customPatterns[soundId] ?? dogBarking;
  }

  /// Returns vibration timings for a sound class, applying a duration multiplier.
  static List<int> getScaledTimings(String soundId, {double multiplier = 1.0}) {
    final pattern = getPattern(soundId);
    if (multiplier == 1.0) {
      return List<int>.from(pattern.timings);
    }
    return pattern.timings.asMap().entries.map((entry) {
      final index = entry.key;
      final val = entry.value;
      if (index == 0) return 0;
      return (val * multiplier).round().clamp(50, 3000);
    }).toList();
  }

  /// Returns matching amplitude intensities for a sound class.
  static List<int> getIntensities(String soundId) {
    final pattern = getPattern(soundId);
    return List<int>.from(pattern.intensities);
  }

  /// Computes total duration in milliseconds for a timing pattern.
  static int totalDurationMs(List<int> timings) {
    int sum = 0;
    for (final t in timings) {
      sum += t;
    }
    return sum;
  }

  /// Computes total active vibration-only duration in milliseconds.
  static int totalActiveVibrationMs(List<int> timings) {
    int sum = 0;
    for (int i = 1; i < timings.length; i += 2) {
      sum += timings[i];
    }
    return sum;
  }
}
