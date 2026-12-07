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

/// Metadata definition for environmental sound categories supported by the dataset and model.
class SoundCategory {
  final String id;
  final String label;
  final String category;
  final String description;
  final IconData icon;
  final AlertPriority defaultPriority;

  const SoundCategory({
    required this.id,
    required this.label,
    required this.category,
    required this.description,
    required this.icon,
    required this.defaultPriority,
  });

  static const SoundCategory ambulance = SoundCategory(
    id: 'ambulance',
    label: 'Emergency Siren',
    category: 'EMERGENCY',
    description: 'Emergency vehicle acoustic siren warning (ambulance, police, fire truck).',
    icon: Icons.emergency_rounded,
    defaultPriority: AlertPriority.critical,
  );

  static const SoundCategory fireAlarm = SoundCategory(
    id: 'fire_alarm',
    label: 'FIRE ALARM',
    category: 'EMERGENCY',
    description: 'High-pitch building fire or smoke evacuation alarm.',
    icon: Icons.local_fire_department_rounded,
    defaultPriority: AlertPriority.critical,
  );

  static const SoundCategory carHorn = SoundCategory(
    id: 'car_horn',
    label: 'Vehicle Horn',
    category: 'TRAFFIC',
    description: 'Automotive or truck horn blare alerting nearby pedestrians.',
    icon: Icons.volume_up_rounded,
    defaultPriority: AlertPriority.high,
  );

  static const SoundCategory doorbell = SoundCategory(
    id: 'doorbell',
    label: 'Doorbell',
    category: 'HOME',
    description: 'Residential or office entrance chime.',
    icon: Icons.doorbell_rounded,
    defaultPriority: AlertPriority.medium,
  );

  static const SoundCategory dogBark = SoundCategory(
    id: 'dog_bark',
    label: 'Dog Barking',
    category: 'AWARENESS',
    description: 'Canine vocalization or nearby guard alert.',
    icon: Icons.pets_rounded,
    defaultPriority: AlertPriority.low,
  );

  static const SoundCategory other = SoundCategory(
    id: 'other',
    label: 'Environmental / Background',
    category: 'AMBIENT',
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

  static final Map<String, SoundCategory> _customCategories = {};

  static void setCustomCategories(Iterable<SoundCategory> custom) {
    _customCategories
      ..clear()
      ..addEntries(custom.map((c) => MapEntry(c.id, c)));
  }

  static void clearCustomCategories() => _customCategories.clear();

  static SoundCategory get(String id) {
    return all[id] ?? _customCategories[id] ?? other;
  }
}
