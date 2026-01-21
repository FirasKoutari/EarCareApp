class AppConstants {
  // App info
  static const String appName = 'Ear Aid';
  static const String appVersion = '1.0.0';

  // Audio settings defaults
  static const double defaultVolume = 50.0;
  static const double minVolume = 0.0;
  static const double maxVolume = 100.0;

  // Equalizer defaults
  static const double defaultBass = 50.0;
  static const double defaultMid = 50.0;
  static const double defaultTreble = 50.0;

  // Preset names
  static const String presetNormal = 'Normal';
  static const String presetVoiceBoost = 'Voice Boost';
  static const String presetMusic = 'Music';
  static const String presetOutdoor = 'Outdoor';
  static const String presetCustom = 'Custom';

  // Animation durations
  static const Duration animationFast = Duration(milliseconds: 150);
  static const Duration animationNormal = Duration(milliseconds: 300);
  static const Duration animationSlow = Duration(milliseconds: 500);
}
