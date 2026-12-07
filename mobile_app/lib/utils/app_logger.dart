import 'dart:collection';
import 'package:flutter/foundation.dart';

/// Structured diagnostic logger tracing every stage from microphone capture
/// through ML classification, context prioritization, and physical vibration.
class AppLogger {
  AppLogger._();

  static const int maxBufferedLogs = 200;
  static final ListQueue<String> _recentLogs = ListQueue<String>(maxBufferedLogs);

  static List<String> get recentLogs => List.unmodifiable(_recentLogs);

  static void log(String stage, String message) {
    final entry = '[$stage] $message';
    if (_recentLogs.length >= maxBufferedLogs) {
      _recentLogs.removeFirst();
    }
    _recentLogs.addLast(entry);
    debugPrint(entry);
  }

  static void audio(String message) => log('Audio', message);
  static void preprocessing(String message) => log('Preprocessing', message);
  static void features(String message) => log('Features', message);
  static void model(String message) => log('Model', message);
  static void classification(String message) => log('Classification', message);
  static void classMapping(String message) => log('Class Mapping', message);
  static void confidence(String message) => log('Confidence', message);
  static void context(String message) => log('Context', message);
  static void priority(String message) => log('Priority', message);
  static void vibration(String message) => log('Vibration', message);
  static void lifecycle(String message) => log('Lifecycle', message);

  static void clear() => _recentLogs.clear();
}
