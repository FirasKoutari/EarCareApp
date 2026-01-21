import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class ModernButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final double? width;
  final double height;
  final bool isLoading;
  final bool isSecondary;
  final IconData? icon;

  const ModernButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.width,
    this.height = 50,
    this.isLoading = false,
    this.isSecondary = false,
    this.icon,
  });

  @override
  State<ModernButton> createState() => _ModernButtonState();
}

class _ModernButtonState extends State<ModernButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePress() {
    _controller.forward().then((_) {
      widget.onPressed();
      _controller.reverse();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width ?? double.infinity,
      height: widget.height,
      child: FilledButton.icon(
        onPressed: widget.isLoading ? null : _handlePress,
        icon: widget.isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(
                    widget.isSecondary ? AppColors.primary : Colors.white,
                  ),
                ),
              )
            : Icon(widget.icon ?? Icons.check),
        label: Text(widget.label),
        style: FilledButton.styleFrom(
          backgroundColor: widget.isSecondary
              ? AppColors.surface
              : AppColors.primary,
          foregroundColor: widget.isSecondary
              ? AppColors.primary
              : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: widget.isSecondary ? 0 : 4,
        ),
      ),
    );
  }
}
