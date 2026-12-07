import 'package:flutter/material.dart';

/// Operating modes for context-aware prioritization of environmental sounds.
enum OperatingMode {
  home,
  road,
  office;

  String get displayName {
    switch (this) {
      case OperatingMode.home:
        return 'Home Mode';
      case OperatingMode.road:
        return 'Road Mode';
      case OperatingMode.office:
        return 'Office Mode';
    }
  }

  String get description {
    switch (this) {
      case OperatingMode.home:
        return 'Prioritizes doorbells, fire alarms, and domestic emergencies. Reduces traffic alerts.';
      case OperatingMode.road:
        return 'Prioritizes ambulance sirens, car horns, and urgent transit audio cues.';
      case OperatingMode.office:
        return 'Prioritizes fire alarms, building alerts, and indoor notifications while filtering street noise.';
    }
  }

  IconData get icon {
    switch (this) {
      case OperatingMode.home:
        return Icons.home_rounded;
      case OperatingMode.road:
        return Icons.directions_car_rounded;
      case OperatingMode.office:
        return Icons.business_rounded;
    }
  }

  List<String> get prioritizedSounds {
    switch (this) {
      case OperatingMode.home:
        return ['fire_alarm', 'ambulance', 'doorbell', 'dog_bark'];
      case OperatingMode.road:
        return ['ambulance', 'car_horn', 'fire_alarm'];
      case OperatingMode.office:
        return ['fire_alarm', 'ambulance', 'doorbell'];
    }
  }

  static OperatingMode fromString(String value) {
    switch (value.toLowerCase()) {
      case 'road':
        return OperatingMode.road;
      case 'office':
        return OperatingMode.office;
      case 'home':
      default:
        return OperatingMode.home;
    }
  }
}

