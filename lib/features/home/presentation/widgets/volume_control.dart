import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class VolumeControl extends StatelessWidget {
  final double masterVolume;
  final double leftVolume;
  final double rightVolume;
  final bool isBalanceLocked;

  final ValueChanged<double> onMasterVolumeChanged;
  final ValueChanged<double> onLeftVolumeChanged;
  final ValueChanged<double> onRightVolumeChanged;
  final ValueChanged<bool> onBalanceLockChanged;

  const VolumeControl({
    super.key,
    required this.masterVolume,
    required this.leftVolume,
    required this.rightVolume,
    required this.isBalanceLocked,
    required this.onMasterVolumeChanged,
    required this.onLeftVolumeChanged,
    required this.onRightVolumeChanged,
    required this.onBalanceLockChanged,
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.volume_up,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Volume',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Text(
                '${masterVolume.round()}%',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ✅ Master slider disabled when NOT linked
          _buildMasterSlider(
            value: masterVolume,
            onChanged: isBalanceLocked ? onMasterVolumeChanged : null,
          ),

          const SizedBox(height: 20),

          // Balance lock toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () => onBalanceLockChanged(!isBalanceLocked),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isBalanceLocked
                        ? AppColors.primary.withValues(alpha: 0.2)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isBalanceLocked ? AppColors.primary : AppColors.textMuted,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isBalanceLocked ? Icons.link : Icons.link_off,
                        color: isBalanceLocked ? AppColors.primary : AppColors.textMuted,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isBalanceLocked ? 'Linked' : 'Independent',
                        style: TextStyle(
                          color: isBalanceLocked ? AppColors.primary : AppColors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ✅ L/R always adjustable independently
          Row(
            children: [
              Expanded(
                child: _buildChannelSlider(
                  label: 'L',
                  value: leftVolume,
                  onChanged: onLeftVolumeChanged,
                  color: const Color(0xFF6C63FF),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildChannelSlider(
                  label: 'R',
                  value: rightVolume,
                  onChanged: onRightVolumeChanged,
                  color: const Color(0xFF00D9FF),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMasterSlider({
    required double value,
    required ValueChanged<double>? onChanged, // null => disabled
  }) {
    final isDisabled = onChanged == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Optional small label to make it clear
        Text(
          isDisabled ? 'Master (disabled when Independent)' : 'Master',
          style: TextStyle(
            color: isDisabled ? AppColors.textMuted : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: isDisabled ? 0.55 : 1.0,
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 8,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),

              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.surface,
              thumbColor: Colors.white,

              // ✅ overlayColor must be conditional (no disabledOverlayColor exists)
              overlayColor: isDisabled
                  ? Colors.transparent
                  : AppColors.primary.withValues(alpha: 0.2),

              disabledActiveTrackColor: AppColors.surface,
              disabledInactiveTrackColor: AppColors.surface,
              disabledThumbColor: AppColors.textMuted,
            ),
            child: Slider(
              value: value,
              min: 0,
              max: 100,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelSlider({
    required String label,
    required double value,
    required ValueChanged<double> onChanged,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              Text(
                '${value.round()}%',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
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
        ],
      ),
    );
  }
}
