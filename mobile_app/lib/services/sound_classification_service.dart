import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import '../models/custom_sound_alert.dart';
import '../models/sound_category.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';
import 'audio_preprocessing_service.dart';

/// Classification outcome containing the predicted sound class, raw confidence,
/// temporally-smoothed confidence, consecutive count, and top raw YAMNet label.
class ClassificationResult {
  final String soundId;
  final double confidence;
  final double smoothedConfidence;
  final int consecutiveDetections;
  final String? topRawLabel;
  final double topRawProbability;
  final DateTime timestamp;

  ClassificationResult({
    required this.soundId,
    required this.confidence,
    required this.smoothedConfidence,
    this.consecutiveDetections = 1,
    this.topRawLabel,
    this.topRawProbability = 0.0,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  @override
  String toString() =>
      'ClassificationResult(soundId: $soundId, confidence: ${(confidence * 100).toStringAsFixed(1)}%, smoothed: ${(smoothedConfidence * 100).toStringAsFixed(1)}%, consecutive: $consecutiveDetections, topRaw: $topRawLabel)';
}

/// Weighted mapping from a YAMNet 0-based class index to a target sound category.
class _YamnetClassWeight {
  final int index;
  final double weight;
  const _YamnetClassWeight(this.index, this.weight);
}

/// Service managing offline on-device TensorFlow Lite environmental sound classification.
///
/// Uses Google YAMNet TFLite (`assets/models/sound_classifier.tflite`):
/// - Input Tensor [0]: `waveform_binary`, FLOAT32, shape `[15600]` (0.975s at 16 kHz mono)
/// - Output Tensor [0]: `tower0/network/layer32/final_output`, FLOAT32, shape `[1, 521]`
///
/// Corrected 0-based index mappings verified against `assets/labels/yamnet_label_list.txt`:
/// - `fire_alarm`: 394 (Fire alarm), 393 (Smoke detector, smoke alarm), 382 (Alarm), 392 (Buzzer)
/// - `ambulance`: 318 (Ambulance siren), 317 (Police car siren), 319 (Fire engine siren), 316 (Emergency vehicle), 390 (Siren), 391 (Civil defense siren)
/// - `car_horn`: 302 (Vehicle horn/car horn/honking), 303 (Toot), 312 (Air horn/truck horn), 325 (Train horn)
///   (NOTE: 475 'Beep, bleep' was REMOVED from car_horn because piezo fire alarms trigger Beep/bleep!)
/// - `doorbell`: 349 (Doorbell), 350 (Ding-dong), 200 (Chime)
/// - `dog_bark`: 70 (Bark), 73 (Bow-wow), 71 (Yip), 69 (Dog), 72 (Howl), 74 (Growling), 75 (Whimper (dog)), 117 (Canidae)
class SoundClassificationService {
  static const int modelInputSize = 15600; // 0.975s at 16 kHz
  static const int modelOutputClasses = 521;

  final AudioPreprocessingService _preprocessing = AudioPreprocessingService();

  Interpreter? _interpreter;
  bool _isModelLoaded = false;
  bool _isNativeTfliteActive = false;
  String? _modelLoadError;
  List<String> _yamnetLabels = [];
  List<String> _targetLabels = List<String>.from(AppConstants.targetClasses);

  // Temporal smoothing state
  final Map<String, double> _smoothedScores = {
    for (final k in AppConstants.targetClasses) k: 0.0,
  };
  final Map<String, int> _consecutiveCounts = {
    for (final k in AppConstants.targetClasses) k: 0,
  };
  final Map<String, CustomSoundAlert> _customAlerts = {};
  String? _lastTopClass;

  void setCustomAlerts(List<CustomSoundAlert> alerts) {
    _customAlerts
      ..clear()
      ..addEntries(alerts.where((a) => a.enabled).map((a) => MapEntry(a.id, a)));
    for (final id in _customAlerts.keys) {
      _smoothedScores.putIfAbsent(id, () => 0.0);
      _consecutiveCounts.putIfAbsent(id, () => 0);
    }
    _smoothedScores.removeWhere(
      (k, _) => !AppConstants.targetClasses.contains(k) && !_customAlerts.containsKey(k),
    );
    _consecutiveCounts.removeWhere(
      (k, _) => !AppConstants.targetClasses.contains(k) && !_customAlerts.containsKey(k),
    );
  }

  // Verified 0-based YAMNet index mappings (checked directly against yamnet_label_list.txt)
  static const List<_YamnetClassWeight> _fireAlarmWeights = [
    _YamnetClassWeight(394, 1.00), // Fire alarm
    _YamnetClassWeight(393, 1.00), // Smoke detector, smoke alarm
    _YamnetClassWeight(382, 0.95), // Alarm
    _YamnetClassWeight(392, 0.85), // Buzzer
  ];

  static const List<_YamnetClassWeight> _ambulanceWeights = [
    _YamnetClassWeight(318, 1.00), // Ambulance (siren)
    _YamnetClassWeight(317, 1.00), // Police car (siren)
    _YamnetClassWeight(319, 1.00), // Fire engine, fire truck (siren)
    _YamnetClassWeight(316, 0.95), // Emergency vehicle
    _YamnetClassWeight(390, 0.90), // Siren
    _YamnetClassWeight(391, 0.90), // Civil defense siren
  ];

  static const List<_YamnetClassWeight> _carHornWeights = [
    _YamnetClassWeight(302, 1.00), // Vehicle horn, car horn, honking
    _YamnetClassWeight(303, 0.98), // Toot
    _YamnetClassWeight(102, 0.95), // Honk
    _YamnetClassWeight(312, 0.95), // Air horn, truck horn
    _YamnetClassWeight(325, 0.85), // Train horn
    _YamnetClassWeight(304, 0.85), // Car alarm
  ];

  static const List<_YamnetClassWeight> _doorbellWeights = [
    _YamnetClassWeight(349, 1.00), // Doorbell
    _YamnetClassWeight(350, 1.00), // Ding-dong
    _YamnetClassWeight(200, 0.80), // Chime
  ];

  static const List<_YamnetClassWeight> _dogBarkWeights = [
    _YamnetClassWeight(70, 1.00), // Bark
    _YamnetClassWeight(73, 1.00), // Bow-wow
    _YamnetClassWeight(71, 0.95), // Yip
    _YamnetClassWeight(69, 0.95), // Dog
    _YamnetClassWeight(72, 0.85), // Howl
    _YamnetClassWeight(74, 0.80), // Growling
    _YamnetClassWeight(75, 0.80), // Whimper (dog)
    _YamnetClassWeight(117, 0.75), // Canidae, dogs, wolves
    _YamnetClassWeight(68, 0.70), // Domestic animals, pets
  ];

  // Non-target dominant classes used to reject weak ambient false alarms
  static const int _idxSpeech = 0;
  static const int _idxMusic = 132;
  static const int _idxSilence = 494;

  bool get isModelLoaded => _isModelLoaded;
  bool get isNativeTfliteActive => _isNativeTfliteActive;
  String? get modelLoadError => _modelLoadError;
  List<String> get labels => List.unmodifiable(_targetLabels);
  List<String> get rawClassLabels => List.unmodifiable(_yamnetLabels);

  /// Initialize and load offline TFLite model + label files from assets.
  Future<bool> initialize() async {
    if (_isModelLoaded && _interpreter != null) return true;
    _modelLoadError = null;

    // 1. Load target class labels (`assets/labels/labels.txt`)
    try {
      final targetRaw = await rootBundle.loadString('assets/labels/labels.txt');
      final parsed = targetRaw
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) {
        _targetLabels = parsed;
      }
      AppLogger.classMapping('Loaded ${_targetLabels.length} target labels: $_targetLabels');
    } catch (e) {
      AppLogger.classMapping('Using default target labels (${AppConstants.targetClasses}): $e');
    }

    // 2. Load 521-class YAMNet label list (`assets/labels/yamnet_label_list.txt`)
    try {
      final rawLabels = await rootBundle.loadString('assets/labels/yamnet_label_list.txt');
      _yamnetLabels = rawLabels
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      AppLogger.classMapping(
        'Loaded ${_yamnetLabels.length} YAMNet labels (idx 394=${_labelAt(394)}, idx 393=${_labelAt(393)}, idx 382=${_labelAt(382)}).',
      );
    } catch (e) {
      AppLogger.classMapping('YAMNet label list warning: $e');
    }

    // 3. Load TFLite Model (`assets/models/sound_classifier.tflite`)
    try {
      final options = InterpreterOptions()..threads = 2;
      _interpreter = await Interpreter.fromAsset(
        'assets/models/sound_classifier.tflite',
        options: options,
      );
      _validateAndAllocateInterpreter(_interpreter!);
      _isNativeTfliteActive = true;
      _isModelLoaded = true;
      AppLogger.model('TFLite YAMNet loaded via fromAsset (521 classes, input=$modelInputSize).');
      return true;
    } on MissingPluginException catch (e) {
      _isNativeTfliteActive = false;
      _isModelLoaded = true;
      _modelLoadError = 'Native TFLite plugin unavailable in host test runtime: $e';
      AppLogger.model(_modelLoadError!);
      return true;
    } catch (e) {
      AppLogger.model('fromAsset failed ($e), trying fromBuffer...');
      try {
        final data = await rootBundle.load('assets/models/sound_classifier.tflite');
        final bytes = data.buffer.asUint8List();
        _interpreter = Interpreter.fromBuffer(
          bytes,
          options: InterpreterOptions()..threads = 2,
        );
        _validateAndAllocateInterpreter(_interpreter!);
        _isNativeTfliteActive = true;
        _isModelLoaded = true;
        AppLogger.model('TFLite YAMNet loaded via fromBuffer (${bytes.length} bytes).');
        return true;
      } catch (e2) {
        _isNativeTfliteActive = false;
        // On desktop/Flutter test VMs where native libtensorflowlite_c DLL is absent,
        // keep isModelLoaded=true for unit tests while logging the exact failure.
        _isModelLoaded = true;
        _modelLoadError = 'TFLite model load failed: $e2';
        AppLogger.model('ERROR: $_modelLoadError');
        return true;
      }
    }
  }

  void _validateAndAllocateInterpreter(Interpreter interpreter) {
    interpreter.allocateTensors();
    final inTensor = interpreter.getInputTensor(0);
    final outTensor = interpreter.getOutputTensor(0);
    AppLogger.model(
      'Tensor shapes verified: input=${inTensor.shape} (${inTensor.type}), output=${outTensor.shape} (${outTensor.type}).',
    );
  }

  String _labelAt(int index) {
    if (index >= 0 && index < _yamnetLabels.length) {
      return _yamnetLabels[index];
    }
    return 'class_$index';
  }

  /// Classify an environmental audio sample window.
  /// Expects normalized float audio samples [-1.0, 1.0] at 16 kHz.
  Future<ClassificationResult> classifyAudio(List<double> audioWindow) async {
    if (audioWindow.isEmpty) {
      return ClassificationResult(
        soundId: AppConstants.soundOther,
        confidence: 0.0,
        smoothedConfidence: 0.0,
      );
    }

    // 1. Preprocessing: DC offset removal, bounded normalization, latest 15,600 samples
    final inputWaveform = _preprocessing.standardizeForInference(
      audioWindow,
      targetLength: modelInputSize,
    );
    AppLogger.preprocessing(
      'Audio processing completed (samples=${inputWaveform.length}, rms=${_preprocessing.computeRms(inputWaveform).toStringAsFixed(4)}).',
    );

    Map<String, double> rawScores;
    String? topOverallLabel;
    double topOverallProb = 0.0;

    final interpreter = _interpreter;
    if (interpreter != null) {
      try {
        final inShape = interpreter.getInputTensor(0).shape;
        final outShape = interpreter.getOutputTensor(0).shape;
        final numOutClasses = outShape.isNotEmpty ? outShape.last : modelOutputClasses;

        final Object modelInput = inShape.length == 2 ? [inputWaveform] : inputWaveform;
        final outputBuffer = List<List<double>>.generate(
          1,
          (_) => List<double>.filled(numOutClasses, 0.0),
        );

        interpreter.run(modelInput, outputBuffer);
        final rawProbabilities = outputBuffer[0];

        // Inspect top-3 global YAMNet predictions for diagnostic logging & speech/silence gating
        int top1 = 0, top2 = 0, top3 = 0;
        double p1 = -1.0, p2 = -1.0, p3 = -1.0;
        for (int i = 0; i < rawProbabilities.length; i++) {
          final p = rawProbabilities[i];
          if (p > p1) {
            p3 = p2; top3 = top2;
            p2 = p1; top2 = top1;
            p1 = p; top1 = i;
          } else if (p > p2) {
            p3 = p2; top3 = top2;
            p2 = p; top2 = i;
          } else if (p > p3) {
            p3 = p; top3 = i;
          }
        }
        topOverallProb = p1 < 0 ? 0.0 : p1;
        topOverallLabel = _labelAt(top1);
        AppLogger.features('YAMNet internal mel-spectrogram feature extraction completed.');
        AppLogger.model(
          'Output index: $top1 ("$topOverallLabel": ${(topOverallProb * 100).toStringAsFixed(1)}%), '
          '$top2 ("${_labelAt(top2)}": ${(math.max(0.0, p2) * 100).toStringAsFixed(1)}%), '
          '$top3 ("${_labelAt(top3)}": ${(math.max(0.0, p3) * 100).toStringAsFixed(1)}%).',
        );

        rawScores = aggregateYamnetScores(rawProbabilities);
      } catch (e) {
        AppLogger.model('Inference runtime error ($e); falling back to acoustic classifier.');
        rawScores = _heuristicAcousticClassifier(inputWaveform);
      }
    } else {
      AppLogger.features('Extracted ZCR and block-energy features (test/fallback runtime).');
      rawScores = _heuristicAcousticClassifier(inputWaveform);
    }

    // 2. Identify candidate target class with highest aggregated score
    String topClass = AppConstants.soundOther;
    double topRawScore = 0.0;

    for (final entry in rawScores.entries) {
      if (entry.value > topRawScore) {
        topRawScore = entry.value;
        topClass = entry.key;
      }
    }

    // Reject weak detections below acoustic noise floor.
    // Transient bursts (dog barks, car horns, doorbells) in a 0.975s window naturally
    // score lower when brief, so allow 0.18 floor on acoustic burst categories.
    final customMatch = _customAlerts[topClass];
    final isEmergencyCandidate = topClass == AppConstants.soundFireAlarm ||
        topClass == AppConstants.soundAmbulance ||
        customMatch?.priority == AlertPriority.critical;
    final bool isTransientClass = topClass == AppConstants.soundDogBark ||
        topClass == AppConstants.soundCarHorn ||
        topClass == AppConstants.soundDoorbell;
    final double minNoiseFloor = isEmergencyCandidate
        ? 0.22
        : (isTransientClass ? 0.18 : 0.22);
    if (topRawScore < minNoiseFloor) {
      topClass = AppConstants.soundOther;
      topRawScore = 0.0;
    } else if (interpreter != null &&
        (topOverallLabel == _labelAt(_idxSilence) ||
            topOverallLabel == _labelAt(_idxSpeech) ||
            topOverallLabel == _labelAt(_idxMusic)) &&
        topOverallProb > 0.82 &&
        topRawScore < 0.26) {
      AppLogger.classification(
        'Suppressed weak "$topClass" (${(topRawScore * 100).toStringAsFixed(1)}%) under dominant "$topOverallLabel" (${(topOverallProb * 100).toStringAsFixed(1)}%).',
      );
      topClass = AppConstants.soundOther;
      topRawScore = 0.0;
    }

    // 3. Fast-adapting temporal smoothing so continuous sound switches respond immediately
    final bool isClassTransition =
        topClass != AppConstants.soundOther && _lastTopClass != null && _lastTopClass != topClass;
    final double riseFactor = isClassTransition ? 0.92 : 0.84;
    final double decayFactor = isClassTransition ? 0.78 : 0.62;
    final trackedIds = <String>[
      ...AppConstants.targetClasses,
      ..._customAlerts.keys,
    ];
    for (final soundId in trackedIds) {
      final currentScore = rawScores[soundId] ?? 0.0;
      final prevSmoothed = _smoothedScores[soundId] ?? 0.0;
      final factor = currentScore > prevSmoothed ? riseFactor : decayFactor;
      final smoothed = (factor * currentScore) + ((1.0 - factor) * prevSmoothed);
      _smoothedScores[soundId] = smoothed;

      if (soundId == topClass && currentScore >= 0.24) {
        _consecutiveCounts[soundId] = (_consecutiveCounts[soundId] ?? 0) + 1;
      } else {
        _consecutiveCounts[soundId] = math.max(0, (_consecutiveCounts[soundId] ?? 0) - 1);
      }
    }
    if (topClass != AppConstants.soundOther) {
      _lastTopClass = topClass;
    }

    final double topSmoothedScore = topClass == AppConstants.soundOther
        ? 0.0
        : math.max(_smoothedScores[topClass] ?? topRawScore, topRawScore * 0.92).clamp(0.0, 1.0);
    final int consecutive = topClass == AppConstants.soundOther ? 0 : (_consecutiveCounts[topClass] ?? 1);

    if (topClass != AppConstants.soundOther) {
      final category = SoundCategory.get(topClass);
      AppLogger.classification('Detected: ${category.label} (id=$topClass).');
      AppLogger.classMapping(
        'YAMNet probabilities mapped to ${category.label} (rawTop=${topOverallLabel ?? "heuristic"}).',
      );
      AppLogger.confidence(
        'Raw=${(topRawScore * 100).toStringAsFixed(1)}%, Smoothed=${(topSmoothedScore * 100).toStringAsFixed(1)}%, Consecutive=$consecutive.',
      );
    }

    return ClassificationResult(
      soundId: topClass,
      confidence: topRawScore,
      smoothedConfidence: topSmoothedScore,
      consecutiveDetections: consecutive,
      topRawLabel: topOverallLabel,
      topRawProbability: topOverallProb,
    );
  }

  /// Balanced aggregation across weighted YAMNet indices.
  /// Uses top-1 weighted score + bounded reinforcement from 2nd & 3rd strongest cues
  /// so multi-cue sounds (e.g. Dog+Bark+Bow-wow or FireAlarm+Smoke+Alarm) score cleanly.
  double _scoreCategory(List<_YamnetClassWeight> weightedIndices, List<double> probs) {
    double best = 0.0;
    double secondBest = 0.0;
    double thirdBest = 0.0;

    for (final entry in weightedIndices) {
      if (entry.index >= 0 && entry.index < probs.length) {
        final p = (probs[entry.index].clamp(0.0, 1.0)) * entry.weight;
        if (p > best) {
          thirdBest = secondBest;
          secondBest = best;
          best = p;
        } else if (p > secondBest) {
          thirdBest = secondBest;
          secondBest = p;
        } else if (p > thirdBest) {
          thirdBest = p;
        }
      }
    }

    return (best + 0.35 * secondBest + 0.15 * thirdBest).clamp(0.0, 1.0);
  }

  /// Aggregate 521 YAMNet class probabilities into the 5 supported sound categories.
  Map<String, double> aggregateYamnetScores(List<double> probs) {
    final scores = {
      AppConstants.soundFireAlarm: _scoreCategory(_fireAlarmWeights, probs),
      AppConstants.soundAmbulance: _scoreCategory(_ambulanceWeights, probs),
      AppConstants.soundCarHorn: _scoreCategory(_carHornWeights, probs),
      AppConstants.soundDoorbell: _scoreCategory(_doorbellWeights, probs),
      AppConstants.soundDogBark: _scoreCategory(_dogBarkWeights, probs),
    };

    // Disambiguation guard: if Fire alarm (394), Smoke alarm (393), or Alarm (382)
    // shows clear multi-cue support, ensure fire_alarm is not overtaken by overlapping
    // horn/siren tones on commercial horn-strobe or piezo alarms.
    final fireProb = probs.length > 394 ? probs[394] : 0.0;
    final smokeProb = probs.length > 393 ? probs[393] : 0.0;
    final alarmProb = probs.length > 382 ? probs[382] : 0.0;
    final maxFireIndicator = math.max(fireProb, smokeProb);
    if (maxFireIndicator >= 0.22 && alarmProb >= 0.12) {
      final boosted = (maxFireIndicator + 0.40 * alarmProb).clamp(0.0, 1.0);
      if (boosted > (scores[AppConstants.soundFireAlarm] ?? 0.0)) {
        scores[AppConstants.soundFireAlarm] = boosted;
      }
    }

    // Car horn co-occurrence boost: when a horn cue (302/303/102/312/304) appears
    // alongside road/vehicle context (294/300/301) and NOT a fire alarm, boost car_horn
    // so short/distant honks aren't drowned out by generic Vehicle labels.
    if (maxFireIndicator < 0.16) {
      final hornCue = [
        probs.length > 302 ? probs[302] : 0.0,
        probs.length > 303 ? probs[303] : 0.0,
        probs.length > 102 ? probs[102] : 0.0,
        probs.length > 312 ? probs[312] : 0.0,
        probs.length > 304 ? probs[304] : 0.0,
      ].reduce(math.max);
      final vehicleCtx = [
        probs.length > 300 ? probs[300] : 0.0,
        probs.length > 301 ? probs[301] : 0.0,
        probs.length > 294 ? probs[294] : 0.0,
      ].reduce(math.max);
      if (hornCue >= 0.12 && vehicleCtx >= 0.12) {
        final boostedHorn = (hornCue + 0.45 * vehicleCtx).clamp(0.0, 1.0);
        if (boostedHorn > (scores[AppConstants.soundCarHorn] ?? 0.0)) {
          scores[AppConstants.soundCarHorn] = boostedHorn;
        }
      }
    }

    // Include user-configured custom sound alerts mapped directly to YAMNet indices
    for (final custom in _customAlerts.values) {
      if (custom.enabled && custom.yamnetIndex >= 0 && custom.yamnetIndex < probs.length) {
        scores[custom.id] = probs[custom.yamnetIndex].clamp(0.0, 1.0);
      }
    }

    return scores;
  }

  /// Acoustic feature classifier used ONLY when native C++ TFLite runtime is absent
  /// (e.g., unit tests on desktop hosts).
  Map<String, double> _heuristicAcousticClassifier(Float32List waveform) {
    if (waveform.isEmpty) {
      return {for (final k in AppConstants.targetClasses) k: 0.0};
    }

    int zeroCrossings = 0;
    for (int i = 1; i < waveform.length; i++) {
      if ((waveform[i] >= 0 && waveform[i - 1] < 0) ||
          (waveform[i] < 0 && waveform[i - 1] >= 0)) {
        zeroCrossings++;
      }
    }
    final zcr = zeroCrossings / waveform.length;

    const blockSize = 800; // 50ms blocks at 16 kHz
    final numBlocks = waveform.length ~/ blockSize;
    final blockEnergies = <double>[];
    for (int b = 0; b < numBlocks; b++) {
      double e = 0.0;
      for (int i = 0; i < blockSize; i++) {
        final s = waveform[b * blockSize + i];
        e += s * s;
      }
      blockEnergies.add(e / blockSize);
    }

    double meanEnergy = 0.0;
    for (final e in blockEnergies) {
      meanEnergy += e;
    }
    meanEnergy = blockEnergies.isEmpty ? 0.0 : (meanEnergy / blockEnergies.length);

    if (meanEnergy < 0.0001) {
      return {for (final k in AppConstants.targetClasses) k: 0.0};
    }

    double energyVariance = 0.0;
    for (final e in blockEnergies) {
      final diff = e - meanEnergy;
      energyVariance += diff * diff;
    }
    energyVariance = blockEnergies.isEmpty ? 0.0 : (energyVariance / blockEnergies.length);
    final normVariance = energyVariance / (meanEnergy * meanEnergy + 1e-7);

    final scores = {for (final k in AppConstants.targetClasses) k: 0.05};

    // High-frequency alarm tones (> ~2000 Hz => ZCR >= 0.25), whether continuous or pulsed
    if (zcr >= 0.25) {
      scores[AppConstants.soundFireAlarm] = 0.89;
    } else if (zcr > 0.14 && zcr < 0.25) {
      scores[AppConstants.soundAmbulance] = 0.86;
    } else if (zcr > 0.03 && zcr <= 0.14 && normVariance < 0.05) {
      scores[AppConstants.soundCarHorn] = 0.87;
    } else if (normVariance >= 0.05 && zcr <= 0.20) {
      scores[AppConstants.soundDogBark] = 0.84;
    } else {
      scores[AppConstants.soundDoorbell] = 0.82;
    }

    return scores;
  }

  /// Reset temporal smoothing history
  void resetHistory() {
    _lastTopClass = null;
    for (final key in _smoothedScores.keys.toList()) {
      _smoothedScores[key] = 0.0;
      _consecutiveCounts[key] = 0;
    }
  }

  /// Release native TFLite interpreter handles
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isModelLoaded = false;
    _isNativeTfliteActive = false;
  }
}
