import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service manager for Android foreground audio service.
/// Keeps the app's audio engine alive when screen is off or app is backgrounded.
class ForegroundAudioService {
  static ForegroundAudioService? _instance;
  static ForegroundAudioService get instance =>
      _instance ??= ForegroundAudioService._();

  ForegroundAudioService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.ear_app/foreground_service',
  );

  bool _isRunning = false;

  /// Whether foreground service is active
  bool get isRunning => _isRunning;

  /// Start foreground audio service
  /// Shows persistent notification to prevent OS from killing the app
  Future<bool> startService() async {
    if (!Platform.isAndroid) {
      debugPrint('⚠️ Foreground service only available on Android');
      return false;
    }

    if (_isRunning) return true;

    try {
      final result = await _channel.invokeMethod<bool>('startService');
      _isRunning = result ?? false;

      if (_isRunning) {
        debugPrint('✅ Foreground audio service started');
        debugPrint('📢 Persistent notification shown');
      }

      return _isRunning;
    } on PlatformException catch (e) {
      debugPrint('❌ Error starting foreground service: ${e.message}');
      return false;
    }
  }

  /// Stop foreground audio service
  /// Removes persistent notification
  Future<void> stopService() async {
    if (!Platform.isAndroid || !_isRunning) return;

    try {
      await _channel.invokeMethod<void>('stopService');
      _isRunning = false;
      debugPrint('✅ Foreground audio service stopped');
    } on PlatformException catch (e) {
      debugPrint('❌ Error stopping foreground service: ${e.message}');
    }
  }

  /// Check if service is still running
  Future<bool> isServiceRunning() async {
    if (!Platform.isAndroid) return false;

    try {
      final result = await _channel.invokeMethod<bool>('isServiceRunning');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('❌ Error checking service status: ${e.message}');
      return false;
    }
  }
}
