import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';
import 'audio_preprocessing_service.dart';

/// Service responsible for continuous phone microphone audio capture.
///
/// Features:
/// - Direct 16 kHz 16-bit Mono PCM streaming from built-in smartphone microphone.
/// - In-memory sliding window buffering (1.0 second windows with 50% overlap).
/// - Zero audio saving to disk.
/// - Disables hardware AGC/NS/EC so acoustic alarm envelopes remain intact for YAMNet.
/// - Notifies listeners if the underlying OS audio stream closes unexpectedly.
class AudioCaptureService {
  AudioRecorder? _recorder;
  final AudioPreprocessingService _preprocessing;
  final SlidingAudioBuffer _slidingBuffer;

  // Stream Controllers
  final StreamController<Uint8List> _pcmStreamController = StreamController<Uint8List>.broadcast();
  final StreamController<Float32List> _windowStreamController = StreamController<Float32List>.broadcast();
  final StreamController<double> _rmsStreamController = StreamController<double>.broadcast();
  final StreamController<String> _captureInterruptedController = StreamController<String>.broadcast();

  // Internal state
  StreamSubscription<Uint8List>? _rawStreamSubscription;
  bool _isCapturing = false;
  bool _isPaused = false;
  bool _hasPermission = false;
  double _lastRms = 0.0;
  DateTime _lastFrameLogTime = DateTime.fromMillisecondsSinceEpoch(0);
  int _framesSinceLastLog = 0;

  AudioCaptureService({
    AudioRecorder? recorder,
    AudioPreprocessingService? preprocessing,
    int windowSize = 15600,
    int hopSize = 4000,
  })  : _recorder = recorder,
        _preprocessing = preprocessing ?? AudioPreprocessingService(),
        _slidingBuffer = SlidingAudioBuffer(windowSize: windowSize, hopSize: hopSize);

  // Getters
  bool get isCapturing => _isCapturing;
  bool get isPaused => _isPaused;
  bool get hasPermission => _hasPermission;
  double get currentRms => _lastRms;
  int get bufferedSamples => _slidingBuffer.length;

  Stream<Uint8List> get pcmStream => _pcmStreamController.stream;
  Stream<Float32List> get windowStream => _windowStreamController.stream;
  Stream<double> get rmsStream => _rmsStreamController.stream;
  Stream<String> get captureInterruptedStream => _captureInterruptedController.stream;

  AudioRecorder _getOrCreateRecorder() {
    return _recorder ??= AudioRecorder();
  }

  /// Check whether microphone recording permission has been granted
  Future<bool> checkPermission() async {
    try {
      final status = await Permission.microphone.status;
      _hasPermission = status.isGranted;
      return _hasPermission;
    } on MissingPluginException {
      _hasPermission = true;
      return true;
    } catch (_) {
      try {
        final recorder = _getOrCreateRecorder();
        _hasPermission = await recorder.hasPermission();
        return _hasPermission;
      } on MissingPluginException {
        _hasPermission = true;
        return true;
      } catch (_) {
        return _hasPermission;
      }
    }
  }

  /// Request microphone permission from the user
  Future<bool> requestPermission() async {
    try {
      final status = await Permission.microphone.request();
      _hasPermission = status.isGranted;
      if (_hasPermission) {
        AppLogger.audio('Microphone permission granted.');
        return true;
      }
    } on MissingPluginException {
      _hasPermission = true;
      return true;
    } catch (e) {
      AppLogger.audio('Permission request exception: $e');
    }

    try {
      final recorder = _getOrCreateRecorder();
      _hasPermission = await recorder.hasPermission();
      return _hasPermission;
    } on MissingPluginException {
      _hasPermission = true;
      return true;
    } catch (_) {
      return _hasPermission;
    }
  }

  /// Initiate continuous smartphone microphone audio stream capture.
  Future<bool> startCapture({RecordConfig? customConfig}) async {
    if (_isCapturing) {
      if (_isPaused) {
        await resumeCapture();
        return true;
      }
      return true;
    }

    final permitted = await requestPermission();
    if (!permitted) {
      AppLogger.audio('Microphone permission denied by user.');
      _isCapturing = false;
      return false;
    }

    try {
      final recorder = _getOrCreateRecorder();

      // Disable AGC, Echo Cancellation, and Noise Suppression so high-pitched
      // fire alarms and impulsive dog barks are not attenuated or distorted.
      // Explicitly keep Android AudioManager in modeNormal with mic source so
      // recording NEVER changes ringer mode, call routing, or media volume.
      final config = customConfig ??
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: AppConstants.sampleRate, // 16000 Hz
            numChannels: AppConstants.audioChannels, // Mono (1)
            autoGain: false,
            echoCancel: false,
            noiseSuppress: false,
            androidConfig: AndroidRecordConfig(
              audioSource: AndroidAudioSource.mic,
              audioManagerMode: AudioManagerMode.modeNormal,
              manageBluetooth: false,
              speakerphone: false,
            ),
          );

      final stream = await recorder.startStream(config);

      _slidingBuffer.clear();
      _isCapturing = true;
      _isPaused = false;
      _framesSinceLastLog = 0;

      AppLogger.audio(
        'Microphone initialized (16kHz PCM16 Mono, AGC=off, NS=off, EC=off).',
      );

      _rawStreamSubscription = stream.listen(
        _processIncomingPcmChunk,
        onError: (err) {
          AppLogger.audio('Microphone stream error: $err');
          _handleUnexpectedStop('Microphone stream error: $err');
        },
        onDone: () {
          AppLogger.audio('Microphone stream closed by OS.');
          _handleUnexpectedStop('Microphone stream closed by system.');
        },
        cancelOnError: false,
      );

      return true;
    } on MissingPluginException catch (e) {
      AppLogger.audio('Native recorder unavailable (test mode): $e');
      _slidingBuffer.clear();
      _isCapturing = true;
      _isPaused = false;
      return true;
    } catch (e) {
      AppLogger.audio('startCapture failed: $e');
      _isCapturing = false;
      return false;
    }
  }

  Future<void> _handleUnexpectedStop(String reason) async {
    final wasCapturing = _isCapturing;
    await stopCapture();
    if (wasCapturing && !_captureInterruptedController.isClosed) {
      _captureInterruptedController.add(reason);
    }
  }

  /// Internal handler for real-time PCM audio chunks
  void _processIncomingPcmChunk(Uint8List chunk) {
    if (!_isCapturing || _isPaused || chunk.isEmpty) return;

    if (!_pcmStreamController.isClosed) {
      _pcmStreamController.add(chunk);
    }

    final floatSamples = _preprocessing.pcm16ToFloat32(chunk);
    if (floatSamples.isEmpty) return;

    _lastRms = _preprocessing.computeRms(floatSamples);
    if (!_rmsStreamController.isClosed) {
      _rmsStreamController.add(_lastRms);
    }

    _framesSinceLastLog++;
    final now = DateTime.now();
    if (now.difference(_lastFrameLogTime).inSeconds >= 5) {
      _lastFrameLogTime = now;
      AppLogger.audio(
        'Audio frames received (count=$_framesSinceLastLog, lastChunkSamples=${floatSamples.length}, rms=${_lastRms.toStringAsFixed(4)}).',
      );
      _framesSinceLastLog = 0;
    }

    _slidingBuffer.appendFloat32(floatSamples);

    while (_slidingBuffer.hasWindow) {
      final window = _slidingBuffer.getNextWindow();
      if (window != null && !_windowStreamController.isClosed) {
        _windowStreamController.add(window);
      }
    }
  }

  /// Pause microphone streaming temporarily without tearing down resources
  Future<void> pauseCapture() async {
    if (!_isCapturing || _isPaused) return;
    _isPaused = true;

    try {
      final recorder = _recorder;
      if (recorder != null) {
        await recorder.pause();
      }
      AppLogger.audio('Microphone capture paused.');
    } catch (e) {
      AppLogger.audio('pauseCapture exception: $e');
    }
  }

  /// Resume microphone streaming after a pause
  Future<void> resumeCapture() async {
    if (!_isCapturing || !_isPaused) return;
    _isPaused = false;

    try {
      final recorder = _recorder;
      if (recorder != null) {
        await recorder.resume();
      }
      AppLogger.audio('Microphone capture resumed.');
    } catch (e) {
      AppLogger.audio('resumeCapture exception: $e');
    }
  }

  /// Completely stop microphone audio capture and reset buffer
  Future<void> stopCapture() async {
    if (!_isCapturing && !_isPaused) return;

    try {
      await _rawStreamSubscription?.cancel();
      _rawStreamSubscription = null;

      final recorder = _recorder;
      if (recorder != null) {
        await recorder.stop();
      }
    } catch (e) {
      AppLogger.audio('stopCapture exception: $e');
    } finally {
      _isCapturing = false;
      _isPaused = false;
      _lastRms = 0.0;
      _slidingBuffer.clear();
      AppLogger.audio('Microphone capture stopped.');
    }
  }

  /// For unit testing and emulators: inject mock PCM bytes into the pipeline
  void feedMockPcm(Uint8List chunk) {
    _isCapturing = true;
    _processIncomingPcmChunk(chunk);
  }

  /// Clean up and release native microphone hardware handles
  Future<void> dispose() async {
    await stopCapture();
    await _rawStreamSubscription?.cancel();
    await _pcmStreamController.close();
    await _windowStreamController.close();
    await _rmsStreamController.close();
    await _captureInterruptedController.close();

    final recorder = _recorder;
    if (recorder != null) {
      try {
        await recorder.dispose();
      } catch (_) {}
      _recorder = null;
    }
  }
}
