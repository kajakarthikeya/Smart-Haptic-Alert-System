import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/custom_sound_alert.dart';
import '../models/operating_mode.dart';
import '../models/sound_category.dart';
import '../models/sound_detection.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';
import '../utils/vibration_patterns.dart';
import 'audio_capture_service.dart';
import 'audio_preprocessing_service.dart';
import 'background_monitoring_service.dart';
import 'context_decision_service.dart';
import 'detection_history_service.dart';
import 'haptic_feedback_service.dart';
import 'sound_classification_service.dart';
import 'vibration_manager.dart';

/// Central state manager coordinating all application services, context mode,
/// detection history, audio streaming, AI classification, and centralized vibration.
class AppStateService extends ChangeNotifier with WidgetsBindingObserver {
  static const String _keyOperatingMode = 'setting_operating_mode';
  static const String _keyConfidenceThreshold = 'setting_confidence_threshold';
  static const String _keyDarkMode = 'setting_dark_mode';
  static const String _keyCustomSoundAlerts = 'setting_custom_sound_alerts';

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
  bool _isProcessingWindow = false;
  OperatingMode _currentMode = OperatingMode.home;
  double _confidenceThreshold = AppConstants.defaultConfidenceThreshold;
  bool _isDarkMode = true;
  SoundDetection? _lastDetection;
  double _currentRms = 0.0;
  bool _isAudioActive = false;
  String? _statusMessage;
  DateTime _lastRmsNotifyTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _lastHistoryRecordTime;
  String? _lastHistorySoundId;
  List<CustomSoundAlert> _customSoundAlerts = [];

  // Stream Subscriptions
  StreamSubscription<double>? _rmsSubscription;
  StreamSubscription<Float32List>? _windowSubscription;
  StreamSubscription<String>? _interruptedSubscription;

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
  List<CustomSoundAlert> get customSoundAlerts => List.unmodifiable(_customSoundAlerts);
  List<String> get yamnetClassLabels => classificationService.rawClassLabels;
  bool get isVibrationEnabled => hapticService.isEnabled;
  bool get hasVibratorHardware => hapticService.hasVibrator;
  bool get hasAmplitudeControl => hapticService.hasAmplitudeControl;
  String? get vibrationLastError => hapticService.lastError;
  double get durationMultiplier => hapticService.durationMultiplier;
  bool get isOfflineAiReady => classificationService.isModelLoaded;
  bool get isNativeTfliteActive => classificationService.isNativeTfliteActive;
  String? get modelLoadError => classificationService.modelLoadError;
  bool get hasMicrophonePermission => audioCaptureService.hasPermission;
  double get currentRms => _currentRms;
  bool get isAudioActive => _isAudioActive;
  String? get statusMessage => _statusMessage;
  VibrationManager get vibrationManager => hapticService;

  /// Initialize all persistent preferences, hardware checks, and sub-services.
  Future<void> initialize() async {
    if (_isInitialized) return;

    WidgetsBinding.instance.addObserver(this);

    await historyService.loadHistory();
    await hapticService.init();
    await classificationService.initialize();
    await backgroundService.initialize();

    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_keyOperatingMode);
    if (savedMode != null) {
      _currentMode = OperatingMode.fromString(savedMode);
    }

    _confidenceThreshold =
        prefs.getDouble(_keyConfidenceThreshold) ?? AppConstants.defaultConfidenceThreshold;
    _isDarkMode = prefs.getBool(_keyDarkMode) ?? true;

    final rawCustom = prefs.getString(_keyCustomSoundAlerts);
    if (rawCustom != null && rawCustom.isNotEmpty) {
      try {
        _customSoundAlerts = CustomSoundAlert.decodeList(rawCustom);
      } catch (e) {
        AppLogger.classMapping('Failed to load custom sound alerts: $e');
        _customSoundAlerts = [];
      }
    }
    _syncCustomAlertRegistries();

    if (historyService.history.isNotEmpty) {
      _lastDetection = historyService.history.first;
    }

    _setupAudioListeners();

    _isInitialized = true;
    AppLogger.lifecycle(
      'AppStateService initialized (mode=${_currentMode.displayName}, hasVibrator=${hapticService.hasVibrator}, nativeTflite=${classificationService.isNativeTfliteActive}).',
    );
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLogger.lifecycle('AppLifecycleState changed: $state (monitoring=$_isMonitoring).');

    if (state == AppLifecycleState.resumed && _isMonitoring) {
      // Verify microphone capture survived backgrounding/screen-lock; recover if interrupted
      if (!audioCaptureService.isCapturing) {
        AppLogger.lifecycle('Microphone stopped while backgrounded; attempting recovery...');
        unawaited(_recoverCaptureOnResume());
      }
    }
  }

  Future<void> _recoverCaptureOnResume() async {
    final restarted = await audioCaptureService.startCapture();
    if (!restarted) {
      _isMonitoring = false;
      _statusMessage = 'Microphone capture was interrupted in background. Tap Start to resume.';
      await backgroundService.stopForegroundService();
      notifyListeners();
    } else {
      _statusMessage = null;
      notifyListeners();
    }
  }

  /// Hook into continuous microphone stream events
  void _setupAudioListeners() {
    _rmsSubscription?.cancel();
    _rmsSubscription = audioCaptureService.rmsStream.listen((rms) {
      _currentRms = rms;
      _isAudioActive = rms >= 0.002;
      final now = DateTime.now();
      if (now.difference(_lastRmsNotifyTime).inMilliseconds > 250) {
        _lastRmsNotifyTime = now;
        notifyListeners();
      }
    });

    _interruptedSubscription?.cancel();
    _interruptedSubscription = audioCaptureService.captureInterruptedStream.listen((reason) async {
      if (_isMonitoring) {
        AppLogger.audio('Capture interrupted: $reason');
        _isMonitoring = false;
        _currentRms = 0.0;
        _isAudioActive = false;
        _statusMessage = reason;
        await backgroundService.stopForegroundService();
        notifyListeners();
      }
    });

    _windowSubscription?.cancel();
    _windowSubscription = audioCaptureService.windowStream.listen((window) {
      if (_isProcessingWindow) return;
      _isProcessingWindow = true;
      unawaited(_handleAudioWindow(window));
    });
  }

  Future<void> _handleAudioWindow(Float32List window) async {
    try {
      // 1. Silence Gating: bypass inference if window has no audible energy
      if (preprocessingService.isSilent(window, threshold: 0.002)) {
        return;
      }

      // 2. Offline TensorFlow Lite Sound Classification
      final result = await classificationService.classifyAudio(window);
      if (result.soundId == AppConstants.soundOther) {
        return;
      }

      // Transient impulsive sounds (like a single 200ms dog bark in a 1s frame)
      // naturally produce slightly lower frame-averaged YAMNet scores than sustained sirens.
      final double effectiveThreshold = result.soundId == AppConstants.soundDogBark
          ? math.max(0.28, _confidenceThreshold - 0.12)
          : _confidenceThreshold;

      final effectiveConfidence = math.max(result.smoothedConfidence, result.confidence);
      if (effectiveConfidence < effectiveThreshold) {
        AppLogger.confidence(
          'Low confidence for ${result.soundId}: ${(effectiveConfidence * 100).toStringAsFixed(1)}% < ${(effectiveThreshold * 100).toStringAsFixed(0)}%.',
        );
        return;
      }

      // 3. Stability validation:
      //    - Emergency categories (fire_alarm, ambulance) trigger immediately when confident.
      //    - Impulsive transient sounds (dog_bark, doorbell, car_horn) trigger immediately
      //      when raw confidence meets effectiveThreshold (so single barks/honks aren't missed);
      //      otherwise require consecutive confirmation.
      final customAlert = _findCustomAlert(result.soundId);
      final isEmergency = result.soundId == AppConstants.soundFireAlarm ||
          result.soundId == AppConstants.soundAmbulance ||
          customAlert?.priority == AlertPriority.critical;
      final isTransientBurst = result.soundId == AppConstants.soundDogBark ||
          result.soundId == AppConstants.soundDoorbell ||
          result.soundId == AppConstants.soundCarHorn ||
          customAlert != null;
      if (!isEmergency &&
          result.consecutiveDetections < 2 &&
          !(isTransientBurst && result.confidence >= effectiveThreshold)) {
        AppLogger.classification(
          'Awaiting consecutive confirmation for ${result.soundId} (consecutive=${result.consecutiveDetections}, conf=${(result.confidence * 100).toStringAsFixed(1)}%).',
        );
        return;
      }

      // 4. Feed detection into Context-Aware Decision Engine & Trigger VibrationManager
      await processDetection(
        soundId: result.soundId,
        confidence: effectiveConfidence,
        overrideThreshold: effectiveThreshold,
      );
    } catch (e) {
      AppLogger.model('Window processing error: $e');
    } finally {
      _isProcessingWindow = false;
    }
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

    final permitted = await audioCaptureService.requestPermission();
    if (!permitted) {
      _isMonitoring = false;
      _statusMessage =
          'Microphone permission is required to monitor sounds. Please allow microphone access.';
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
      await hapticService.getAudioRingerState();
      AppLogger.lifecycle('Monitoring started in ${_currentMode.displayName}.');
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
    hapticService.resetCooldowns();
    notifyListeners();

    await hapticService.cancel();
    await audioCaptureService.stopCapture();
    await backgroundService.stopForegroundService();
    AppLogger.lifecycle('Monitoring stopped.');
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
    AppLogger.context('Switched operating mode to ${mode.displayName}.');

    if (_isMonitoring) {
      await backgroundService.updateNotification(
        title: 'Smart Haptic Alert Active',
        text: 'Listening in ${mode.displayName} mode',
      );
    }

    notifyListeners();
  }

  /// Adjust AI confidence threshold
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

  CustomSoundAlert? _findCustomAlert(String soundId) {
    for (final a in _customSoundAlerts) {
      if (a.id == soundId) return a;
    }
    return null;
  }

  void _syncCustomAlertRegistries() {
    SoundCategory.setCustomCategories(
      _customSoundAlerts.map((a) => a.toSoundCategory()),
    );
    VibrationPatterns.setCustomPatterns(
      _customSoundAlerts.map((a) => a.toVibrationPatternData()),
    );
    classificationService.setCustomAlerts(_customSoundAlerts);
  }

  Future<void> _saveCustomSoundAlerts() async {
    _syncCustomAlertRegistries();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyCustomSoundAlerts,
      CustomSoundAlert.encodeList(_customSoundAlerts),
    );
    notifyListeners();
  }

  Future<void> addCustomSound(CustomSoundAlert alert) async {
    _customSoundAlerts = [..._customSoundAlerts, alert];
    AppLogger.classMapping(
      'Added custom sound alert "${alert.name}" (YAMNet #${alert.yamnetIndex} ${alert.yamnetLabel}, priority=${alert.priority.displayName}).',
    );
    await _saveCustomSoundAlerts();
  }

  Future<void> updateCustomSound(CustomSoundAlert updated) async {
    _customSoundAlerts = _customSoundAlerts
        .map((a) => a.id == updated.id ? updated : a)
        .toList();
    AppLogger.classMapping(
      'Updated custom sound alert "${updated.name}" (priority=${updated.priority.displayName}).',
    );
    await _saveCustomSoundAlerts();
  }

  Future<void> removeCustomSound(String id) async {
    _customSoundAlerts = _customSoundAlerts.where((a) => a.id != id).toList();
    AppLogger.classMapping('Removed custom sound alert id=$id.');
    await _saveCustomSoundAlerts();
  }

  Future<void> toggleCustomSound(String id, bool enabled) async {
    _customSoundAlerts = _customSoundAlerts
        .map((a) => a.id == id ? a.copyWith(enabled: enabled) : a)
        .toList();
    await _saveCustomSoundAlerts();
  }

  /// Test play an arbitrary vibration pattern from the customization sheet
  Future<VibrationResult> testCustomVibrationPattern({
    required String label,
    required List<int> timings,
    required List<int> intensities,
    required AlertPriority priority,
  }) async {
    final result = await hapticService.testCustomTimings(
      label: label,
      timings: timings,
      intensities: intensities,
      priority: priority,
    );
    notifyListeners();
    return result;
  }

  /// Test play vibration pattern for a sound class
  Future<VibrationResult> testVibration(String soundId) async {
    final result = await hapticService.testPattern(soundId);
    notifyListeners();
    return result;
  }

  /// Manual diagnostic vibration test verifying phone motor works independently
  Future<VibrationResult> triggerDiagnosticVibration() async {
    final result = await hapticService.triggerDiagnosticTestVibration();
    notifyListeners();
    return result;
  }

  /// Process a classified sound event through the decision engine and trigger centralized VibrationManager
  Future<void> processDetection({
    required String soundId,
    required double confidence,
    double? overrideThreshold,
  }) async {
    final customAlert = _findCustomAlert(soundId);
    final decision = decisionService.evaluate(
      soundId: soundId,
      confidence: confidence,
      mode: _currentMode,
      confidenceThreshold: overrideThreshold ?? _confidenceThreshold,
      isVibrationEnabled: hapticService.isEnabled,
      customPriorityOverride: customAlert?.priority,
    );

    if (!decision.shouldAlert) return;

    // Trigger physical vibration via centralized VibrationManager and record ACTUAL outcome
    bool actuallyVibrated = false;
    if (decision.shouldVibrate) {
      final vibResult = await hapticService.vibrateForSound(
        soundId,
        priority: decision.priority,
        // Cooldown is already handled cleanly across Decision + VibrationManager
        bypassCooldown: true,
      );
      actuallyVibrated = vibResult.success;
      if (!actuallyVibrated) {
        AppLogger.vibration('Detection vibration failed for $soundId: ${vibResult.message}');
      }
    }

    final detection = SoundDetection.fromClassification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      soundId: soundId,
      confidence: confidence,
      priority: decision.priority,
      mode: _currentMode,
      vibrationTriggered: actuallyVibrated,
    );

    _lastDetection = detection;

    // Prevent history log flooding during continuous sound events
    final now = DateTime.now();
    final isDuplicateHistoryEntry = _lastHistorySoundId == soundId &&
        _lastHistoryRecordTime != null &&
        now.difference(_lastHistoryRecordTime!) < const Duration(seconds: 3) &&
        !actuallyVibrated;

    if (!isDuplicateHistoryEntry) {
      _lastHistorySoundId = soundId;
      _lastHistoryRecordTime = now;
      await historyService.addDetection(detection);
    }

    // Update persistent notification with detected sound and priority
    await backgroundService.updateNotification(
      title: 'Alert: ${detection.soundName} (${decision.priority.displayName})',
      text: decision.reason,
    );

    notifyListeners();
  }

  /// Clear all detection records from history
  Future<void> clearHistory() async {
    await historyService.clearHistory();
    _lastDetection = null;
    _lastHistorySoundId = null;
    _lastHistoryRecordTime = null;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rmsSubscription?.cancel();
    _windowSubscription?.cancel();
    _interruptedSubscription?.cancel();
    audioCaptureService.dispose();
    classificationService.dispose();
    hapticService.cancel();
    super.dispose();
  }
}
