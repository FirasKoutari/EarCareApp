import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

/// Service to detect and monitor headphone/audio device connections
class HeadphoneService {
  static HeadphoneService? _instance;
  static HeadphoneService get instance => _instance ??= HeadphoneService._();

  HeadphoneService._();

  AudioSession? _audioSession;
  final _headphoneStatusController =
      StreamController<HeadphoneStatus>.broadcast();
  StreamSubscription? _deviceSubscription;

  /// Stream of headphone connection status changes
  Stream<HeadphoneStatus> get headphoneStatusStream =>
      _headphoneStatusController.stream;

  /// Current headphone status
  HeadphoneStatus _currentStatus = HeadphoneStatus.disconnected;
  HeadphoneStatus get currentStatus => _currentStatus;

  /// Initialize the headphone detection service
  Future<void> initialize() async {
    try {
      _audioSession = await AudioSession.instance;

      // Configure for playback/recording - FORCE headset-only routing
      await _audioSession!.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionMode: AVAudioSessionMode.voiceChat,
          // Android: Use voiceCommunication to FORCE headset/earpiece only (NO SPEAKER)
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            usage: AndroidAudioUsage.voiceCommunication,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: false,
        ),
      );

      // Check initial status
      await _checkHeadphoneStatus();

      // Listen for device changes
      _deviceSubscription = _audioSession!.devicesChangedEventStream.listen((
        _,
      ) {
        _checkHeadphoneStatus();
      });

      debugPrint('🎧 HeadphoneService initialized');
    } catch (e) {
      debugPrint('❌ HeadphoneService initialization error: $e');
      _updateStatus(HeadphoneStatus.error);
    }
  }

  /// Check current headphone connection status
  Future<void> _checkHeadphoneStatus() async {
    try {
      final devices = await _audioSession!.getDevices();

      bool hasWiredHeadphones = false;
      bool hasBluetoothAudio = false;
      String deviceName = '';

      for (final device in devices) {
        if (device.isOutput) {
          // Check for wired headphones
          if (device.type == AudioDeviceType.wiredHeadphones ||
              device.type == AudioDeviceType.wiredHeadset) {
            hasWiredHeadphones = true;
            deviceName = device.name;
          }
          // Check for Bluetooth audio devices
          if (device.type == AudioDeviceType.bluetoothA2dp ||
              device.type == AudioDeviceType.bluetoothSco ||
              device.type == AudioDeviceType.bluetoothLe) {
            hasBluetoothAudio = true;
            deviceName = device.name;
          }
        }
      }

      if (hasWiredHeadphones) {
        _updateStatus(HeadphoneStatus.wiredConnected, deviceName);
      } else if (hasBluetoothAudio) {
        _updateStatus(HeadphoneStatus.bluetoothConnected, deviceName);
      } else {
        _updateStatus(HeadphoneStatus.disconnected);
      }
    } catch (e) {
      debugPrint('❌ Error checking headphone status: $e');
      _updateStatus(HeadphoneStatus.error);
    }
  }

  void _updateStatus(HeadphoneStatus status, [String deviceName = '']) {
    _currentStatus = status;
    _headphoneStatusController.add(status);

    switch (status) {
      case HeadphoneStatus.wiredConnected:
        debugPrint('🎧 Wired headphones connected: $deviceName');
        break;
      case HeadphoneStatus.bluetoothConnected:
        debugPrint('🎧 Bluetooth audio connected: $deviceName');
        break;
      case HeadphoneStatus.disconnected:
        debugPrint('🔇 No headphones connected');
        break;
      case HeadphoneStatus.error:
        debugPrint('⚠️ Headphone detection error');
        break;
    }
  }

  /// Check if any audio output device (headphones/bluetooth) is connected
  bool get isHeadphoneConnected =>
      _currentStatus == HeadphoneStatus.wiredConnected ||
      _currentStatus == HeadphoneStatus.bluetoothConnected;

  /// Get friendly status message
  String get statusMessage {
    switch (_currentStatus) {
      case HeadphoneStatus.wiredConnected:
        return 'Wired headphones connected';
      case HeadphoneStatus.bluetoothConnected:
        return 'Bluetooth audio connected';
      case HeadphoneStatus.disconnected:
        return 'Connect headphones to start';
      case HeadphoneStatus.error:
        return 'Unable to detect audio devices';
    }
  }

  /// Dispose resources
  Future<void> dispose() async {
    await _deviceSubscription?.cancel();
    await _headphoneStatusController.close();
    _instance = null;
  }
}

/// Enum representing headphone connection states
enum HeadphoneStatus { disconnected, wiredConnected, bluetoothConnected, error }
