import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/services/audio_capture_service.dart';
import 'package:mobile_app/services/audio_preprocessing_service.dart';
import 'package:mobile_app/services/app_state_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 2: AudioPreprocessingService & SlidingAudioBuffer', () {
    late AudioPreprocessingService preprocessor;

    setUp(() {
      preprocessor = AudioPreprocessingService(targetSampleRate: 16000);
    });

    test('Converts 16-bit PCM little-endian byte stream to normalized float samples [-1.0, 1.0]', () {
      // 4 samples: 0, 16384 (0.5), -16384 (-0.5), 32767 (~1.0)
      final bytes = Uint8List(8);
      final byteData = ByteData.sublistView(bytes);
      byteData.setInt16(0, 0, Endian.little);
      byteData.setInt16(2, 16384, Endian.little);
      byteData.setInt16(4, -16384, Endian.little);
      byteData.setInt16(6, 32767, Endian.little);

      final floats = preprocessor.pcm16ToFloat32(bytes);
      expect(floats.length, 4);
      expect(floats[0], closeTo(0.0, 0.0001));
      expect(floats[1], closeTo(0.5, 0.0001));
      expect(floats[2], closeTo(-0.5, 0.0001));
      expect(floats[3], closeTo(0.9999, 0.001));
    });

    test('Computes Root Mean Square (RMS) energy and converts to dBFS', () {
      // Complete silence
      final silence = Float32List(100);
      expect(preprocessor.computeRms(silence), 0.0);
      expect(preprocessor.rmsToDecibels(0.0), -100.0);
      expect(preprocessor.isSilent(silence), isTrue);

      // Constant full-scale amplitude (1.0)
      final fullScale = Float32List.fromList(List.filled(100, 1.0));
      expect(preprocessor.computeRms(fullScale), closeTo(1.0, 0.0001));
      expect(preprocessor.rmsToDecibels(1.0), closeTo(0.0, 0.01));
      expect(preprocessor.isSilent(fullScale), isFalse);

      // Audible sine wave (amplitude 0.2)
      final sineWave = Float32List(160);
      for (int i = 0; i < 160; i++) {
        sineWave[i] = 0.2 * math.sin(2 * math.pi * 440 * i / 16000);
      }
      final sineRms = preprocessor.computeRms(sineWave);
      expect(sineRms, closeTo(0.2 / math.sqrt(2), 0.02));
      expect(preprocessor.isSilent(sineWave), isFalse);
    });

    test('Applies high-pass pre-emphasis filter to enhance acoustic harmonics', () {
      final input = Float32List.fromList([1.0, 1.0, 1.0, 1.0]);
      final filtered = preprocessor.applyPreEmphasis(input, alpha: 0.97);

      expect(filtered.length, 4);
      expect(filtered[0], 1.0);
      expect(filtered[1], closeTo(0.03, 0.001));
      expect(filtered[2], closeTo(0.03, 0.001));
    });

    test('Applies Hamming window to minimize spectral leakage across boundaries', () {
      final input = Float32List.fromList(List.filled(64, 1.0));
      final windowed = preprocessor.applyHammingWindow(input);

      expect(windowed.length, 64);
      // Boundary values in Hamming window are 0.54 - 0.46 = 0.08
      expect(windowed[0], closeTo(0.08, 0.001));
      expect(windowed[63], closeTo(0.08, 0.001));
      // Center value is 1.0
      expect(windowed[31], closeTo(1.0, 0.02));
    });

    test('SlidingAudioBuffer correctly buffers samples and advances by hop size', () {
      final buffer = SlidingAudioBuffer(windowSize: 100, hopSize: 50);

      // Initially empty
      expect(buffer.hasWindow, isFalse);
      expect(buffer.getNextWindow(), isNull);

      // Append 80 samples (not enough for 100-sample window)
      buffer.append(List.filled(80, 0.5));
      expect(buffer.length, 80);
      expect(buffer.hasWindow, isFalse);

      // Append 40 more samples (total 120 samples)
      buffer.append(List.filled(40, 0.7));
      expect(buffer.length, 120);
      expect(buffer.hasWindow, isTrue);

      // First window of 100 samples
      final window1 = buffer.getNextWindow();
      expect(window1, isNotNull);
      expect(window1!.length, 100);
      expect(window1[0], closeTo(0.5, 0.001));
      expect(window1[79], closeTo(0.5, 0.001));
      expect(window1[80], closeTo(0.7, 0.001));

      // Buffer length after advancing by hopSize (50) is 120 - 50 = 70
      expect(buffer.length, 70);
      expect(buffer.hasWindow, isFalse);

      // Append 50 more (total 120)
      buffer.append(List.filled(50, 0.9));
      expect(buffer.hasWindow, isTrue);

      final window2 = buffer.getNextWindow();
      expect(window2, isNotNull);
      expect(window2!.length, 100);
      expect(buffer.length, 70);

      // Clear buffer
      buffer.clear();
      expect(buffer.length, 0);
      expect(buffer.hasWindow, isFalse);
    });
  });

  group('Phase 2: AudioCaptureService Lifecycle & Streaming Pipeline', () {
    late AudioCaptureService captureService;
    late AudioPreprocessingService preprocessing;

    setUp(() {
      preprocessing = AudioPreprocessingService(targetSampleRate: 16000);
      captureService = AudioCaptureService(
        preprocessing: preprocessing,
        windowSize: 1000,
        hopSize: 500,
      );
    });

    tearDown(() async {
      await captureService.dispose();
    });

    test('Initializes with idle state and closed streams', () {
      expect(captureService.isCapturing, isFalse);
      expect(captureService.isPaused, isFalse);
      expect(captureService.currentRms, 0.0);
      expect(captureService.bufferedSamples, 0);
    });

    test('Processes fed PCM byte chunks, emits RMS and generates sliding windows', () async {
      final pcmChunks = <Uint8List>[];
      final rmsValues = <double>[];
      final windows = <Float32List>[];

      captureService.pcmStream.listen((chunk) => pcmChunks.add(chunk));
      captureService.rmsStream.listen((rms) => rmsValues.add(rms));
      captureService.windowStream.listen((win) => windows.add(win));

      // Create a 600-sample 16-bit PCM chunk (1200 bytes)
      final chunkBytes = Uint8List(1200);
      final byteData = ByteData.sublistView(chunkBytes);
      for (int i = 0; i < 600; i++) {
        // Amplitude ~ 0.5 (16384 in int16)
        byteData.setInt16(i * 2, 16384, Endian.little);
      }

      // Feed Chunk 1 (600 samples)
      captureService.feedMockPcm(chunkBytes);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(captureService.isCapturing, isTrue);
      expect(pcmChunks.length, 1);
      expect(rmsValues.isNotEmpty, isTrue);
      expect(captureService.currentRms, closeTo(0.5, 0.01));
      // 600 samples is less than windowSize 1000, so 0 windows yet
      expect(windows.length, 0);
      expect(captureService.bufferedSamples, 600);

      // Feed Chunk 2 (600 samples, total 1200 samples)
      captureService.feedMockPcm(chunkBytes);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(pcmChunks.length, 2);
      // 1200 samples >= 1000: 1 window emitted, remaining 1200 - 500 = 700 samples
      expect(windows.length, 1);
      expect(windows[0].length, 1000);
      expect(captureService.bufferedSamples, 700);

      // Stop capture resets state
      await captureService.stopCapture();
      expect(captureService.isCapturing, isFalse);
      expect(captureService.bufferedSamples, 0);
    });

    test('Pause and resume control gates incoming PCM stream', () async {
      final pcmChunks = <Uint8List>[];
      captureService.pcmStream.listen((chunk) => pcmChunks.add(chunk));

      final testBytes = Uint8List(100);

      // Feed while active
      captureService.feedMockPcm(testBytes);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(pcmChunks.length, 1);

      // Pause capture
      await captureService.pauseCapture();
      expect(captureService.isPaused, isTrue);

      // Feeding while paused is ignored
      captureService.feedMockPcm(testBytes);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(pcmChunks.length, 1); // Not incremented

      // Resume capture
      await captureService.resumeCapture();
      expect(captureService.isPaused, isFalse);

      captureService.feedMockPcm(testBytes);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(pcmChunks.length, 2); // Incremented again
    });
  });

  group('Phase 2: AppStateService Audio Monitoring Integration', () {
    test('startMonitoring and stopMonitoring trigger audio capture lifecycle', () async {
      final appState = AppStateService();
      await appState.initialize();

      expect(appState.isMonitoring, isFalse);
      expect(appState.currentRms, 0.0);

      // Start monitoring
      final started = await appState.startMonitoring();
      expect(started, isTrue);
      expect(appState.isMonitoring, isTrue);

      // Simulate incoming audio through capture service
      final chunkBytes = Uint8List(800);
      final byteData = ByteData.sublistView(chunkBytes);
      for (int i = 0; i < 400; i++) {
        byteData.setInt16(i * 2, 8000, Endian.little);
      }
      appState.audioCaptureService.feedMockPcm(chunkBytes);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(appState.currentRms, greaterThan(0.0));
      expect(appState.isAudioActive, isTrue);

      // Stop monitoring
      await appState.stopMonitoring();
      expect(appState.isMonitoring, isFalse);
      expect(appState.currentRms, 0.0);
      expect(appState.isAudioActive, isFalse);

      appState.dispose();
    });
  });
}
