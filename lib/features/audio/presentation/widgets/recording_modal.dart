import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../services/audio_storage_service.dart';
import '../../../../services/ad_service.dart';

class RecordingModal extends StatefulWidget {
  const RecordingModal({super.key});

  @override
  State<RecordingModal> createState() => _RecordingModalState();
}

class _RecordingModalState extends State<RecordingModal> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioStorageService _storage = AudioStorageService.instance;
  final SpeechToText _speechToText = SpeechToText();

  bool _isRecording = false;
  int _elapsedSeconds = 0;
  Timer? _ticker;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  List<double> _waveformData = List.filled(50, 0.1, growable: true);
  double _currentAmplitude = 0.0;
  bool _speechAvailable = false;
  bool _isListening = false;
  String _transcript = '';
  bool _isTranscribing = false;
  // Flag to disable speech recognition during recording due to Android microphone conflict
  final bool _enableSpeechDuringRecording = false;

  String get _transcriptionDisplay {
    if (_isTranscribing) {
      return 'Processing transcription... Please wait.';
    }
    if (_transcript.isNotEmpty) {
      return _transcript;
    }
    if (_isRecording && !_enableSpeechDuringRecording) {
      return 'Recording audio... (Transcription not available during recording due to microphone limitations)';
    }
    if (_isRecording && _speechAvailable && _isListening) {
      return 'Listening... say something to transcribe.';
    }
    if (_isRecording && _speechAvailable && !_isListening) {
      return 'Recording... (preparing transcription)';
    }
    if (_isRecording && !_speechAvailable) {
      return 'Recording audio. (Speech recognition not available on this device.)';
    }
    return 'Ready to record. Press the microphone button to start.';
  }

  Future<void> _initSpeech() async {
    if (_speechAvailable) {
      debugPrint('✅ Speech already initialized');
      return;
    }

    try {
      debugPrint('🔄 Initializing speech recognition...');
      final available = await _speechToText.initialize(
        onStatus: (status) {
          debugPrint('📢 Speech status: $status');
          if (!mounted) return;
          // When speech recognition finishes, restart if still recording
          if (status == 'done' && _isRecording && _speechAvailable) {
            debugPrint('Speech done, restarting listening...');
            Future.delayed(const Duration(milliseconds: 300), _startListening);
          }
        },
        onError: (error) {
          debugPrint('⚠️ Speech error: ${error.errorMsg}');
          if (!mounted) return;
          setState(() => _isListening = false);
        },
      );

      debugPrint('✅ Speech initialization result: $available');

      if (available) {
        // Get available locales for debugging
        try {
          final locales = await _speechToText.locales();
          debugPrint('📍 Available locales: ${locales.length} found');
          // Print first few locales
          for (var i = 0; i < (locales.length > 5 ? 5 : locales.length); i++) {
            debugPrint('   - ${locales[i]}');
          }
        } catch (e) {
          debugPrint('Error getting locales: $e');
        }
      }

      if (mounted) {
        setState(() => _speechAvailable = available);
      }
    } catch (e) {
      debugPrint('❌ Failed to initialize speech: $e');
      if (mounted) {
        setState(() => _speechAvailable = false);
      }
    }
  }

  Future<void> _startListening() async {
    await _initSpeech();
    if (!_speechAvailable) {
      debugPrint('❌ Speech not available');
      return;
    }

    try {
      debugPrint('🎤 Starting to listen...');
      await _speechToText.listen(
        onResult: _onSpeechResult,
        partialResults: true,
        pauseFor: const Duration(seconds: 5),
        listenFor: const Duration(seconds: 30),
        cancelOnError: false,
        localeId: 'en_US',
      );

      // Check if listening actually started
      final isListening = _speechToText.isListening;
      debugPrint('🎙️ Speech listen started: $isListening');
      if (mounted) {
        setState(() => _isListening = isListening);
      }
    } catch (e) {
      debugPrint('Error starting speech listening: $e');
      if (mounted) {
        setState(() => _isListening = false);
      }
    }
  }

  Future<void> _stopListening() async {
    if (_isListening) {
      await _speechToText.stop();
    } else {
      await _speechToText.cancel();
    }
    if (mounted) {
      setState(() => _isListening = false);
    }
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (!mounted) return;
    debugPrint('🎤 Transcript received: "${result.recognizedWords}"');
    debugPrint('   - isFinal: ${result.finalResult}');
    debugPrint('   - confidence: ${result.confidence}');
    setState(() {
      _transcript = result.recognizedWords;
    });
  }

  Future<void> _transcribeAudio(String audioPath, String title) async {
    try {
      debugPrint('📝 Starting post-recording transcription for: $audioPath');

      // Initialize speech recognition if not already done
      await _initSpeech();

      if (!_speechAvailable) {
        debugPrint(
          '⚠️ Speech recognition not available, skipping transcription',
        );
        return;
      }

      // Create a completer to wait for transcription
      String finalTranscript = '';

      // Start listening for transcription
      await _speechToText.listen(
        onResult: (result) {
          if (mounted) {
            setState(() {
              finalTranscript = result.recognizedWords;
              _transcript = result.recognizedWords;
            });
          }
          debugPrint('📝 Transcription result: ${result.recognizedWords}');
        },
        partialResults: true,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 30),
        cancelOnError: false,
        localeId: 'en_US',
      );

      // Wait for speech to complete
      await Future.delayed(const Duration(seconds: 5));
      await _speechToText.stop();

      // Update the recording with transcription if we got any
      if (finalTranscript.isNotEmpty) {
        debugPrint('✅ Transcription completed: "$finalTranscript"');
        await _storage.updateRecordingTranscription(title, finalTranscript);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('✅ Transcription completed'),
              backgroundColor: Colors.green.shade600,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        debugPrint('⚠️ No transcription generated');
      }
    } catch (e) {
      debugPrint('❌ Error during transcription: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Transcription failed: $e'),
            backgroundColor: Colors.orange.shade600,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _amplitudeSubscription?.cancel();
    _speechToText.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission required'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final dir = await getApplicationDocumentsDirectory();
    final filePath =
        '${dir.path}/recording_${DateTime.now().millisecondsSinceEpoch}.m4a';

    final config = const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 128000,
      sampleRate: 44100,
    );

    await _recorder.start(config, path: filePath);

    // Listen to amplitude stream for real-time visualization
    _amplitudeSubscription = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((amplitude) {
          if (mounted && _isRecording) {
            setState(() {
              // Normalize amplitude to 0.0-1.0 range
              _currentAmplitude = (amplitude.current + 50).clamp(0, 50) / 50;

              // Shift waveform data and add new value
              _waveformData.removeAt(0);
              _waveformData.add(_currentAmplitude);
            });
          }
        });

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _elapsedSeconds++);
      }
    });

    // Speech recognition disabled during recording due to Android microphone conflicts
    // The recorder and speech_to_text cannot use the microphone simultaneously
    if (_enableSpeechDuringRecording) {
      debugPrint('📝 Starting speech initialization...');
      await _initSpeech();
      Future.delayed(const Duration(milliseconds: 500), () async {
        debugPrint('📝 Starting listening...');
        await _startListening();
      });
    } else {
      debugPrint(
        '⚠️ Live transcription disabled to prevent microphone conflicts',
      );
    }

    setState(() {
      _isRecording = true;
      _elapsedSeconds = 0;
      _transcript = '';
    });
  }

  Future<void> _pauseRecording() async {
    await _recorder.pause();
    _ticker?.cancel();
    _amplitudeSubscription?.cancel();
    await _stopListening();
    setState(() {});
  }

  Future<void> _stopRecording() async {
    final path = await _recorder.stop();
    _ticker?.cancel();
    _amplitudeSubscription?.cancel();
    await _stopListening();

    if (mounted) {
      setState(() => _isRecording = false);
    }

    if (!mounted) return;

    if (path != null && path.isNotEmpty) {
      // Save to persistent storage with live transcription
      await _storage.saveRecording(
        title: 'Recording ${DateTime.now().hour}:${DateTime.now().minute}',
        filePath: path,
        durationSeconds: _elapsedSeconds,
        transcription: _transcript.isNotEmpty ? _transcript : null,
      );

      // Show interstitial ad after saving
      await AdService().showInterstitialAd();

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _transcript.isNotEmpty
                  ? '✅ Recording saved with transcription'
                  : '✅ Recording saved',
            ),
            backgroundColor: Colors.green.shade600,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              // Back button
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(
                    Icons.arrow_back,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ),
              ),

              const SizedBox(height: 32),

              // Circular icon with soft background
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: 0.15),
                      Colors.blue.withValues(alpha: 0.1),
                      Colors.cyan.withValues(alpha: 0.12),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 70,
                    color: AppColors.primary.withValues(alpha: 0.6),
                  ),
                ),
              ),

              const SizedBox(height: 32),

              // Transcription text
              Text(
                _transcriptionDisplay,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary.withValues(alpha: 0.7),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 40),

              // Waveform visualization
              SizedBox(
                height: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(50, (index) {
                    // Use real-time amplitude data when recording
                    final amplitudeValue = _isRecording
                        ? _waveformData[index]
                        : 0.1;
                    final baseHeight = 8.0;
                    final maxHeight = 50.0;
                    final height =
                        baseHeight +
                        (amplitudeValue * (maxHeight - baseHeight));

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.2),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        curve: Curves.easeOut,
                        width: 2.5,
                        height: height,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          gradient: _isRecording
                              ? LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [
                                    AppColors.primary,
                                    AppColors.primary.withValues(alpha: 0.6),
                                  ],
                                )
                              : LinearGradient(
                                  colors: [
                                    AppColors.textMuted.withValues(alpha: 0.2),
                                    AppColors.textMuted.withValues(alpha: 0.2),
                                  ],
                                ),
                        ),
                      ),
                    );
                  }),
                ),
              ),

              const Spacer(),

              // Control buttons row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Pause button
                  GestureDetector(
                    onTap: _isRecording ? _pauseRecording : null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.pause,
                          color: _isRecording
                              ? AppColors.textPrimary
                              : AppColors.textMuted.withValues(alpha: 0.4),
                          size: 30,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Pause',
                          style: TextStyle(
                            color: _isRecording
                                ? AppColors.textPrimary
                                : AppColors.textMuted.withValues(alpha: 0.4),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 60),

                  // Large circular record button
                  GestureDetector(
                    onTap: _isRecording ? _stopRecording : _startRecording,
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isRecording
                            ? AppColors.primary
                            : AppColors.primary.withValues(alpha: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.4),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isRecording ? Icons.stop : Icons.mic,
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                  ),

                  const SizedBox(width: 60),

                  // Stop button
                  GestureDetector(
                    onTap: _isRecording ? _stopRecording : null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.close,
                          color: _isRecording
                              ? Colors.red
                              : AppColors.textMuted.withValues(alpha: 0.4),
                          size: 30,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Stop',
                          style: TextStyle(
                            color: _isRecording
                                ? Colors.red
                                : AppColors.textMuted.withValues(alpha: 0.4),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Timer
              Text(
                _formatTime(_elapsedSeconds),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                  letterSpacing: 1.5,
                ),
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
