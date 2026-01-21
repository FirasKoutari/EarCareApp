import 'dart:math';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class AudioVisualizer extends StatefulWidget {
  final bool isActive;
  final double audioLevel;

  const AudioVisualizer({
    super.key,
    required this.isActive,
    this.audioLevel = 0.0,
  });

  @override
  State<AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<AudioVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<double> _barHeights = List.generate(30, (_) => 0.3);
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    )..addListener(_updateBars);
  }

  @override
  void didUpdateWidget(AudioVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _controller.repeat();
    } else if (!widget.isActive && oldWidget.isActive) {
      _controller.stop();
      _resetBars();
    }
  }

  void _updateBars() {
    if (widget.isActive) {
      setState(() {
        // Use actual audio level if available, otherwise use random animation
        final level = widget.audioLevel > 0.01 ? widget.audioLevel : 0.5;
        for (int i = 0; i < _barHeights.length; i++) {
          // Create a wave-like pattern scaled by audio level
          double baseHeight =
              0.2 + (level * 0.6) * sin((i / _barHeights.length) * pi);
          double randomVariation = _random.nextDouble() * 0.2 * level;
          _barHeights[i] = (baseHeight + randomVariation).clamp(0.1, 1.0);
        }
      });
    }
  }

  void _resetBars() {
    setState(() {
      for (int i = 0; i < _barHeights.length; i++) {
        _barHeights[i] = 0.15;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.surface, width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(
          _barHeights.length,
          (index) => AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 4,
            height: _barHeights[index] * 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: widget.isActive
                  ? LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                    )
                  : LinearGradient(
                      colors: [
                        AppColors.textMuted.withValues(alpha: 0.3),
                        AppColors.textMuted.withValues(alpha: 0.5),
                      ],
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
