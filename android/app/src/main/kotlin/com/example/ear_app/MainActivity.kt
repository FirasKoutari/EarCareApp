package com.example.ear_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.ear_app/audio_routing"
    private val NATIVE_AUDIO_CHANNEL = "com.example.ear_app/native_audio"
    private val AUDIO_LEVEL_CHANNEL = "com.example.ear_app/audio_level"
    private val STATE_CHANNEL = "com.example.ear_app/audio_state"
    private val OBOE_AUDIO_CHANNEL = "com.example.ear_app/oboe_audio"
    
    private var audioManager: AudioManager? = null
    private var headphoneReceiver: BroadcastReceiver? = null
    private var nativeAudioEngine: NativeAudioEngine? = null
    
    // Event channels for streaming data to Flutter
    private var audioLevelSink: EventChannel.EventSink? = null
    private var stateSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        
        // Initialize native audio engine
        nativeAudioEngine = NativeAudioEngine(this)
        nativeAudioEngine?.initialize()
        
        // Set up callbacks
        nativeAudioEngine?.setOnAudioLevelCallback { level ->
            mainHandler.post {
                audioLevelSink?.success(level.toDouble())
            }
        }
        
        nativeAudioEngine?.setOnStateCallback { state ->
            mainHandler.post {
                stateSink?.success(state)
            }
        }
        
        // Audio level event channel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_LEVEL_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    audioLevelSink = events
                }
                override fun onCancel(arguments: Any?) {
                    audioLevelSink = null
                }
            })
        
        // State event channel
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, STATE_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    stateSink = events
                }
                override fun onCancel(arguments: Any?) {
                    stateSink = null
                }
            })
        
        // Native audio method channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NATIVE_AUDIO_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> {
                    val success = nativeAudioEngine?.initialize() ?: false
                    result.success(success)
                }
                "start" -> {
                    val success = nativeAudioEngine?.start() ?: false
                    result.success(success)
                }
                "stop" -> {
                    nativeAudioEngine?.stop()
                    result.success(true)
                }
                "setGain" -> {
                    val gain = call.argument<Double>("gain") ?: 1.5
                    nativeAudioEngine?.setGain(gain.toFloat())
                    result.success(true)
                }
                "setStereoGain" -> {
                    val leftGain = call.argument<Double>("leftGain") ?: 1.5
                    val rightGain = call.argument<Double>("rightGain") ?: 1.5
                    nativeAudioEngine?.setStereoGain(leftGain.toFloat(), rightGain.toFloat())
                    result.success(true)
                }
                "setMaxOutputLevel" -> {
                    val level = call.argument<Double>("level") ?: 0.85
                    nativeAudioEngine?.setMaxOutputLevel(level.toFloat())
                    result.success(true)
                }
                "setEchoCancellation" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    nativeAudioEngine?.setEchoCancellation(enabled)
                    result.success(true)
                }
                "setNoiseSuppression" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    nativeAudioEngine?.setNoiseSuppression(enabled)
                    result.success(true)
                }
                "setNoiseGateStrength" -> {
                    val strength = call.argument<Double>("strength") ?: 0.5
                    nativeAudioEngine?.setNoiseGateStrength(strength.toFloat())
                    result.success(true)
                }
                "isRunning" -> {
                    result.success(nativeAudioEngine?.isRunning() ?: false)
                }
                "isHeadphoneConnected" -> {
                    result.success(nativeAudioEngine?.isHeadphoneConnected() ?: false)
                }
                "isAecAvailable" -> {
                    result.success(nativeAudioEngine?.isAecAvailable() ?: false)
                }
                "isNsAvailable" -> {
                    result.success(nativeAudioEngine?.isNsAvailable() ?: false)
                }
                "forceSpeakerOff" -> {
                    nativeAudioEngine?.forceSpeakerOff()
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        
        // Initialize Oboe audio engine MethodChannel
        OboeAudioMethodChannel.setupChannel(flutterEngine, this)
        
        // Initialize Foreground Service MethodChannel
        setupForegroundServiceChannel(flutterEngine)
        
        // Legacy audio routing channel (keep for compatibility)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSpeakerphoneOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    setSpeakerphoneOn(enabled)
                    result.success(true)
                }
                "routeToHeadphones" -> {
                    val success = routeAudioToHeadphones()
                    result.success(success)
                }
                "forceSpeakerOff" -> {
                    forceSpeakerOff()
                    result.success(true)
                }
                "isSpeakerphoneOn" -> {
                    result.success(isSpeakerphoneOn())
                }
                "isWiredHeadsetOn" -> {
                    result.success(isWiredHeadsetOn())
                }
                "isBluetoothHeadsetConnected" -> {
                    result.success(isBluetoothHeadsetConnected())
                }
                "setAudioModeInCall" -> {
                    setAudioModeInCall()
                    result.success(true)
                }
                "setAudioModeNormal" -> {
                    setAudioModeNormal()
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        
        // Register headphone plug receiver
        registerHeadphoneReceiver()
    }

    private fun registerHeadphoneReceiver() {
        headphoneReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == AudioManager.ACTION_HEADSET_PLUG) {
                    val state = intent.getIntExtra("state", -1)
                    if (state == 1) {
                        // Headphones plugged in - ensure speaker is off
                        forceSpeakerOff()
                    }
                }
            }
        }
        
        val filter = IntentFilter(AudioManager.ACTION_HEADSET_PLUG)
        registerReceiver(headphoneReceiver, filter)
    }

    override fun onDestroy() {
        super.onDestroy()
        headphoneReceiver?.let {
            unregisterReceiver(it)
        }
        nativeAudioEngine?.release()
        nativeAudioEngine = null
    }

    private fun setSpeakerphoneOn(enabled: Boolean) {
        audioManager?.let { am ->
            am.isSpeakerphoneOn = enabled
            if (!enabled) {
                // Double-check speaker is off
                am.mode = AudioManager.MODE_IN_COMMUNICATION
                am.isSpeakerphoneOn = false
            }
        }
    }

    private fun isSpeakerphoneOn(): Boolean {
        return audioManager?.isSpeakerphoneOn ?: false
    }

    @Suppress("DEPRECATION")
    private fun isWiredHeadsetOn(): Boolean {
        audioManager?.let { am ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                for (device in devices) {
                    if (device.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        device.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        device.type == AudioDeviceInfo.TYPE_USB_HEADSET) {
                        return true
                    }
                }
                return false
            } else {
                return am.isWiredHeadsetOn
            }
        }
        return false
    }

    private fun isBluetoothHeadsetConnected(): Boolean {
        audioManager?.let { am ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                for (device in devices) {
                    if (device.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                        device.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO) {
                        return true
                    }
                }
            }
        }
        return false
    }

    private fun forceSpeakerOff() {
        audioManager?.let { am ->
            // Force speaker off multiple times to ensure it sticks
            am.isSpeakerphoneOn = false
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            am.isSpeakerphoneOn = false
            
            // If headphones connected, stay in communication mode
            if (isWiredHeadsetOn() || isBluetoothHeadsetConnected()) {
                am.mode = AudioManager.MODE_IN_COMMUNICATION
            }
            am.isSpeakerphoneOn = false
        }
    }

    private fun setAudioModeInCall() {
        audioManager?.let { am ->
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            am.isSpeakerphoneOn = false
        }
    }

    private fun setAudioModeNormal() {
        audioManager?.let { am ->
            am.mode = AudioManager.MODE_NORMAL
            am.isSpeakerphoneOn = false
        }
    }

    private fun routeAudioToHeadphones(): Boolean {
        audioManager?.let { am ->
            // First, check if headphones are connected
            val hasHeadphones = isWiredHeadsetOn() || isBluetoothHeadsetConnected()
            
            if (!hasHeadphones) {
                return false
            }
            
            // Set communication mode - this prioritizes headphones over speaker
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            
            // Explicitly disable speakerphone (multiple calls for reliability)
            am.isSpeakerphoneOn = false
            am.isSpeakerphoneOn = false
            am.isSpeakerphoneOn = false
            
            return true
        }
        return false
    }

    private fun setupForegroundServiceChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, 
            "com.example.ear_app/foreground_service")
        
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    AudioForegroundService.startAudioService(this)
                    result.success(true)
                }
                "stopService" -> {
                    AudioForegroundService.stopAudioService(this)
                    result.success(null)
                }
                "isServiceRunning" -> {
                    // Simple check - in production, use proper service binding
                    result.success(true)  // Assume running if app is active
                }
                else -> result.notImplemented()
            }
        }
    }
}
