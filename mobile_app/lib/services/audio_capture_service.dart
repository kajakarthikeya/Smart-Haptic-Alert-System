import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../utils/app_constants.dart';
import 'audio_preprocessing_service.dart';

/// Service responsible for continuous phone microphone audio capture.
///
/// Features:
/// - Direct 16 kHz 16-bit Mono PCM streaming from built-in smartphone microphone.
/// - In-memory sliding window buffering (1.0 second windows with 50% overlap).
/// - Zero audio saving to disk (preserves user privacy and flash storage).
/// - Dynamic RMS energy level calculation for silence gating and battery savings.
/// - Controls: Start, Pause, Resume, Stop.
/// - Robust microphone permission checking and handling.
/// - Testable architecture supporting mock PCM injection.
class AudioCaptureService {
  AudioRecorder? _recorder;
  final AudioPreprocessingService _preprocessing;
  final SlidingAudioBuffer _slidingBuffer;

  // Stream Controllers
  final StreamController<Uint8List> _pcmStreamController = StreamController<Uint8List>.broadcast();
  final StreamController<Float32List> _windowStreamController = StreamController<Float32List>.broadcast();
  final StreamController<double> _rmsStreamController = StreamController<double>.broadcast();

  // Internal state
  StreamSubscription<Uint8List>? _rawStreamSubscription;
  bool _isCapturing = false;
  bool _isPaused = false;
  bool _hasPermission = false;
  double _lastRms = 0.0;

  AudioCaptureService({
    AudioRecorder? recorder,
    AudioPreprocessingService? preprocessing,
    int windowSize = 16000,
    int hopSize = 8000,
  })  : _recorder = recorder,
        _preprocessing = preprocessing ?? AudioPreprocessingService(),
        _slidingBuffer = SlidingAudioBuffer(windowSize: windowSize, hopSize: hopSize);

  // Getters
  bool get isCapturing => _isCapturing;
  bool get isPaused => _isPaused;
  bool get hasPermission => _hasPermission;
  double get currentRms => _lastRms;
  int get bufferedSamples => _slidingBuffer.length;

  /// Raw 16-bit PCM byte stream directly from the microphone
  Stream<Uint8List> get pcmStream => _pcmStreamController.stream;

  /// Formatted sliding audio window stream (16,000 float samples [-1.0, 1.0])
  Stream<Float32List> get windowStream => _windowStreamController.stream;

  /// Real-time RMS audio level stream (0.0 to 1.0)
  Stream<double> get rmsStream => _rmsStreamController.stream;

  AudioRecorder _getOrCreateRecorder() {
    return _recorder ??= AudioRecorder();
  }

  /// Check whether microphone recording permission has been granted
  Future<bool> checkPermission() async {
    try {
      final status = await Permission.microphone.status;
      _hasPermission = status.isGranted;
      return _hasPermission;
    } on MissingPluginException catch (_) {
      _hasPermission = true;
      return true;
    } catch (e) {
      try {
        final recorder = _getOrCreateRecorder();
        _hasPermission = await recorder.hasPermission();
        return _hasPermission;
      } on MissingPluginException catch (_) {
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
      if (_hasPermission) return true;
    } on MissingPluginException catch (_) {
      _hasPermission = true;
      return true;
    } catch (e) {
      debugPrint('AudioCaptureService: Permission request exception: $e');
    }

    try {
      final recorder = _getOrCreateRecorder();
      _hasPermission = await recorder.hasPermission();
      return _hasPermission;
    } on MissingPluginException catch (_) {
      _hasPermission = true;
      return true;
    } catch (_) {
      return _hasPermission;
    }
  }

  /// Initiate continuous smartphone microphone audio stream capture.
  /// Audio is processed directly in memory without writing to disk.
  Future<bool> startCapture({RecordConfig? customConfig}) async {
    if (_isCapturing) {
      if (_isPaused) {
        await resumeCapture();
        return true;
      }
      return true;
    }

    // Verify microphone permission
    final permitted = await requestPermission();
    if (!permitted) {
      debugPrint('AudioCaptureService: Microphone permission denied by user.');
      _isCapturing = false;
      return false;
    }

    try {
      final recorder = _getOrCreateRecorder();

      // Configure for 16kHz 16-bit Mono PCM (standard for environmental sound ML)
      final config = customConfig ??
          const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: AppConstants.sampleRate, // 16000 Hz
            numChannels: AppConstants.audioChannels, // Mono (1)
            autoGain: true,
            echoCancel: false,    // Do not filter acoustic alarms or sirens
            noiseSuppress: false, // Do not attenuate ambient environmental sounds
          );

      final stream = await recorder.startStream(config);

      _slidingBuffer.clear();
      _isCapturing = true;
      _isPaused = false;

      _rawStreamSubscription = stream.listen(
        _processIncomingPcmChunk,
        onError: (err) {
          debugPrint('AudioCaptureService: Stream error: $err');
          stopCapture();
        },
        onDone: () {
          debugPrint('AudioCaptureService: Stream closed.');
          stopCapture();
        },
        cancelOnError: false,
      );

      return true;
    } on MissingPluginException catch (e) {
      debugPrint('AudioCaptureService: Native plugin not available (test mode): $e');
      _slidingBuffer.clear();
      _isCapturing = true;
      _isPaused = false;
      return true;
    } catch (e) {
      debugPrint('AudioCaptureService: startCapture exception: $e');
      _isCapturing = false;
      return false;
    }
  }

  /// Internal handler for real-time PCM audio chunks
  void _processIncomingPcmChunk(Uint8List chunk) {
    if (!_isCapturing || _isPaused || chunk.isEmpty) return;

    // Emit raw bytes
    if (!_pcmStreamController.isClosed) {
      _pcmStreamController.add(chunk);
    }

    // Convert 16-bit PCM bytes to normalized [-1.0, 1.0] float samples
    final floatSamples = _preprocessing.pcm16ToFloat32(chunk);
    if (floatSamples.isEmpty) return;

    // Compute RMS amplitude for silence gating and audio metering
    _lastRms = _preprocessing.computeRms(floatSamples);
    if (!_rmsStreamController.isClosed) {
      _rmsStreamController.add(_lastRms);
    }

    // Buffer samples into sliding window
    _slidingBuffer.appendFloat32(floatSamples);

    // Emit all ready windows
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
    } catch (e) {
      debugPrint('AudioCaptureService: pauseCapture exception: $e');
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
    } catch (e) {
      debugPrint('AudioCaptureService: resumeCapture exception: $e');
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
      debugPrint('AudioCaptureService: stopCapture exception: $e');
    } finally {
      _isCapturing = false;
      _isPaused = false;
      _lastRms = 0.0;
      _slidingBuffer.clear();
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

    final recorder = _recorder;
    if (recorder != null) {
      try {
        await recorder.dispose();
      } catch (_) {}
      _recorder = null;
    }
  }
}
