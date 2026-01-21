import 'package:flutter/material.dart';

class AppColors {
  // Main colors - Modern iOS inspired
  static const Color primary = Color(0xFF007AFF);
  static const Color secondary = Color(0xFF5AC8FA);
  static const Color accent = Color(0xFFFF3B30);

  // Background colors - Clean and minimal
  static const Color background = Color(0xFFF8F8F8);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFF5F5F7);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color darkBackground = Color(0xFF1C1C1E);
  static const Color darkSurface = Color(0xFF2C2C2E);

  // Text colors
  static const Color textPrimary = Color(0xFF000000);
  static const Color textSecondary = Color(0xFF545458);
  static const Color textMuted = Color(0xFFA0A0A8);
  static const Color textLight = Color(0xFFFFFFFF);

  // Status colors
  static const Color success = Color(0xFF34C759);
  static const Color warning = Color(0xFFFF9500);
  static const Color error = Color(0xFFFF3B30);
  static const Color info = Color(0xFF30B0C0);

  // Audio visualization colors
  static const Color waveformActive = Color(0xFF007AFF);
  static const Color waveformInactive = Color(0xFFE5E5E7);

  // Gradient colors
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF007AFF), Color(0xFF5AC8FA)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cardGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF5F5F7)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Shadow color
  static const Color shadow = Color(0x1F000000);
}
