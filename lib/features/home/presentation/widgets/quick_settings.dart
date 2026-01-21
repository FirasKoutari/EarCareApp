import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class QuickSettings extends StatelessWidget {
  final bool isNoiseReductionOn;
  final bool isFeedbackCancellationOn;
  final ValueChanged<bool> onNoiseReductionChanged;
  final ValueChanged<bool> onFeedbackCancellationChanged;

  const QuickSettings({
    super.key,
    required this.isNoiseReductionOn,
    required this.isFeedbackCancellationOn,
    required this.onNoiseReductionChanged,
    required this.onFeedbackCancellationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _buildQuickSettingCard(
            icon: Icons.noise_aware,
            label: 'Noise\nReduction',
            isActive: isNoiseReductionOn,
            onTap: () => onNoiseReductionChanged(!isNoiseReductionOn),
            activeColor: AppColors.secondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildQuickSettingCard(
            icon: Icons.spatial_audio_off,
            label: 'Echo\nCancel',
            isActive: isFeedbackCancellationOn,
            onTap: () =>
                onFeedbackCancellationChanged(!isFeedbackCancellationOn),
            activeColor: AppColors.accent,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickSettingCard({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    required Color activeColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: isActive
              ? activeColor.withValues(alpha: 0.15)
              : AppColors.cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive ? activeColor : AppColors.surface,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isActive ? activeColor : AppColors.textMuted,
              size: 24,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isActive ? activeColor : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
