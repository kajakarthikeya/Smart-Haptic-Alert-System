import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/operating_mode.dart';
import '../models/sound_detection.dart';
import '../utils/app_constants.dart';
import 'audio_capture_service.dart';
import 'audio_preprocessing_service.dart';
import 'background_monitoring_service.dart';
import 'context_decision_service.dart';
import 'detection_history_service.dart';
import 'haptic_feedback_service.dart';
import 'sound_classification_service.dart';

/// Central state manager coordinating all application services, context mode,
/// detection history, audio streaming, AI classification, and haptic feedback.
class AppStateService extends ChangeNotifier {
  static const String _keyOperatingMode = 'setting_operating_mode';
  static const String _keyConfidenceThreshold = 'setting_confidence_threshold';
  static const String _keyDarkMode = 'setting_dark_mode';

  // Sub-services
  final DetectionHistoryService historyService = DetectionHistoryService();
  final ContextDecisionService decisionService = ContextDecisionService();
  final HapticFeedbackService hapticService = HapticFeedbackService();
  final SoundClassificationService classificationService = SoundClassificationService();
  final AudioPreprocessingService preprocessingService = AudioPreprocessingService();
  late final AudioCaptureService audioCaptureService;
  final BackgroundMonitoringService backgroundService = BackgroundMonitoringService();

  // App State variables
  bool _isInitialized = false;
  bool _isMonitoring = false;
  OperatingMode _currentMode = OperatingMode.home;
  double _confidenceThreshold = AppConstants.defaultConfidenceThreshold;
  bool _isDarkMode = true; // Default dark high-contrast mode for accessibility
  SoundDetection? _lastDetection;
  double _currentRms = 0.0;
  bool _isAudioActive = false;
  String? _statusMessage;
  DateTime _lastRmsNotifyTime = DateTime.fromMillisecondsSinceEpoch(0);

  // Stream Subscriptions
  StreamSubscription<double>? _rmsSubscription;
  StreamSubscription<Float32List>? _windowSubscription;

  AppStateService({AudioCaptureService? customAudioCaptureService}) {
    audioCaptureService = customAudioCaptureService ??
        AudioCaptureService(preprocessing: preprocessingService);
  }

  // Getters
  bool get isInitialized => _isInitialized;
  bool get isMonitoring => _isMonitoring;
  bool get isAudioPaused => audioCaptureService.isPaused;
  OperatingMode get currentMode => _currentMode;
  double get confidenceThreshold => _confidenceThreshold;
  bool get isDarkMode => _isDarkMode;
  SoundDetection? get lastDetection => _lastDetection;
  List<SoundDetection> get detectionHistory => historyService.history;
  bool get isVibrationEnabled => hapticService.isEnabled;
  double get durationMultiplier => hapticService.durationMultiplier;
  bool get isOfflineAiReady => classificationService.isModelLoaded;
  bool get hasMicrophonePermission => audioCaptureService.hasPermission;
  double get currentRms => _currentRms;
  bool get isAudioActive => _isAudioActive;
  String? get statusMessage => _statusMessage;

  /// Initialize all persistent preferences and sub-services
  Future<void> initialize() async {
    if (_isInitialized) return;

    await historyService.loadHistory();
    await hapticService.init();
    await classificationService.initialize();
    await backgroundService.initialize();

    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_keyOperatingMode);
    if (savedMode != null) {
      _currentMode = OperatingMode.fromString(savedMode);
    }

    _confidenceThreshold = prefs.getDouble(_keyConfidenceThreshold) ?? AppConstants.defaultConfidenceThreshold;
    _isDarkMode = prefs.getBool(_keyDarkMode) ?? true;

    if (historyService.history.isNotEmpty) {
      _lastDetection = historyService.history.first;
    }

    // Set up audio stream listeners
    _setupAudioListeners();

    _isInitialized = true;
    notifyListeners();
  }

  /// Hook into continuous microphone stream events
  void _setupAudioListeners() {
    _rmsSubscription?.cancel();
    _rmsSubscription = audioCaptureService.rmsStream.listen((rms) {
      _currentRms = rms;
      _isAudioActive = !preprocessingService.isSilent([rms], threshold: 0.002);
      final now = DateTime.now();
      if (now.difference(_lastRmsNotifyTime).inMilliseconds > 250) {
        _lastRmsNotifyTime = now;
        notifyListeners();
      }
    });

    _windowSubscription?.cancel();
    _windowSubscription = audioCaptureService.windowStream.listen((window) async {
      // 1. Silence Gating: bypass heavy inference if audio window has no audible energy
      if (preprocessingService.isSilent(window, threshold: 0.002)) {
        return;
      }

      // 2. Offline TensorFlow Lite Sound Classification
      final result = await classificationService.classifyAudio(window);

      // 3. Ignore unclassified/ambient noise or detections below threshold
      if (result.soundId == AppConstants.soundOther) {
        return;
      }

      final effectiveConfidence = math.max(result.smoothedConfidence, result.confidence);
      if (effectiveConfidence < _confidenceThreshold) {
        return;
      }

      // 4. Feed detection into Context-Aware Decision Engine & Trigger Haptics
      await processDetection(
        soundId: result.soundId,
        confidence: effectiveConfidence,
      );
    });
  }

  /// Explicitly request microphone recording permission from the user
  Future<bool> requestMicrophonePermission() async {
    final granted = await audioCaptureService.requestPermission();
    notifyListeners();
    return granted;
  }

  /// Start environmental sound monitoring
  Future<bool> startMonitoring() async {
    _statusMessage = null;

    // Check/request microphone permission
    final permitted = await audioCaptureService.requestPermission();
    if (!permitted) {
      _isMonitoring = false;
      _statusMessage = 'Microphone permission is required to monitor sounds. Please allow microphone access.';
      notifyListeners();
      return false;
    }

    final started = await audioCaptureService.startCapture();
    if (started) {
      _isMonitoring = true;
      await backgroundService.startForegroundService(
        customTitle: 'Smart Haptic Alert Active',
        customText: 'Listening in ${_currentMode.displayName} mode',
      );
    } else {
      _isMonitoring = false;
      _statusMessage = 'Could not initialize microphone stream. Please restart the app.';
    }

    notifyListeners();
    return _isMonitoring;
  }

  /// Pause environmental sound monitoring
  Future<void> pauseMonitoring() async {
    await audioCaptureService.pauseCapture();
    notifyListeners();
  }

  /// Resume environmental sound monitoring
  Future<void> resumeMonitoring() async {
    await audioCaptureService.resumeCapture();
    notifyListeners();
  }

  /// Stop environmental sound monitoring
  Future<void> stopMonitoring() async {
    _isMonitoring = false;
    _currentRms = 0.0;
    _isAudioActive = false;
    classificationService.resetHistory();
    decisionService.resetHistory();
    notifyListeners();

    await audioCaptureService.stopCapture();
    await backgroundService.stopForegroundService();
    notifyListeners();
  }

  /// Toggle monitoring status
  Future<void> toggleMonitoring() async {
    if (_isMonitoring) {
      await stopMonitoring();
    } else {
      await startMonitoring();
    }
  }

  /// Change active operating context mode (Home, Road, Office)
  Future<void> setOperatingMode(OperatingMode mode) async {
    if (_currentMode == mode) return;
    _currentMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyOperatingMode, mode.name);

    if (_isMonitoring) {
      await backgroundService.updateNotification(
        title: 'Smart Haptic Alert Active',
        text: 'Listening in ${mode.displayName} mode',
      );
    }

    notifyListeners();
  }

  /// Adjust AI confidence threshold (50% to 95%)
  Future<void> setConfidenceThreshold(double threshold) async {
    _confidenceThreshold = threshold.clamp(
      AppConstants.minConfidenceThreshold,
      AppConstants.maxConfidenceThreshold,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyConfidenceThreshold, _confidenceThreshold);
    notifyListeners();
  }

  /// Toggle dark mode
  Future<void> setDarkMode(bool isDark) async {
    _isDarkMode = isDark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, isDark);
    notifyListeners();
  }

  /// Toggle haptic vibration feedback
  Future<void> setVibrationEnabled(bool enabled) async {
    await hapticService.setEnabled(enabled);
    notifyListeners();
  }

  /// Update vibration duration multiplier
  Future<void> setDurationMultiplier(double multiplier) async {
    await hapticService.setDurationMultiplier(multiplier);
    notifyListeners();
  }

  /// Test play vibration pattern for a sound class
  Future<void> testVibration(String soundId) async {
    await hapticService.testPattern(soundId);
  }

  /// Process a classified sound event through the decision engine and trigger alert
  Future<void> processDetection({
    required String soundId,
    required double confidence,
  }) async {
    final decision = decisionService.evaluate(
      soundId: soundId,
      confidence: confidence,
      mode: _currentMode,
      confidenceThreshold: _confidenceThreshold,
      isVibrationEnabled: hapticService.isEnabled,
    );

    if (!decision.shouldAlert) return;

    final detection = SoundDetection.fromClassification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      soundId: soundId,
      confidence: confidence,
      priority: decision.priority,
      mode: _currentMode,
      vibrationTriggered: decision.shouldVibrate,
    );

    _lastDetection = detection;
    await historyService.addDetection(detection);

    // Update persistent notification with detected sound and priority
    await backgroundService.updateNotification(
      title: 'Alert: ${detection.soundName} (${decision.priority.displayName})',
      text: decision.reason,
    );

    if (decision.shouldVibrate) {
      unawaited(hapticService.vibrateForSound(soundId));
    }

    notifyListeners();
  }

  /// Clear all detection records from history
  Future<void> clearHistory() async {
    await historyService.clearHistory();
    _lastDetection = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _rmsSubscription?.cancel();
    _windowSubscription?.cancel();
    audioCaptureService.dispose();
    classificationService.dispose();
    hapticService.cancel();
    super.dispose();
  }
}
