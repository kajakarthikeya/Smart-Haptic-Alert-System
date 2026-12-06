import 'package:flutter/material.dart';
import '../utils/app_constants.dart';

/// Priority levels assigned to environmental alerts based on sound class and context mode.
enum AlertPriority {
  critical,
  high,
  medium,
  low,
  info;

  String get displayName {
    switch (this) {
      case AlertPriority.critical:
        return 'Critical';
      case AlertPriority.high:
        return 'High';
      case AlertPriority.medium:
        return 'Medium';
      case AlertPriority.low:
        return 'Low';
      case AlertPriority.info:
        return 'Info';
    }
  }

  Color get color {
    switch (this) {
      case AlertPriority.critical:
        return AppConstants.priorityCritical;
      case AlertPriority.high:
        return AppConstants.priorityHigh;
      case AlertPriority.medium:
        return AppConstants.priorityMedium;
      case AlertPriority.low:
        return AppConstants.priorityLow;
      case AlertPriority.info:
        return AppConstants.priorityInfo;
    }
  }

  IconData get icon {
    switch (this) {
      case AlertPriority.critical:
        return Icons.warning_rounded;
      case AlertPriority.high:
        return Icons.error_outline_rounded;
      case AlertPriority.medium:
        return Icons.info_outline_rounded;
      case AlertPriority.low:
        return Icons.notifications_none_rounded;
      case AlertPriority.info:
        return Icons.help_outline_rounded;
    }
  }

  static AlertPriority fromString(String value) {
    switch (value.toLowerCase()) {
      case 'critical':
        return AlertPriority.critical;
      case 'high':
        return AlertPriority.high;
      case 'medium':
        return AlertPriority.medium;
      case 'low':
        return AlertPriority.low;
      case 'info':
      default:
        return AlertPriority.info;
    }
  }
}

/// Metadata definition for environmental sound categories recognized by the system.
class SoundCategory {
  final String id;
  final String label;
  final String description;
  final IconData icon;
  final AlertPriority defaultPriority;

  const SoundCategory({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
    required this.defaultPriority,
  });

  static const SoundCategory ambulance = SoundCategory(
    id: 'ambulance',
    label: 'Ambulance Siren',
    description: 'Emergency vehicle acoustic siren warning.',
    icon: Icons.emergency_rounded,
    defaultPriority: AlertPriority.critical,
  );

  static const SoundCategory fireAlarm = SoundCategory(
    id: 'fire_alarm',
    label: 'Fire Alarm',
    description: 'High-pitch building smoke/fire evacuation alarm.',
    icon: Icons.local_fire_department_rounded,
    defaultPriority: AlertPriority.critical,
  );

  static const SoundCategory carHorn = SoundCategory(
    id: 'car_horn',
    label: 'Car Horn',
    description: 'Automotive horn blare alerting nearby pedestrians.',
    icon: Icons.volume_up_rounded,
    defaultPriority: AlertPriority.high,
  );

  static const SoundCategory doorbell = SoundCategory(
    id: 'doorbell',
    label: 'Doorbell',
    description: 'Residential or office entrance chime.',
    icon: Icons.doorbell_rounded,
    defaultPriority: AlertPriority.medium,
  );

  static const SoundCategory dogBark = SoundCategory(
    id: 'dog_bark',
    label: 'Dog Barking',
    description: 'Canine vocalization or nearby guard alert.',
    icon: Icons.pets_rounded,
    defaultPriority: AlertPriority.low,
  );

  static const SoundCategory other = SoundCategory(
    id: 'other',
    label: 'Environmental / Background',
    description: 'Ambient background noise or unrecognized sound.',
    icon: Icons.graphic_eq_rounded,
    defaultPriority: AlertPriority.info,
  );

  static const Map<String, SoundCategory> all = {
    'ambulance': ambulance,
    'fire_alarm': fireAlarm,
    'car_horn': carHorn,
    'doorbell': doorbell,
    'dog_bark': dogBark,
    'other': other,
  };

  static SoundCategory get(String id) {
    return all[id] ?? other;
  }
}

