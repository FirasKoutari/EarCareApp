import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service to control audio routing on Android
/// Routes audio output specifically to headphones, disabling speaker
class AudioRoutingService {
  static AudioRoutingService? _instance;
  static AudioRoutingService get instance =>
      _instance ??= AudioRoutingService._();

  AudioRoutingService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.ear_app/audio_routing',
  );

  Timer? _speakerCheckTimer;

  /// Route audio to headphones only (disable speaker)
  Future<bool> routeToHeadphones() async {
    try {
      final result = await _channel.invokeMethod<bool>('routeToHeadphones');
      debugPrint('🎧 Audio routed to headphones');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to route audio: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Audio routing error: $e');
      return false;
    }
  }

  /// Enable or disable speakerphone
  Future<bool> setSpeakerphoneOn(bool enabled) async {
    try {
      await _channel.invokeMethod('setSpeakerphoneOn', {'enabled': enabled});
      debugPrint('🔊 Speakerphone ${enabled ? 'enabled' : 'disabled'}');
      return true;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to set speakerphone: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Speakerphone error: $e');
      return false;
    }
  }

  /// Force speaker off (calls native multiple times for reliability)
  Future<bool> forceSpeakerOff() async {
    try {
      await _channel.invokeMethod('forceSpeakerOff');
      debugPrint('🔇 Speaker forced off');
      return true;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to force speaker off: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Force speaker off error: $e');
      return false;
    }
  }

  /// Set audio mode to in-call (forces headphone routing)
  Future<bool> setAudioModeInCall() async {
    try {
      await _channel.invokeMethod('setAudioModeInCall');
      debugPrint('📞 Audio mode set to in-call');
      return true;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to set audio mode: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Audio mode error: $e');
      return false;
    }
  }

  /// Set audio mode to normal
  Future<bool> setAudioModeNormal() async {
    try {
      await _channel.invokeMethod('setAudioModeNormal');
      debugPrint('🔊 Audio mode set to normal');
      return true;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to set audio mode: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Audio mode error: $e');
      return false;
    }
  }

  /// Check if speakerphone is currently on
  Future<bool> isSpeakerphoneOn() async {
    try {
      final result = await _channel.invokeMethod<bool>('isSpeakerphoneOn');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to check speakerphone: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Speakerphone check error: $e');
      return false;
    }
  }

  /// Check if wired headset is connected
  Future<bool> isWiredHeadsetOn() async {
    try {
      final result = await _channel.invokeMethod<bool>('isWiredHeadsetOn');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to check headset: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Headset check error: $e');
      return false;
    }
  }

  /// Check if Bluetooth headset is connected
  Future<bool> isBluetoothHeadsetConnected() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isBluetoothHeadsetConnected',
      );
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('❌ Failed to check Bluetooth: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Bluetooth check error: $e');
      return false;
    }
  }

  /// Disable speaker and route to headphones (comprehensive)
  Future<void> disableSpeaker() async {
    // Set communication mode first (prioritizes headphones)
    await setAudioModeInCall();
    // Then force speaker off multiple times
    await forceSpeakerOff();
    // Route to headphones
    await routeToHeadphones();
    // Force again for good measure
    await forceSpeakerOff();
  }

  /// Start periodic speaker check to ensure it stays off
  void startSpeakerMonitor() {
    _speakerCheckTimer?.cancel();
    _speakerCheckTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final speakerOn = await isSpeakerphoneOn();
      if (speakerOn) {
        debugPrint('⚠️ Speaker was enabled, forcing off');
        await forceSpeakerOff();
      }
    });
    debugPrint('🔍 Speaker monitor started');
  }

  /// Stop periodic speaker check
  void stopSpeakerMonitor() {
    _speakerCheckTimer?.cancel();
    _speakerCheckTimer = null;
    debugPrint('🔍 Speaker monitor stopped');
  }

  /// Dispose resources
  void dispose() {
    stopSpeakerMonitor();
  }
}
