import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/models/operating_mode.dart';
import 'package:mobile_app/models/sound_category.dart';
import 'package:mobile_app/services/app_state_service.dart';
import 'package:mobile_app/services/background_monitoring_service.dart';
import 'package:mobile_app/services/context_decision_service.dart';
import 'package:mobile_app/services/haptic_feedback_service.dart';
import 'package:mobile_app/services/sound_classification_service.dart';
import 'package:mobile_app/utils/app_constants.dart';
import 'package:mobile_app/utils/vibration_patterns.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 3: SoundClassificationService (Offline AI & Temporal Smoothing)', () {
    late SoundClassificationService service;

    setUp(() {
      service = SoundClassificationService();
    });

    tearDown(() {
      service.dispose();
    });

    test('Initializes successfully and reports model loaded state', () async {
      final loaded = await service.initialize();
      expect(loaded, isTrue);
      expect(service.isModelLoaded, isTrue);
      expect(service.labels, containsAll([
        AppConstants.soundAmbulance,
        AppConstants.soundCarHorn,
        AppConstants.soundFireAlarm,
        AppConstants.soundDoorbell,
        AppConstants.soundDogBark,
      ]));
    });

    test('Classifies silent audio window as other with zero confidence', () async {
      await service.initialize();
      final silence = List<double>.filled(16000, 0.0);
      final result = await service.classifyAudio(silence);

      expect(result.soundId, AppConstants.soundOther);
      expect(result.confidence, 0.0);
      expect(result.smoothedConfidence, 0.0);
    });

    test('Temporal smoothing smooths consecutive predictions', () async {
      await service.initialize();

      // Generate a synthetic test waveform
      final waveform = List<double>.generate(16000, (i) => (i % 2 == 0) ? 0.3 : -0.3);

      final r1 = await service.classifyAudio(waveform);
      expect(r1.confidence, greaterThan(0.0));
      expect(r1.smoothedConfidence, greaterThan(0.0));
      expect(r1.consecutiveDetections, greaterThanOrEqualTo(1));

      final r2 = await service.classifyAudio(waveform);
      expect(r2.consecutiveDetections, greaterThanOrEqualTo(1));

      service.resetHistory();
    });
  });

  group('Phase 4: ContextDecisionService (Context-Aware Prioritization)', () {
    late ContextDecisionService decisionService;

    setUp(() {
      decisionService = ContextDecisionService();
    });

    test('Home Mode: Prioritizes fire alarm (Critical) and doorbell (High), suppresses car horn', () {
      // 1. Fire alarm in Home Mode
      final fireResult = decisionService.evaluate(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.85,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(fireResult.priority, AlertPriority.critical);
      expect(fireResult.shouldAlert, isTrue);
      expect(fireResult.shouldVibrate, isTrue);

      // 2. Doorbell in Home Mode
      final doorbellResult = decisionService.evaluate(
        soundId: AppConstants.soundDoorbell,
        confidence: 0.80,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(doorbellResult.priority, AlertPriority.high);
      expect(doorbellResult.shouldAlert, isTrue);
      expect(doorbellResult.shouldVibrate, isTrue);

      // 3. Outside Car Horn in Home Mode (Suppressed to reduce nuisance alerts)
      final hornResult = decisionService.evaluate(
        soundId: AppConstants.soundCarHorn,
        confidence: 0.75,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(hornResult.priority, AlertPriority.low);
      expect(hornResult.shouldVibrate, isFalse); // Vibration suppressed
    });

    test('Road Mode: Prioritizes ambulance and car horn (Critical), suppresses doorbell', () {
      // 1. Ambulance in Road Mode
      final ambulanceResult = decisionService.evaluate(
        soundId: AppConstants.soundAmbulance,
        confidence: 0.88,
        mode: OperatingMode.road,
        confidenceThreshold: 0.70,
      );
      expect(ambulanceResult.priority, AlertPriority.critical);
      expect(ambulanceResult.shouldAlert, isTrue);
      expect(ambulanceResult.shouldVibrate, isTrue);

      // 2. Car Horn in Road Mode
      final hornResult = decisionService.evaluate(
        soundId: AppConstants.soundCarHorn,
        confidence: 0.85,
        mode: OperatingMode.road,
        confidenceThreshold: 0.70,
      );
      expect(hornResult.priority, AlertPriority.critical);
      expect(hornResult.shouldAlert, isTrue);
      expect(hornResult.shouldVibrate, isTrue);

      // 3. Doorbell in Road Mode (Suppressed on the road)
      final doorbellResult = decisionService.evaluate(
        soundId: AppConstants.soundDoorbell,
        confidence: 0.80,
        mode: OperatingMode.road,
        confidenceThreshold: 0.70,
      );
      expect(doorbellResult.shouldVibrate, isFalse);
    });

    test('Office Mode: Prioritizes fire alarm, suppresses dog bark', () {
      final fireResult = decisionService.evaluate(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.90,
        mode: OperatingMode.office,
        confidenceThreshold: 0.70,
      );
      expect(fireResult.priority, AlertPriority.critical);
      expect(fireResult.shouldAlert, isTrue);
      expect(fireResult.shouldVibrate, isTrue);

      final dogResult = decisionService.evaluate(
        soundId: AppConstants.soundDogBark,
        confidence: 0.80,
        mode: OperatingMode.office,
        confidenceThreshold: 0.70,
      );
      expect(dogResult.shouldVibrate, isFalse); // Barking suppressed in office
    });

    test('Gating: Ignores predictions below confidence threshold', () {
      final lowConfResult = decisionService.evaluate(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.55,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(lowConfResult.shouldAlert, isFalse);
      expect(lowConfResult.shouldVibrate, isFalse);
    });

    test('Debounce: Prevents continuous vibration for same sound within debounce interval', () {
      final alert1 = decisionService.evaluate(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.85,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(alert1.shouldVibrate, isTrue);

      // Immediately re-triggering same sound within 4-second window
      final alert2 = decisionService.evaluate(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.88,
        mode: OperatingMode.home,
        confidenceThreshold: 0.70,
      );
      expect(alert2.shouldAlert, isTrue);
      expect(alert2.shouldVibrate, isFalse); // Debounced!
    });
  });

  group('Phase 5: Adaptive Haptic Feedback & Vibration Patterns', () {
    late HapticFeedbackService hapticService;

    setUp(() {
      hapticService = HapticFeedbackService();
    });

    test('Vibration patterns contain required pulse rhythms for each sound', () {
      // 1. Ambulance: repeated long pulses
      const ambulance = VibrationPatterns.ambulanceSiren;
      expect(ambulance.timings, [0, 700, 250, 700, 250, 700]);

      // 2. Fire Alarm: rapid repeated pulses
      const fire = VibrationPatterns.fireAlarm;
      expect(fire.timings, [0, 180, 100, 180, 100, 180, 100, 180]);

      // 3. Car Horn: three short pulses
      const horn = VibrationPatterns.carHorn;
      expect(horn.timings, [0, 300, 150, 300, 150, 300]);

      // 4. Doorbell: two medium pulses
      const doorbell = VibrationPatterns.doorbell;
      expect(doorbell.timings, [0, 450, 200, 450]);

      // 5. Dog Barking: one short pulse
      const bark = VibrationPatterns.dogBarking;
      expect(bark.timings, [0, 250]);
    });

    test('Scales vibration pattern timings by user duration multiplier', () {
      final normal = VibrationPatterns.getScaledTimings(AppConstants.soundDoorbell, multiplier: 1.0);
      final scaled15 = VibrationPatterns.getScaledTimings(AppConstants.soundDoorbell, multiplier: 1.5);

      expect(normal, [0, 450, 200, 450]);
      expect(scaled15, [0, (450 * 1.5).round(), (200 * 1.5).round(), (450 * 1.5).round()]);
    });

    test('Service respects vibration enable/disable toggle', () async {
      await hapticService.init();
      expect(hapticService.isEnabled, isTrue);

      await hapticService.setEnabled(false);
      expect(hapticService.isEnabled, isFalse);

      await hapticService.vibrateForSound(AppConstants.soundFireAlarm);
      expect(hapticService.isCurrentlyVibrating, isFalse);

      await hapticService.setEnabled(true);
      expect(hapticService.isEnabled, isTrue);
    });
  });

  group('Phase 6: BackgroundMonitoringService Lifecycle', () {
    late BackgroundMonitoringService backgroundService;

    setUp(() {
      backgroundService = BackgroundMonitoringService();
    });

    test('Initializes and controls foreground service state gracefully', () async {
      await backgroundService.initialize();
      expect(backgroundService.isBackgroundServiceActive, isFalse);

      final started = await backgroundService.startForegroundService();
      expect(started, isTrue);
      expect(backgroundService.isBackgroundServiceActive, isTrue);

      await backgroundService.updateNotification(
        title: 'Alert: Fire Alarm',
        text: 'Critical emergency detected',
      );

      await backgroundService.stopForegroundService();
      expect(backgroundService.isBackgroundServiceActive, isFalse);
    });
  });

  group('Phase 7: End-to-End System Integration', () {
    test('End-to-end detection pipeline runs from audio input to local history', () async {
      final appState = AppStateService();
      await appState.initialize();

      expect(appState.isMonitoring, isFalse);
      expect(appState.detectionHistory.isEmpty, isTrue);

      // Start monitoring
      await appState.startMonitoring();
      expect(appState.isMonitoring, isTrue);

      // Feed high-amplitude audio chunk to simulate environmental alarm
      final audioChunk = Uint8List(2000);
      final byteData = ByteData.sublistView(audioChunk);
      for (int i = 0; i < 1000; i++) {
        // High frequency alternating burst (~3000 Hz, simulated fire alarm frequency)
        final val = (i % 6 < 3) ? 22000 : -22000;
        byteData.setInt16(i * 2, val, Endian.little);
      }

      // Feed multiple chunks to simulate continuous streaming audio
      for (int c = 0; c < 16; c++) {
        appState.audioCaptureService.feedMockPcm(audioChunk);
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(appState.currentRms, greaterThan(0.0));
      expect(appState.isAudioActive, isTrue);

      // Process direct simulated detection
      await appState.processDetection(
        soundId: AppConstants.soundFireAlarm,
        confidence: 0.92,
      );

      expect(appState.lastDetection, isNotNull);
      expect(appState.lastDetection!.soundId, AppConstants.soundFireAlarm);
      expect(appState.lastDetection!.priority, AlertPriority.critical);
      expect(appState.detectionHistory.isNotEmpty, isTrue);

      // Stop monitoring resets active indicators
      await appState.stopMonitoring();
      expect(appState.isMonitoring, isFalse);

      appState.dispose();
    });
  });
}
