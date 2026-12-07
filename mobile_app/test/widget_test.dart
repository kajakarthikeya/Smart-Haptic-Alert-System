import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/models/operating_mode.dart';
import 'package:mobile_app/services/app_state_service.dart';
import 'package:mobile_app/services/audio_capture_service.dart';

class MockAudioCaptureService extends AudioCaptureService {
  bool _mockCapturing = false;

  @override
  bool get isCapturing => _mockCapturing;

  @override
  Future<bool> checkPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> startCapture({RecordConfig? customConfig}) async {
    _mockCapturing = true;
    return true;
  }

  @override
  Future<void> stopCapture() async {
    _mockCapturing = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('vibration'), (call) async => true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.smarthaptic.alert/vibration'), (call) async {
      if (call.method == 'getCapabilities') {
        return {
          'hasVibrator': true,
          'hasAmplitudeControl': true,
          'hasCustomVibrationsSupport': true,
          'sdkInt': 34,
        };
      }
      if (call.method == 'getAudioState') {
        return {
          'ringerMode': 'NORMAL',
          'audioMode': 'MODE_NORMAL',
          'ringVolume': 5,
          'notificationVolume': 5,
        };
      }
      return true;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/permissions/methods'), (call) async => 1);

    bool fgRunning = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_foreground_task/methods'), (call) async {
      if (call.method == 'isRunningService') return fgRunning;
      if (call.method == 'startService') {
        fgRunning = true;
        return true;
      }
      if (call.method == 'stopService') {
        fgRunning = false;
        return true;
      }
      return true;
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('com.llfbandit.record/messages'), (call) async {
      if (call.method == 'create') return 'mock_rec_id';
      if (call.method == 'hasPermission') return true;
      if (call.method == 'isRecording') return false;
      if (call.method == 'isPaused') return false;
      if (call.method == 'startStream') return null;
      if (call.method == 'stop') return null;
      return true;
    });
  });

  Future<AppStateService> createInitializedTestAppState(WidgetTester tester) async {
    final appState = AppStateService(customAudioCaptureService: MockAudioCaptureService());
    addTearDown(appState.dispose);
    await tester.runAsync(() => appState.initialize());
    return appState;
  }

  Widget createTestApp(AppStateService appState) {
    return ChangeNotifierProvider<AppStateService>.value(
      value: appState,
      child: const SmartHapticAlertApp(),
    );
  }

  void configurePhoneDimensions(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
  }

  testWidgets('Phase 1: App launches and renders Home Dashboard with branding and navigation', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Verify Project Branding & Title
    expect(find.text('Smart Haptic Alert'), findsOneWidget);
    expect(find.text('Offline Assistive AI'), findsOneWidget);

    // Verify Status Banner & Start Button
    expect(find.text('START MONITORING'), findsOneWidget);
    expect(find.text('Environmental Monitoring Paused'), findsOneWidget);

    // Verify Navigation Tabs & Mode Elements
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Modes'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Vibration'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Phase 1: Start/Stop Monitoring button toggles monitoring state', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    expect(appState.isMonitoring, isFalse);
    expect(find.text('START MONITORING'), findsOneWidget);
    expect(find.text('IDLE'), findsOneWidget);

    // Tap Start Monitoring
    await tester.tap(find.text('START MONITORING'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(appState.isMonitoring, isTrue);
    expect(find.text('STOP MONITORING'), findsOneWidget);
    expect(find.text('LISTENING'), findsOneWidget);
    expect(find.text('Continuous Sound Monitoring Active'), findsOneWidget);

    // Tap Stop Monitoring
    await tester.tap(find.text('STOP MONITORING'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(appState.isMonitoring, isFalse);
    expect(find.text('START MONITORING'), findsOneWidget);
  });

  testWidgets('Phase 1: Mode Selection screen highlights and updates active operating mode', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Navigate to Modes tab
    await tester.tap(find.byIcon(Icons.alt_route_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Operating Modes'), findsOneWidget);
    expect(find.text('Home Mode'), findsWidgets);
    expect(find.text('Road Mode'), findsWidgets);
    expect(find.text('Office Mode'), findsWidgets);

    // Switch to Road Mode
    await tester.tap(find.text('Road Mode').first);
    await tester.pumpAndSettle();

    expect(appState.currentMode, OperatingMode.road);

    // Switch to Office Mode
    await tester.tap(find.text('Office Mode').first);
    await tester.pumpAndSettle();

    expect(appState.currentMode, OperatingMode.office);
  });

  testWidgets('Phase 1: History Screen displays empty state and filter chips', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Navigate to History tab
    await tester.tap(find.byIcon(Icons.history_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Detection History'), findsOneWidget);
    expect(find.text('All Alerts'), findsOneWidget);
    expect(find.text('Critical'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
    expect(find.text('No Detections Logged'), findsOneWidget);
  });

  testWidgets('Phase 1: Vibration Screen provides pattern testing and duration adjustments', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Navigate to Vibration tab
    await tester.tap(find.byIcon(Icons.vibration_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Vibration Settings'), findsOneWidget);
    expect(find.text('Haptic Alerts'), findsOneWidget);
    expect(find.text('TEST PHONE VIBRATION MOTOR'), findsOneWidget);
    expect(find.text('Short (200ms)'), findsOneWidget);
    expect(find.text('Long (1.0s)'), findsOneWidget);
    expect(find.text('Repeated'), findsOneWidget);
    expect(find.text('Emergency Siren (Ambulance)'), findsOneWidget);
    expect(find.text('FIRE ALARM'), findsOneWidget);
    expect(find.text('Vehicle / Car Horn'), findsOneWidget);
    expect(find.text('Doorbell'), findsOneWidget);
    expect(find.text('Dog Barking'), findsOneWidget);

    // Test Ambulance pattern tap and pump until vibration finishes
    final testButtons = find.text('TEST VIBRATION PATTERN');
    expect(testButtons, findsNWidgets(5));
    await tester.tap(testButtons.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3000));
  });

  testWidgets('Phase 1: Settings Screen displays offline AI, permissions, and threshold controls', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Navigate to Settings tab
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Settings & Diagnostics'), findsOneWidget);
    expect(find.text('Microphone Permission'), findsOneWidget);
    expect(find.text('Background Monitoring'), findsOneWidget);
    expect(find.text('Offline AI Engine'), findsOneWidget);
    expect(find.text('Minimum Confidence Threshold'), findsOneWidget);
    expect(find.text('45%'), findsOneWidget);

    // Tap About dialog
    await tester.tap(find.text('About Smart Haptic Alert System'));
    await tester.pumpAndSettle();

    expect(find.textContaining('100% Smartphone Hardware: Operates entirely using the built-in microphone and phone vibration motor.'), findsOneWidget);
  });

  testWidgets('Phase 1: Sound detection event updates Dashboard card and Detection History', (WidgetTester tester) async {
    configurePhoneDimensions(tester);
    final appState = await createInitializedTestAppState(tester);

    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Initially no sound
    expect(find.text('No Sound Detected Yet'), findsOneWidget);

    // Process a detection: Fire Alarm (Critical in Home Mode)
    await appState.processDetection(soundId: 'fire_alarm', confidence: 0.95);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));

    expect(find.text('FIRE ALARM'), findsOneWidget);
    expect(find.text('95.0%'), findsOneWidget);
    expect(find.text('CRITICAL'), findsOneWidget);

    // Navigate to History tab and verify it was logged
    await tester.tap(find.byIcon(Icons.history_outlined));
    await tester.pumpAndSettle();

    expect(find.text('FIRE ALARM'), findsOneWidget);
    expect(find.text('CRITICAL'), findsOneWidget);
  });

  testWidgets('Responsive layout: Zero pixel overflow across all 5 tabs on 320dp-wide phone & 1.25x text scale', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.25; // Exact SM-E225F (320x711 logical dp)
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    final appState = await createInitializedTestAppState(tester);
    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Active monitoring + long label detection ("EMERGENCY SIREN")
    await tester.tap(find.text('START MONITORING'));
    await tester.pump();
    await appState.processDetection(soundId: 'ambulance', confidence: 0.94);
    await appState.processDetection(soundId: 'fire_alarm', confidence: 0.96);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));

    // Verify all 5 tabs render and scroll cleanly with 0 layout/overflow errors
    await tester.tap(find.byIcon(Icons.alt_route_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.history_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.vibration_outlined));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();

    // Stop monitoring cleanly
    await tester.tap(find.byIcon(Icons.dashboard_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('STOP MONITORING'));
    await tester.pumpAndSettle();
  });

  testWidgets('Custom Sound UI: Add, select Critical/Medium/Low & Vibration, test, and verify zero overflow on 320dp phone', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.25;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final appState = await createInitializedTestAppState(tester);
    await tester.pumpWidget(createTestApp(appState));
    await tester.pumpAndSettle();

    // Open Vibration tab, scroll to Custom Sound Alerts, and open Add Custom Sound editor
    await tester.tap(find.byIcon(Icons.vibration_outlined));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Add Sound'),
      250.0,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.text('CUSTOM SOUND ALERTS'), findsOneWidget);
    await tester.tap(find.text('Add Sound'));
    await tester.pumpAndSettle();

    expect(find.text('Add Custom Sound Alert'), findsOneWidget);

    // Pick Door Knock preset, switch critical level to Medium, select Custom Pulses, then save
    await tester.tap(find.text('Door Knock'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Medium'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Custom Pulses'));
    await tester.tap(find.text('Custom Pulses'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Test'));
    await tester.tap(find.text('Test'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    await tester.ensureVisible(find.text('SAVE CUSTOM SOUND'));
    await tester.tap(find.text('SAVE CUSTOM SOUND'));
    await tester.pumpAndSettle();

    expect(appState.customSoundAlerts.length, 1);
    expect(appState.customSoundAlerts.first.name, 'Door Knock');
    expect(find.text('Door Knock'), findsOneWidget);

    // Clean up
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(appState.customSoundAlerts, isEmpty);
  });
}
