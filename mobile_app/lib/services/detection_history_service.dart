import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/sound_detection.dart';

/// Manages local persistence and retrieval of sound detection events.
class DetectionHistoryService {
  static const String _storageKey = 'sound_detection_history_records';
  final List<SoundDetection> _history = [];

  List<SoundDetection> get history => List.unmodifiable(_history);

  /// Load historical records from persistent storage
  Future<void> loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final recordsJson = prefs.getStringList(_storageKey);
      if (recordsJson != null) {
        _history.clear();
        for (final item in recordsJson) {
          final map = jsonDecode(item) as Map<String, dynamic>;
          _history.add(SoundDetection.fromJson(map));
        }
      }
    } catch (e) {
      // In case of parsing error, preserve memory state
    }
  }

  /// Add a new sound detection record and persist to disk
  Future<void> addDetection(SoundDetection detection) async {
    _history.insert(0, detection);
    // Keep max 150 items to optimize memory and storage
    if (_history.length > 150) {
      _history.removeRange(150, _history.length);
    }
    await _saveHistory();
  }

  /// Delete a single record by ID
  Future<void> deleteDetection(String id) async {
    _history.removeWhere((item) => item.id == id);
    await _saveHistory();
  }

  /// Clear all detection records
  Future<void> clearHistory() async {
    _history.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  Future<void> _saveHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stringList = _history.map((d) => jsonEncode(d.toJson())).toList();
      await prefs.setStringList(_storageKey, stringList);
    } catch (_) {
      // Safe fallback
    }
  }
}

