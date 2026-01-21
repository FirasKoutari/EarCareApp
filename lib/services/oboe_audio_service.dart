import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service that interfaces with the native C++ Oboe audio engine.
/// Provides low-latency audio I/O with sub-20ms round-trip latency.
/// Features:
/// - Google's Oboe library for native audio I/O
/// - Dynamic Range Compression (DRC) for safe amplification
/// - Acoustic Feedback Cancellation via frequency shifting
class OboeAudioService {
  static OboeAudioService? _instance;
  static OboeAudioService get instance => _instance ??= OboeAudioService._();

  OboeAudioService._();

  // Platform channel to native code
  static const MethodChannel _channel = MethodChannel(
    'com.example.ear_app/oboe_audio',
  );

  // State
  bool _isInitialized = false;
  bool _isRunning = false;
  double _gain = 1.5;
  bool _drcEnabled = true;
  double _drcThreshold = 0.3;
  double _drcRatio = 4.0;

  // Metrics streams
  final _audioLevelController = StreamController<double>.broadcast();
  final _latencyController = StreamController<double>.broadcast();
  final _processingTimeController = StreamController<double>.broadcast();
  final _underrunController = StreamController<int>.broadcast();

  Timer? _metricsTimer;

  /// Stream of audio level (0.0 - 1.0) for visualization
  Stream<double> get audioLevelStream => _audioLevelController.stream;

  /// Stream of round-trip latency in milliseconds
  Stream<double> get latencyStream => _latencyController.stream;

  /// Stream of per-callback processing time in milliseconds
  Stream<double> get processingTimeStream => _processingTimeController.stream;

  /// Stream of input underrun count (monotonic)
  Stream<int> get underrunCountStream => _underrunController.stream;

  /// Current gain value
  double get gain => _gain;

  /// Whether audio is currently running
  bool get isRunning => _isRunning;

  /// Whether DRC is enabled
  bool get isDRCEnabled => _drcEnabled;

  /// Current DRC threshold
  double get drcThreshold => _drcThreshold;

  /// Current DRC ratio
  double get drcRatio => _drcRatio;

  /// Initialize the Oboe audio engine
  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      debugPrint('📱 Attempting Oboe initialization...');
      final result = await _channel.invokeMethod<bool>('initialize');
      _isInitialized = result ?? false;

      if (_isInitialized) {
        debugPrint('✅ Oboe audio engine initialized');
        _startMetricsCollection();
      } else {
        debugPrint('❌ Oboe returned false during initialization');
      }

      return _isInitialized;
    } on PlatformException catch (e) {
      debugPrint(
        '❌ Oboe initialization PlatformException: ${e.code} - ${e.message}',
      );
      debugPrint('❌ Details: ${e.details}');
      return false;
    } catch (e) {
      debugPrint('❌ Oboe initialization error: $e');
      return false;
    }
  }

  /// Start audio I/O
  Future<bool> start() async {
    if (!_isInitialized) {
      debugPrint('❌ Oboe engine not initialized');
      final initOk = await initialize();
      if (!initOk) return false;
    }

    if (_isRunning) return true;

    try {
      final result = await _channel.invokeMethod<bool>('start');
      _isRunning = result ?? false;

      if (_isRunning) {
        debugPrint('✅ Oboe audio engine started');
      } else {
        // Retry once by re-initializing native side (engine may have been torn down)
        debugPrint('⚠️ Start returned false, retrying after re-init...');
        _isInitialized = false;
        final reinitOk = await initialize();
        if (reinitOk) {
          final retry = await _channel.invokeMethod<bool>('start');
          _isRunning = retry ?? false;
          if (_isRunning) {
            debugPrint('✅ Oboe audio engine started (after retry)');
          }
        }
      }

      return _isRunning;
    } on PlatformException catch (e) {
      debugPrint('❌ Oboe start error: ${e.message}');
      return false;
    }
  }

  /// Stop audio I/O
  Future<void> stop() async {
    if (!_isRunning) return;

    try {
      await _channel.invokeMethod<void>('stop');
      _isRunning = false;
      _stopMetricsCollection();
      debugPrint('✅ Oboe audio engine stopped');
    } on PlatformException catch (e) {
      debugPrint('❌ Oboe stop error: ${e.message}');
    }
  }

  /// Set overall amplification gain
  /// @param gain Linear gain (1.0 = no change, 2.0 = 2x louder, max 10.0)
  Future<void> setGain(double gain) async {
    gain = gain.clamp(0.0, 10.0);
    _gain = gain;

    try {
      await _channel.invokeMethod<void>('setGain', {'gain': gain});
    } on PlatformException catch (e) {
      debugPrint('❌ setGain error: ${e.message}');
    }
  }

  /// Enable/disable Dynamic Range Compression
  Future<void> setDRCEnabled(bool enabled) async {
    _drcEnabled = enabled;

    try {
      await _channel.invokeMethod<void>('setDRCEnabled', {'enabled': enabled});
    } on PlatformException catch (e) {
      debugPrint('❌ setDRCEnabled error: ${e.message}');
    }
  }

  /// Set DRC compression threshold
  /// @param threshold Range 0.0 - 1.0 (typically 0.2 - 0.5)
  Future<void> setDRCThreshold(double threshold) async {
    threshold = threshold.clamp(0.0, 1.0);
    _drcThreshold = threshold;

    try {
      await _channel.invokeMethod<void>('setDRCThreshold', {
        'threshold': threshold,
      });
    } on PlatformException catch (e) {
      debugPrint('❌ setDRCThreshold error: ${e.message}');
    }
  }

  /// Set DRC compression ratio
  /// @param ratio 1.0 (no compression) to 16.0 (hard limiter)
  Future<void> setDRCRatio(double ratio) async {
    ratio = ratio.clamp(1.0, 16.0);
    _drcRatio = ratio;

    try {
      await _channel.invokeMethod<void>('setDRCRatio', {'ratio': ratio});
    } on PlatformException catch (e) {
      debugPrint('❌ setDRCRatio error: ${e.message}');
    }
  }

  /// Enable/disable acoustic feedback cancellation
  Future<void> setFeedbackCancellationEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setFeedbackCancellationEnabled', {
        'enabled': enabled,
      });
    } on PlatformException catch (e) {
      debugPrint('❌ setFeedbackCancellationEnabled error: ${e.message}');
    }
  }

  /// Enable/disable the native equalizer processing (bypass when false)
  Future<void> setEqualizerEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setEqualizerEnabled', {
        'enabled': enabled,
      });
      debugPrint('✅ Equalizer ${enabled ? "enabled" : "disabled"}');
    } on PlatformException catch (e) {
      debugPrint('❌ setEqualizerEnabled error: ${e.message}');
    }
  }

  /// Enable/disable noise gate for background noise suppression
  Future<void> setNoiseGateEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setNoiseGateEnabled', {
        'enabled': enabled,
      });
      debugPrint('✅ Noise gate ${enabled ? "enabled" : "disabled"}');
    } on PlatformException catch (e) {
      debugPrint('❌ setNoiseGateEnabled error: ${e.message}');
    }
  }

  /// Set noise gate threshold (0.0 - 0.1, default 0.01 = -40dB)
  /// Lower values = more aggressive noise suppression
  Future<void> setNoiseGateThreshold(double threshold) async {
    threshold = threshold.clamp(0.0, 0.1);

    try {
      await _channel.invokeMethod<void>('setNoiseGateThreshold', {
        'threshold': threshold,
      });
      debugPrint('✅ Noise gate threshold: $threshold');
    } on PlatformException catch (e) {
      debugPrint('❌ setNoiseGateThreshold error: ${e.message}');
    }
  }

  /// Toggle routing profile: true = VoiceCommunication (HEADSET speech path), false = Media
  Future<void> setUseVoiceCommunication(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setUseVoiceCommunication', {
        'enabled': enabled,
      });
      debugPrint(
        '🎛️ Routing profile: ${enabled ? 'VoiceCommunication' : 'Media'}',
      );
    } on PlatformException catch (e) {
      debugPrint('❌ setUseVoiceCommunication error: ${e.message}');
    }
  }

  /// Set equalizer gain for a specific band (0-4)
  /// Band 0: 60Hz (bass)
  /// Band 1: 250Hz (low-mid)
  /// Band 2: 1kHz (mid)
  /// Band 3: 4kHz (high-mid)
  /// Band 4: 8kHz (treble)
  Future<void> setEqualizerBandGain(int bandIndex, double gainDb) async {
    gainDb = gainDb.clamp(-12.0, 12.0);

    try {
      await _channel.invokeMethod<void>('setEqualizerBandGain', {
        'bandIndex': bandIndex,
        'gainDb': gainDb,
      });
    } on PlatformException catch (e) {
      debugPrint('❌ setEqualizerBandGain error: ${e.message}');
    }
  }

  /// Set independent left/right channel gains
  /// Useful for asymmetrical hearing loss (one ear worse than the other)
  Future<void> setStereoGain(double leftGain, double rightGain) async {
    leftGain = leftGain.clamp(0.0, 10.0);
    rightGain = rightGain.clamp(0.0, 10.0);

    try {
      await _channel.invokeMethod<void>('setStereoGain', {
        'leftGain': leftGain,
        'rightGain': rightGain,
      });
    } on PlatformException catch (e) {
      debugPrint('❌ setStereoGain error: ${e.message}');
    }
  }

  /// Get left channel gain
  Future<double> getLeftGain() async {
    try {
      final gain = await _channel.invokeMethod<double>('getLeftGain');
      return gain ?? 1.5;
    } on PlatformException catch (e) {
      debugPrint('❌ getLeftGain error: ${e.message}');
      return 1.5;
    }
  }

  /// Get right channel gain
  Future<double> getRightGain() async {
    try {
      final gain = await _channel.invokeMethod<double>('getRightGain');
      return gain ?? 1.5;
    } on PlatformException catch (e) {
      debugPrint('❌ getRightGain error: ${e.message}');
      return 1.5;
    }
  }

  /// Start collecting metrics (latency, audio level, processing time)
  void _startMetricsCollection() {
    _metricsTimer = Timer.periodic(const Duration(milliseconds: 100), (
      _,
    ) async {
      try {
        final audioLevel = await _channel.invokeMethod<double>('getAudioLevel');
        final latency = await _channel.invokeMethod<double>('getLatencyMs');
        final processingTime = await _channel.invokeMethod<double>(
          'getProcessingTimeMs',
        );
        final underruns = await _channel.invokeMethod<int>('getUnderrunCount');

        if (audioLevel != null) {
          _audioLevelController.add(audioLevel);
        }
        if (latency != null) {
          _latencyController.add(latency);
        }
        if (processingTime != null) {
          _processingTimeController.add(processingTime);
        }
        if (underruns != null) {
          _underrunController.add(underruns);
        }
      } on PlatformException catch (e) {
        debugPrint('❌ Error getting metrics: ${e.message}');
      }
    });
  }

  /// Stop collecting metrics
  void _stopMetricsCollection() {
    _metricsTimer?.cancel();
    _metricsTimer = null;
  }

  /// Clean up resources
  Future<void> dispose() async {
    _stopMetricsCollection();
    await stop();
    await _audioLevelController.close();
    await _latencyController.close();
    await _processingTimeController.close();
    await _underrunController.close();
  }
}
