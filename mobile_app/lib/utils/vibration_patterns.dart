/// Adaptive vibration patterns tailored for hearing-impaired users
/// to distinguish distinct environmental sound alerts through tactile feedback.
class VibrationPatternData {
  final String soundId;
  final String soundName;
  final String description;
  final List<int> timings; // [wait_ms, vibrate_ms, wait_ms, vibrate_ms, ...]
  final String visualWaveform;

  const VibrationPatternData({
    required this.soundId,
    required this.soundName,
    required this.description,
    required this.timings,
    required this.visualWaveform,
  });
}

class VibrationPatterns {
  VibrationPatterns._();

  // 1. Ambulance Siren (Critical): Repeated Long Pulses
  static const VibrationPatternData ambulanceSiren = VibrationPatternData(
    soundId: 'ambulance',
    soundName: 'Ambulance Siren',
    description: 'Repeated long pulses (Urgent, prolonged alert)',
    timings: [0, 700, 250, 700, 250, 700],
    visualWaveform: '████  ████  ████',
  );

  // 2. Fire Alarm (Critical): Rapid Repeated Pulses
  static const VibrationPatternData fireAlarm = VibrationPatternData(
    soundId: 'fire_alarm',
    soundName: 'Fire Alarm',
    description: 'Rapid repeated pulses (High frequency emergency)',
    timings: [0, 180, 100, 180, 100, 180, 100, 180],
    visualWaveform: '▌ ▌ ▌ ▌ ▌ ▌',
  );

  // 3. Car Horn (High): Three Short Pulses
  static const VibrationPatternData carHorn = VibrationPatternData(
    soundId: 'car_horn',
    soundName: 'Car Horn',
    description: 'Three short pulses (Traffic warning beep)',
    timings: [0, 300, 150, 300, 150, 300],
    visualWaveform: '██  ██  ██',
  );

  // 4. Doorbell (Medium): Two Medium Pulses
  static const VibrationPatternData doorbell = VibrationPatternData(
    soundId: 'doorbell',
    soundName: 'Doorbell',
    description: 'Two medium pulses (Ding-dong chime rhythm)',
    timings: [0, 450, 200, 450],
    visualWaveform: '███   ███',
  );

  // 5. Dog Barking (Low): One Short Pulse
  static const VibrationPatternData dogBarking = VibrationPatternData(
    soundId: 'dog_bark',
    soundName: 'Dog Barking',
    description: 'One short pulse (Quick awareness tap)',
    timings: [0, 250],
    visualWaveform: '██',
  );

  // Map of sound identifiers to vibration pattern specs
  static const Map<String, VibrationPatternData> allPatterns = {
    'ambulance': ambulanceSiren,
    'fire_alarm': fireAlarm,
    'car_horn': carHorn,
    'doorbell': doorbell,
    'dog_bark': dogBarking,
  };

  /// Returns vibration timings for a sound class, applying a duration multiplier.
  static List<int> getScaledTimings(String soundId, {double multiplier = 1.0}) {
    final pattern = allPatterns[soundId] ?? dogBarking;
    if (multiplier == 1.0) {
      return List<int>.from(pattern.timings);
    }
    // Scale vibration durations (odd indexes), leave waits intact or scaled proportionally
    return pattern.timings.asMap().entries.map((entry) {
      final index = entry.key;
      final val = entry.value;
      if (index == 0) return 0; // Initial delay
      return (val * multiplier).round();
    }).toList();
  }
}

