import 'package:flutter/material.dart';

/// Central application constants and configurations for the
/// Smart Haptic Alert System.
class AppConstants {
  AppConstants._();

  // App Metadata
  static const String appName = 'Smart Haptic Alert';
  static const String appSubtitle = 'Context-Aware Sound Recognition & Haptic Feedback';
  static const String appVersion = '1.0.0';

  // Target Sound Classes
  static const String soundAmbulance = 'ambulance';
  static const String soundCarHorn = 'car_horn';
  static const String soundFireAlarm = 'fire_alarm';
  static const String soundDoorbell = 'doorbell';
  static const String soundDogBark = 'dog_bark';
  static const String soundOther = 'other';

  static const List<String> targetClasses = [
    soundAmbulance,
    soundCarHorn,
    soundFireAlarm,
    soundDoorbell,
    soundDogBark,
  ];

  // Default AI & Decision Parameters (calibrated for mobile microphone capture)
  static const double defaultConfidenceThreshold = 0.45;
  static const double minConfidenceThreshold = 0.30;
  static const double maxConfidenceThreshold = 0.90;

  // Audio Recording Specs
  static const int sampleRate = 16000; // 16 kHz standard for ML
  static const int audioChannels = 1; // Mono
  static const double windowDurationSec = 1.0; // 1-second capture window

  // Priority Color Palette (High-contrast for accessibility)
  static const Color priorityCritical = Color(0xFFD32F2F); // Red
  static const Color priorityHigh = Color(0xFFF57C00);     // Orange
  static const Color priorityMedium = Color(0xFFFBC02D);   // Amber / Yellow
  static const Color priorityLow = Color(0xFF1976D2);      // Blue
  static const Color priorityInfo = Color(0xFF757575);     // Grey

  // Brand Palette
  static const Color primaryBlue = Color(0xFF1E3A8A);
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color backgroundLight = Color(0xFFF8FAFC);
  static const Color backgroundDark = Color(0xFF0F172A);
  static const Color cardDark = Color(0xFF1E293B);
}

