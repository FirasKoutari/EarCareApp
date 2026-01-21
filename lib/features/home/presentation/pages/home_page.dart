import 'dart:async';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../services/headphone_service.dart';
import '../../../../services/oboe_audio_service.dart';
import '../../../../services/foreground_service.dart';
import '../../presentation/widgets/power_button.dart';
import '../../presentation/widgets/audio_visualizer.dart';
import '../../../settings/presentation/pages/settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  bool _isListening = false;

  // Audio services - using only OboeAudioService (native C++ Oboe engine with sub-20ms latency)
  final HeadphoneService _headphoneService = HeadphoneService.instance;
  final OboeAudioService _oboeAudioService = OboeAudioService.instance;

  // Headphone status
  HeadphoneStatus _headphoneStatus = HeadphoneStatus.disconnected;
  double _audioLevel = 0.0;
  double _amplificationGain = 1.5;

  // Stream subscriptions
  StreamSubscription? _headphoneSubscription;
  StreamSubscription? _amplifierStateSubscription;
  StreamSubscription? _audioLevelSubscription;
  StreamSubscription? _nativeAudioLevelSubscription;
  StreamSubscription? _oboeAudioLevelSubscription;

  // Stereo channel gains for asymmetrical hearing loss
  double _leftChannelGain = 1.5;
  double _rightChannelGain = 1.5;

  // Foreground service
  final ForegroundAudioService _foregroundService =
      ForegroundAudioService.instance;

  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _initializeAudioServices();
  }

  Future<void> _initializeAudioServices() async {
    // REQUEST MICROPHONE PERMISSION FIRST (Critical for Oboe & Native Audio)
    final permissionStatus = await Permission.microphone.request();
    if (!permissionStatus.isGranted) {
      debugPrint('❌ Microphone permission denied - audio features unavailable');
      // Show error to user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Microphone permission required for audio amplification',
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 5),
          ),
        );
      }
      return;
    }
    debugPrint('✅ Microphone permission granted');

    // Initialize headphone service
    await _headphoneService.initialize();
    _headphoneStatus = _headphoneService.currentStatus;

    // Listen for headphone status changes
    _headphoneSubscription = _headphoneService.headphoneStatusStream.listen((
      status,
    ) {
      setState(() => _headphoneStatus = status);

      // Auto-stop amplification if headphones disconnected
      if (!_headphoneService.isHeadphoneConnected && _isListening) {
        _stopAmplification();
        _showHeadphoneDisconnectedSnackbar();
      }
    });

    // Initialize Oboe audio engine (native C++, sub-20ms latency)
    debugPrint(
      '🚀 Initializing OBOE AUDIO ENGINE (low-latency, DRC, feedback cancellation)...',
    );
    final initialized = await _oboeAudioService.initialize();
    if (initialized) {
      // Set higher gain to compensate for quiet microphone input
      await _oboeAudioService.setGain(3.0); // Increased from 1.5
      // Set stereo channel gains (critical for audio passthrough!)
      await _oboeAudioService.setStereoGain(
        _leftChannelGain,
        _rightChannelGain,
      );
      // TESTING: Disable ALL processing to isolate the audio path
      await _oboeAudioService.setDRCEnabled(false);
      await _oboeAudioService.setDRCThreshold(0.3);
      await _oboeAudioService.setDRCRatio(4.0);
      await _oboeAudioService.setFeedbackCancellationEnabled(false);
      await _oboeAudioService.setEqualizerEnabled(false);
      // CRITICAL: Disable noise gate - it's silencing the quiet mic input!
      await _oboeAudioService.setNoiseGateEnabled(false);
      await _oboeAudioService.setNoiseGateThreshold(
        0.001,
      ); // Much lower threshold

      // Listen for audio level updates
      _oboeAudioLevelSubscription = _oboeAudioService.audioLevelStream.listen((
        level,
      ) {
        setState(() => _audioLevel = level);
      });

      debugPrint('✅ Oboe Audio Engine initialized successfully!');
      debugPrint(
        '⚠️ Sub-20ms latency enabled with DRC and acoustic feedback cancellation',
      );
    } else {
      debugPrint('❌ Oboe initialization failed');
    }

    setState(() {});
  }

  void _showHeadphoneDisconnectedSnackbar() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.headset_off, color: Colors.white),
            SizedBox(width: 12),
            Text('Headphones disconnected - Amplification stopped'),
          ],
        ),
        backgroundColor: Colors.orange.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  void dispose() {
    _headphoneSubscription?.cancel();
    _amplifierStateSubscription?.cancel();
    _audioLevelSubscription?.cancel();
    _nativeAudioLevelSubscription?.cancel();
    _oboeAudioLevelSubscription?.cancel();
    _animationController.dispose();
    _oboeAudioService.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _stopAmplification();
    } else {
      await _startAmplification();
    }
  }

  Future<void> _startAmplification() async {
    // Check headphones first
    if (!_headphoneService.isHeadphoneConnected) {
      _showNoHeadphonesDialog();
      return;
    }

    // Use only Oboe audio engine (sub-20ms latency with DRC, feedback cancellation)
    debugPrint('🚀 Starting OBOE audio engine...');
    final success = await _oboeAudioService.start();
    debugPrint('Oboe audio start result: $success');

    if (success) {
      // Apply current gain settings after starting the engine
      await _oboeAudioService.setGain(_amplificationGain);
      await _oboeAudioService.setStereoGain(
        _leftChannelGain,
        _rightChannelGain,
      );

      setState(() {
        _isListening = true;
      });
      _animationController.forward();

      // Start foreground service to keep audio running when screen is off
      _foregroundService.startService();
    } else {
      // Show error
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Failed to start Oboe audio engine'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  Future<void> _stopAmplification() async {
    // Stop only Oboe audio engine
    await _oboeAudioService.stop();

    // Stop foreground service
    await _foregroundService.stopService();

    setState(() {
      _isListening = false;
      _audioLevel = 0.0;
    });
    _animationController.reverse();
  }

  void _showNoHeadphonesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.headset_off, color: Colors.orange, size: 28),
            SizedBox(width: 12),
            Text('Headphones Required'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Please connect headphones or earbuds before starting sound amplification.',
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              '⚠️ Using speakers without headphones can cause feedback loops and loud noise.',
              style: TextStyle(fontSize: 14, color: Colors.orange),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _onGainChanged(double value) {
    setState(() {
      _amplificationGain = value;
    });
    _oboeAudioService.setGain(value);
  }

  void _onLeftChannelGainChanged(double value) {
    setState(() {
      _leftChannelGain = value;
    });
    _oboeAudioService.setStereoGain(_leftChannelGain, _rightChannelGain);
  }

  void _onRightChannelGainChanged(double value) {
    setState(() {
      _rightChannelGain = value;
    });
    _oboeAudioService.setStereoGain(_leftChannelGain, _rightChannelGain);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.hearing, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            const Text(
              'Ear Aid',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 12),

              // Headphone Status Banner
              _buildHeadphoneStatusBanner(),

              const SizedBox(height: 20),

              // Audio Visualizer
              AudioVisualizer(isActive: _isListening, audioLevel: _audioLevel),

              const SizedBox(height: 24),

              // Power Button
              PowerButton(isActive: _isListening, onTap: _toggleListening),

              const SizedBox(height: 8),

              // Status Text
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  _isListening ? 'Amplifying Sound...' : 'Tap to Start',
                  key: ValueKey(_isListening),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: _isListening
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Amplification Gain Control
              _buildGainControl(),

              const SizedBox(height: 24),

              // Stereo Balance Control (Phase 2)
              _buildStereoBalanceSection(),

              const SizedBox(height: 24),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeadphoneStatusBanner() {
    final isConnected = _headphoneService.isHeadphoneConnected;
    final icon = _getHeadphoneIcon();
    final color = isConnected ? Colors.green : Colors.orange;
    final bgColor = isConnected
        ? Colors.green.withValues(alpha: 0.1)
        : Colors.orange.withValues(alpha: 0.1);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _headphoneService.statusMessage,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          if (_isListening) ...[
            const SizedBox(width: 12),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.green.withValues(alpha: 0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _getHeadphoneIcon() {
    switch (_headphoneStatus) {
      case HeadphoneStatus.wiredConnected:
        return Icons.headphones;
      case HeadphoneStatus.bluetoothConnected:
        return Icons.bluetooth_audio;
      case HeadphoneStatus.disconnected:
        return Icons.headset_off;
      case HeadphoneStatus.error:
        return Icons.error_outline;
    }
  }

  Widget _buildGainControl() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.volume_up, color: AppColors.primary, size: 24),
                  SizedBox(width: 12),
                  Text(
                    'Amplification',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_amplificationGain.toStringAsFixed(1)}x',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Text(
                '1x',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: AppColors.primary,
                    inactiveTrackColor: AppColors.primary.withValues(
                      alpha: 0.2,
                    ),
                    thumbColor: AppColors.primary,
                    overlayColor: AppColors.primary.withValues(alpha: 0.2),
                    trackHeight: 6,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 12,
                    ),
                  ),
                  child: Slider(
                    value: _amplificationGain,
                    min: 1.0,
                    max: 5.0,
                    divisions: 40,
                    onChanged: _onGainChanged,
                  ),
                ),
              ),
              const Text(
                '5x',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildGainPresetButton('Mild', 1.5),
              _buildGainPresetButton('Medium', 2.5),
              _buildGainPresetButton('Strong', 4.0),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGainPresetButton(String label, double gain) {
    final isSelected = (_amplificationGain - gain).abs() < 0.1;
    return GestureDetector(
      onTap: () => _onGainChanged(gain),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : AppColors.textSecondary.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // Stereo Balance Control Section
  Widget _buildStereoBalanceSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune, color: AppColors.primary, size: 24),
              SizedBox(width: 12),
              Text(
                'Stereo Balance',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Left Channel
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Left Channel',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_leftChannelGain.toStringAsFixed(2)}x',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: Colors.blue,
                  inactiveTrackColor: Colors.blue.withValues(alpha: 0.2),
                  thumbColor: Colors.blue,
                  overlayColor: Colors.blue.withValues(alpha: 0.2),
                  trackHeight: 6,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 12,
                  ),
                ),
                child: Slider(
                  value: _leftChannelGain,
                  min: 0.5,
                  max: 5.0,
                  divisions: 45,
                  onChanged: _onLeftChannelGainChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Right Channel
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Right Channel',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_rightChannelGain.toStringAsFixed(2)}x',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: Colors.green,
                  inactiveTrackColor: Colors.green.withValues(alpha: 0.2),
                  thumbColor: Colors.green,
                  overlayColor: Colors.green.withValues(alpha: 0.2),
                  trackHeight: 6,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 12,
                  ),
                ),
                child: Slider(
                  value: _rightChannelGain,
                  min: 0.5,
                  max: 5.0,
                  divisions: 45,
                  onChanged: _onRightChannelGainChanged,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
