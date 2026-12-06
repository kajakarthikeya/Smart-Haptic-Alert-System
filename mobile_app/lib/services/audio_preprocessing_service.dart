import 'dart:math' as math;
import 'dart:typed_data';

/// Manages a sliding window ring buffer over streaming audio samples.
/// As incoming audio chunks arrive, they are buffered until [windowSize]
/// samples are collected. Each extraction advances the buffer by [hopSize],
/// enabling seamless overlapping or non-overlapping temporal analysis
/// without memory reallocation or disk I/O.
class SlidingAudioBuffer {
  final int windowSize;
  final int hopSize;
  final List<double> _buffer = [];

  SlidingAudioBuffer({
    this.windowSize = 16000, // 1.0 second at 16 kHz
    this.hopSize = 8000,    // 50% overlap (0.5 second step)
  }) : assert(windowSize > 0, 'windowSize must be positive'),
       assert(hopSize > 0 && hopSize <= windowSize, 'hopSize must be in 1..windowSize');

  /// Current number of buffered audio samples
  int get length => _buffer.length;

  /// Whether enough samples are accumulated to form at least one full window
  bool get hasWindow => _buffer.length >= windowSize;

  /// Append new normalized audio samples to the buffer
  void append(List<double> samples) {
    _buffer.addAll(samples);
  }

  /// Append samples from Float32List
  void appendFloat32(Float32List samples) {
    _buffer.addAll(samples);
  }

  /// Retrieve the next window of [windowSize] samples and advance buffer by [hopSize].
  /// Returns null if not enough samples are buffered.
  Float32List? getNextWindow() {
    if (!hasWindow) return null;

    final window = Float32List(windowSize);
    for (int i = 0; i < windowSize; i++) {
      window[i] = _buffer[i];
    }

    // Advance buffer by hopSize (discarding the oldest hopSize samples)
    _buffer.removeRange(0, hopSize);
    return window;
  }

  /// Discard all buffered samples and reset state
  void clear() {
    _buffer.clear();
  }
}

/// Audio preprocessing service handling raw PCM standardization,
/// normalization, windowing, and feature extraction preparation.
///
/// Designed for low CPU and battery footprint on mobile devices:
/// - In-place or single-pass conversions.
/// - RMS energy gating to avoid running AI inference on silence.
/// - Zero disk writes for sound privacy and speed.
class AudioPreprocessingService {
  final int targetSampleRate;

  AudioPreprocessingService({this.targetSampleRate = 16000});

  /// Convert 16-bit linear PCM byte buffer into normalized float array [-1.0, 1.0].
  /// Assumes signed 16-bit little-endian samples.
  Float32List pcm16ToFloat32(Uint8List pcmBytes) {
    final count = pcmBytes.length ~/ 2;
    if (count == 0) return Float32List(0);

    final byteData = ByteData.sublistView(pcmBytes);
    final floatList = Float32List(count);

    for (int i = 0; i < count; i++) {
      final sample = byteData.getInt16(i * 2, Endian.little);
      floatList[i] = sample / 32768.0;
    }

    return floatList;
  }

  /// Compute Root Mean Square (RMS) energy to detect audible environmental signals
  /// versus ambient silence.
  double computeRms(List<double> samples) {
    if (samples.isEmpty) return 0.0;
    double sum = 0.0;
    for (int i = 0; i < samples.length; i++) {
      sum += samples[i] * samples[i];
    }
    return math.sqrt(sum / samples.length);
  }

  /// Backward-compatible alias for RMS computation
  double computeRmsEnergy(Float32List samples) => computeRms(samples);

  /// Convert linear RMS amplitude to decibels full scale (dBFS).
  /// Returns values ranging from -100.0 dBFS (silence) to 0.0 dBFS (peak).
  double rmsToDecibels(double rms) {
    if (rms <= 1e-5) return -100.0;
    final db = 20.0 * (math.log(rms) / math.ln10);
    return db.clamp(-100.0, 0.0);
  }

  /// Detect whether the given audio segment is quiet ambient silence.
  /// Used for silence gating to bypass expensive TFLite feature extraction
  /// and inference when no audible sound is present, saving smartphone battery.
  bool isSilent(List<double> samples, {double threshold = 0.008}) {
    return computeRms(samples) < threshold;
  }

  /// Apply high-frequency pre-emphasis filter: y[n] = x[n] - alpha * x[n-1].
  /// Standard acoustic preprocessing that boosts higher frequencies
  /// commonly present in sirens, alarms, and horns.
  Float32List applyPreEmphasis(Float32List samples, {double alpha = 0.97}) {
    if (samples.isEmpty) return Float32List(0);
    final output = Float32List(samples.length);
    output[0] = samples[0];
    for (int i = 1; i < samples.length; i++) {
      output[i] = samples[i] - alpha * samples[i - 1];
    }
    return output;
  }

  /// Apply generalized Hamming window to reduce spectral leakage across boundaries
  Float32List applyHammingWindow(Float32List samples) {
    final n = samples.length;
    if (n == 0) return Float32List(0);
    final output = Float32List(n);
    final factor = 2.0 * math.pi / (n - 1);
    for (int i = 0; i < n; i++) {
      final w = 0.54 - 0.46 * math.cos(i * factor);
      output[i] = (samples[i] * w).toDouble();
    }
    return output;
  }
}
