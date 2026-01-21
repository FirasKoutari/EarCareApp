import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class EqualizerCard extends StatelessWidget {
  final double bass;
  final double mid;
  final double treble;
  final ValueChanged<double> onBassChanged;
  final ValueChanged<double> onMidChanged;
  final ValueChanged<double> onTrebleChanged;

  const EqualizerCard({
    super.key,
    required this.bass,
    required this.mid,
    required this.treble,
    required this.onBassChanged,
    required this.onMidChanged,
    required this.onTrebleChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.surface, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.equalizer,
                  color: AppColors.secondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Equalizer',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  // Reset to defaults
                },
                child: const Text(
                  'Reset',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Vertical Sliders
          SizedBox(
            height: 200,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildVerticalSlider(
                  label: 'Bass',
                  frequency: '250Hz',
                  value: bass,
                  onChanged: onBassChanged,
                  color: const Color(0xFFFF6584),
                ),
                _buildVerticalSlider(
                  label: 'Mid',
                  frequency: '1kHz',
                  value: mid,
                  onChanged: onMidChanged,
                  color: const Color(0xFF6C63FF),
                ),
                _buildVerticalSlider(
                  label: 'Treble',
                  frequency: '4kHz',
                  value: treble,
                  onChanged: onTrebleChanged,
                  color: const Color(0xFF00D9FF),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalSlider({
    required String label,
    required String frequency,
    required double value,
    required ValueChanged<double> onChanged,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          '${(value - 50).round()}dB',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 8,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
                activeTrackColor: color,
                inactiveTrackColor: color.withValues(alpha: 0.2),
                thumbColor: Colors.white,
                overlayColor: color.withValues(alpha: 0.2),
              ),
              child: Slider(
                value: value,
                min: 0,
                max: 100,
                onChanged: onChanged,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        Text(
          frequency,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    );
  }
}
