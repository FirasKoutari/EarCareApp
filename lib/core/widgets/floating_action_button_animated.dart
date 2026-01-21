import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class FloatingActionButtonAnimated extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final Color? backgroundColor;
  final double size;

  const FloatingActionButtonAnimated({
    super.key,
    required this.icon,
    required this.onPressed,
    this.backgroundColor,
    this.size = 56,
  });

  @override
  State<FloatingActionButtonAnimated> createState() =>
      _FloatingActionButtonAnimatedState();
}

class _FloatingActionButtonAnimatedState
    extends State<FloatingActionButtonAnimated>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _scaleAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: FloatingActionButton(
        onPressed: widget.onPressed,
        backgroundColor: widget.backgroundColor ?? AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Icon(widget.icon, color: Colors.white, size: 24),
      ),
    );
  }
}
