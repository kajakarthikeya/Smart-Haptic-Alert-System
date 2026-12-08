import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/models/custom_sound_alert.dart';
import 'package:mobile_app/models/operating_mode.dart';
import 'package:mobile_app/models/sound_category.dart';
import 'package:mobile_app/services/app_state_service.dart';
import 'package:mobile_app/services/background_monitoring_service.dart';
import 'package:mobile_app/services/context_decision_service.dart';
import 'package:mobile_app/services/haptic_feedback_service.dart';
import 'package:mobile_app/services/sound_classification_service.dart';
import 'package:mobile_app/services/vibration_manager.dart';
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
      // 1. Ambulance: strong repeated vibration
      const ambulance = VibrationPatterns.ambulanceSiren;
      expect(ambulance.timings, [0, 650, 200, 650, 200, 650]);

      // 2. Fire Alarm: strong repeated emergency vibration
      const fire = VibrationPatterns.fireAlarm;
      expect(fire.timings, [0, 400, 120, 400, 120, 400, 120, 400]);

      // 3. Vehicle / Car Horn: two distinct vibrations
      const horn = VibrationPatterns.carHorn;
      expect(horn.timings, [0, 400, 200, 400]);

      // 4. Doorbell: three short vibrations
      const doorbell = VibrationPatterns.doorbell;
      expect(doorbell.timings, [0, 220, 140, 220, 140, 220]);

      // 5. Dog Barking: two short vibrations
      const bark = VibrationPatterns.dogBarking;
      expect(bark.timings, [0, 200, 150, 200]);
    });

    test('Scales vibration pattern timings by user duration multiplier', () {
      final normal = VibrationPatterns.getScaledTimings(AppConstants.soundDoorbell, multiplier: 1.0);
      final scaled15 = VibrationPatterns.getScaledTimings(AppConstants.soundDoorbell, multiplier: 1.5);

      expect(normal, [0, 220, 140, 220, 140, 220]);
      expect(scaled15, [0, (220 * 1.5).round(), (140 * 1.5).round(), (220 * 1.5).round(), (140 * 1.5).round(), (220 * 1.5).round()]);
    });

    test('Service respects vibration enable/disable toggle', () async {
      await hapticService.init();
      expect(hapticService.isEnabled, isTrue);

      await hapticService.setEnabled(false);
      expect(hapticService.isEnabled, isFalse);

      final res = await hapticService.vibrateForSound(AppConstants.soundFireAlarm);
      expect(res.success, isFalse);
      expect(hapticService.isCurrentlyVibrating, isFalse);

      await hapticService.setEnabled(true);
      expect(hapticService.isEnabled, isTrue);
    });

    test('VibrationManager preempts low-priority vibration for critical fire alarm and enforces per-sound cooldowns', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('com.smarthaptic.alert/vibration'), (call) async {
        if (call.method == 'getCapabilities') {
          return {'hasVibrator': true, 'hasAmplitudeControl': true, 'hasCustomVibrationsSupport': true, 'sdkInt': 34};
        }
        return true;
      });

      final manager = VibrationManager();
      await manager.init();
      expect(manager.hasVibrator, isTrue);

      final doorbellRes = await manager.vibrateForSound(
        AppConstants.soundDoorbell,
        priority: AlertPriority.medium,
      );
      expect(doorbellRes.success, isTrue);
      expect(manager.isCurrentlyVibrating, isTrue);

      // Critical fire alarm must immediately preempt active doorbell vibration
      final fireRes = await manager.vibrateForSound(
        AppConstants.soundFireAlarm,
        priority: AlertPriority.critical,
      );
      expect(fireRes.success, isTrue);
      expect(fireRes.priority, AlertPriority.critical);

      // Immediate duplicate fire_alarm within cooldown should be suppressed
      final dupFire = await manager.vibrateForSound(
        AppConstants.soundFireAlarm,
        priority: AlertPriority.critical,
      );
      expect(dupFire.success, isFalse);

      // Manual Short, Long, and Repeated diagnostic motor tests
      final shortRes = await manager.testShortVibration();
      expect(shortRes.success, isTrue);
      expect(shortRes.durationMs, 200);

      final longRes = await manager.testLongVibration();
      expect(longRes.success, isTrue);
      expect(longRes.durationMs, 1000);

      final repeatedRes = await manager.testRepeatedVibration();
      expect(repeatedRes.success, isTrue);

      await manager.cancel();
    });

    test('Fire alarm high-frequency tone classifies as fire_alarm and never doorbell/car_horn', () async {
      final cls = SoundClassificationService();
      await cls.initialize();

      // 3000 Hz alarm tone at 16 kHz
      final fireTone = List<double>.generate(
        16000,
        (i) => 0.4 * math.sin(2 * math.pi * 3000 * i / 16000),
      );
      final res = await cls.classifyAudio(fireTone);
      expect(res.soundId, AppConstants.soundFireAlarm);
      expect(SoundCategory.get(res.soundId).label, 'FIRE ALARM');
      expect(SoundCategory.get(res.soundId).category, 'EMERGENCY');
      cls.dispose();
    });

    test('YAMNet 521-class aggregation: piezo fire alarm with Beep/bleep (475) maps to fire_alarm, not car_horn', () {
      final cls = SoundClassificationService();
      final probs = List<double>.filled(521, 0.0);
      // Simulated T3 piezo fire/smoke alarm activation: Fire alarm (394), Smoke alarm (393), Beep (475)
      probs[394] = 0.46;
      probs[393] = 0.41;
      probs[382] = 0.25;
      probs[475] = 0.58; // Previously hijacked car_horn

      final scores = cls.aggregateYamnetScores(probs);
      expect(scores[AppConstants.soundFireAlarm]!, greaterThan(scores[AppConstants.soundCarHorn]!));
      expect(scores[AppConstants.soundFireAlarm]!, greaterThan(0.55));
      expect(scores[AppConstants.soundCarHorn]!, lessThan(0.10));
      cls.dispose();
    });

    test('YAMNet 521-class aggregation: car_horn and dog_bark are accurately scored and separated', () {
      final cls = SoundClassificationService();

      // Car horn vector
      final hornProbs = List<double>.filled(521, 0.0);
      hornProbs[302] = 0.62; // Vehicle horn, car horn, honking
      hornProbs[303] = 0.28; // Toot
      final hornScores = cls.aggregateYamnetScores(hornProbs);
      expect(hornScores[AppConstants.soundCarHorn]!, greaterThan(hornScores[AppConstants.soundFireAlarm]!));
      expect(hornScores[AppConstants.soundCarHorn]!, greaterThan(0.65));

      // Dog bark vector (short impulsive bark with moderate multi-cue probabilities)
      final barkProbs = List<double>.filled(521, 0.0);
      barkProbs[70] = 0.30; // Bark
      barkProbs[69] = 0.24; // Dog
      barkProbs[68] = 0.20; // Domestic animals, pets
      final barkScores = cls.aggregateYamnetScores(barkProbs);
      expect(barkScores[AppConstants.soundDogBark]!, greaterThan(0.35));
      expect(barkScores[AppConstants.soundDogBark]!, greaterThan(barkScores[AppConstants.soundCarHorn]!));
      cls.dispose();
    });

    test('Impulsive dog bark synthetic burst classifies as dog_bark', () async {
      final cls = SoundClassificationService();
      await cls.initialize();

      // 250ms burst (4000 samples) at ~600 Hz inside 1.0s window -> high normVariance, low-mid ZCR
      final barkWave = List<double>.generate(16000, (i) {
        if (i >= 2000 && i < 6000) {
          return 0.5 * math.sin(2 * math.pi * 600 * i / 16000);
        }
        return 0.001;
      });
      final res = await cls.classifyAudio(barkWave);
      expect(res.soundId, AppConstants.soundDogBark);
      expect(SoundCategory.get(res.soundId).label, 'Dog Barking');
      cls.dispose();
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

    test('Custom Sound Alerts: add, persist, classify via YAMNet index, respect priority & vibrate without altering built-ins', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('com.smarthaptic.alert/vibration'), (call) async {
        if (call.method == 'getCapabilities') {
          return {'hasVibrator': true, 'hasAmplitudeControl': true, 'hasCustomVibrationsSupport': true, 'sdkInt': 34};
        }
        return true;
      });

      final appState = AppStateService();
      await appState.initialize();

      final customTimings = CustomSoundAlert.buildCustomTimings(
        pulseCount: 3,
        pulseMs: 250,
        pauseMs: 120,
      );
      expect(customTimings, [0, 250, 120, 250, 120, 250]);

      final customBabyCry = CustomSoundAlert(
        id: 'custom_baby_cry',
        name: 'Baby Crying Alert',
        yamnetIndex: 20, // Baby cry, infant cry
        yamnetLabel: 'Baby cry, infant cry',
        vibrationPresetId: 'custom',
        vibrationTimings: customTimings,
        priority: AlertPriority.critical,
      );
      await appState.addCustomSound(customBabyCry);
      expect(appState.customSoundAlerts.length, 1);

      // Verify YAMNet scoring picks up the custom sound index cleanly while built-ins stay untouched
      final probs = List<double>.filled(521, 0.0);
      probs[20] = 0.78;
      final scores = appState.classificationService.aggregateYamnetScores(probs);
      expect(scores['custom_baby_cry'], closeTo(0.78, 0.001));
      expect(scores[AppConstants.soundFireAlarm], 0.0);

      // Process detection and verify custom critical priority & custom pattern vibration
      await appState.processDetection(soundId: 'custom_baby_cry', confidence: 0.78);
      expect(appState.lastDetection?.soundLabel, 'Baby Crying Alert');
      expect(appState.lastDetection?.priority, AlertPriority.critical);
      expect(appState.lastDetection?.vibrationTriggered, isTrue);

      // Verify Low and Medium priority custom levels work accurately across modes
      const customKnock = CustomSoundAlert(
        id: 'custom_knock',
        name: 'Door Knock',
        yamnetIndex: 353,
        yamnetLabel: 'Knock',
        vibrationPresetId: 'two_taps',
        vibrationTimings: [0, 200, 150, 200],
        priority: AlertPriority.medium,
      );
      await appState.addCustomSound(customKnock);
      await appState.setOperatingMode(OperatingMode.road);
      await appState.processDetection(soundId: 'custom_knock', confidence: 0.70);
      expect(appState.lastDetection?.soundLabel, 'Door Knock');
      expect(appState.lastDetection?.priority, AlertPriority.medium);

      // Verify persistence across AppStateService reload
      final reloaded = AppStateService();
      await reloaded.initialize();
      expect(reloaded.customSoundAlerts.length, 2);
      expect(reloaded.customSoundAlerts.first.name, 'Baby Crying Alert');
      expect(reloaded.customSoundAlerts.last.priority, AlertPriority.medium);

      // Clean up custom static registries
      await reloaded.removeCustomSound('custom_baby_cry');
      await reloaded.removeCustomSound('custom_knock');
      appState.dispose();
      reloaded.dispose();
    });

    test('Car Horn YAMNet co-occurrence, continuous sound transitions, and no-false-No-Vibration lockouts', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('com.smarthaptic.alert/vibration'), (call) async {
        if (call.method == 'getCapabilities') {
          return {'hasVibrator': true, 'hasAmplitudeControl': true, 'hasCustomVibrationsSupport': true, 'sdkInt': 34};
        }
        return true;
      });

      final appState = AppStateService();
      await appState.initialize();
      await appState.setOperatingMode(OperatingMode.road);

      // 1. Short/distant car horn with moderate Vehicle horn (302) + Vehicle (294) + Motor vehicle (300)
      final hornProbs = List<double>.filled(521, 0.0);
      hornProbs[294] = 0.35; // Vehicle
      hornProbs[300] = 0.25; // Motor vehicle (road)
      hornProbs[302] = 0.22; // Vehicle horn, car horn, honking
      final hornScores = appState.classificationService.aggregateYamnetScores(hornProbs);
      expect(hornScores[AppConstants.soundCarHorn]!, greaterThan(0.35));

      // 2. Rapid continuous switching: fire_alarm -> car_horn -> fire_alarm -> duplicate fire_alarm
      await appState.processDetection(soundId: AppConstants.soundFireAlarm, confidence: 0.85);
      expect(appState.lastDetection?.soundId, AppConstants.soundFireAlarm);
      expect(appState.lastDetection?.vibrationTriggered, isTrue);

      // Switch immediately to car_horn (within < 1s): must clear cooldown and vibrate immediately!
      await appState.processDetection(soundId: AppConstants.soundCarHorn, confidence: 0.72);
      expect(appState.lastDetection?.soundId, AppConstants.soundCarHorn);
      expect(appState.lastDetection?.vibrationTriggered, isTrue);

      // Switch immediately back to fire_alarm: must vibrate immediately!
      await appState.processDetection(soundId: AppConstants.soundFireAlarm, confidence: 0.90);
      expect(appState.lastDetection?.soundId, AppConstants.soundFireAlarm);
      expect(appState.lastDetection?.vibrationTriggered, isTrue);

      // Repeat exact same fire_alarm within cooldown: must NOT overwrite card with "No Vibration"
      await appState.processDetection(soundId: AppConstants.soundFireAlarm, confidence: 0.91);
      expect(appState.lastDetection?.vibrationTriggered, isTrue);

      appState.dispose();
    });
  });
}
