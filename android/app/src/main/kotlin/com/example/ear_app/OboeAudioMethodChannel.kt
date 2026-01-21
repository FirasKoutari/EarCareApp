package com.example.ear_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Manages the MethodChannel for Oboe audio engine communication.
 * Bridges between Flutter and native C++ code.
 */
class OboeAudioMethodChannel {
    companion object {
        private const val CHANNEL_NAME = "com.example.ear_app/oboe_audio"
        private const val PERMISSION_REQUEST_CODE = 100
        private const val TAG = "OboeAudioChannel"
        private var audioManager: AudioManager? = null
        private var appContext: Context? = null

        fun setupChannel(flutterEngine: FlutterEngine, context: Context) {
            appContext = context.applicationContext
            audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)

            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialize" -> {
                        val success = NativeAudioBridge.initialize()
                        result.success(success)
                    }
                    "start" -> {
                        // Configure audio routing BEFORE starting Oboe
                        configureAudioRouting()
                        val success = NativeAudioBridge.start()
                        result.success(success)
                    }
                    "stop" -> {
                        NativeAudioBridge.stop()
                        // Restore normal audio mode
                        audioManager?.mode = AudioManager.MODE_NORMAL
                        result.success(null)
                    }
                    "setGain" -> {
                        val gain = call.argument<Double>("gain") ?: 1.5
                        NativeAudioBridge.setGain(gain.toFloat())
                        result.success(null)
                    }
                    "setDRCEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NativeAudioBridge.setDRCEnabled(enabled)
                        result.success(null)
                    }
                    "setDRCThreshold" -> {
                        val threshold = call.argument<Double>("threshold") ?: 0.3
                        NativeAudioBridge.setDRCThreshold(threshold.toFloat())
                        result.success(null)
                    }
                    "setDRCRatio" -> {
                        val ratio = call.argument<Double>("ratio") ?: 4.0
                        NativeAudioBridge.setDRCRatio(ratio.toFloat())
                        result.success(null)
                    }
                    "setFeedbackCancellationEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NativeAudioBridge.setFeedbackCancellationEnabled(enabled)
                        result.success(null)
                    }
                    "setNoiseGateEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        Log.i(TAG, "MethodChannel: setNoiseGateEnabled=$enabled")
                        NativeAudioBridge.setNoiseGateEnabled(enabled)
                        result.success(null)
                    }
                    "setNoiseGateThreshold" -> {
                        val threshold = call.argument<Double>("threshold") ?: 0.01
                        NativeAudioBridge.setNoiseGateThreshold(threshold.toFloat())
                        result.success(null)
                    }
                    "getAudioLevel" -> {
                        val level = NativeAudioBridge.getAudioLevel().toDouble()
                        result.success(level)
                    }
                    "getLatencyMs" -> {
                        val latency = NativeAudioBridge.getLatencyMs().toDouble()
                        result.success(latency)
                    }
                    "getProcessingTimeMs" -> {
                        val processingTime = NativeAudioBridge.getProcessingTimeMs().toDouble()
                        result.success(processingTime)
                    }
                    "setUseVoiceCommunication" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NativeAudioBridge.setUseVoiceCommunication(enabled)
                        // Also mirror Android AudioManager mode for consistency
                        audioManager?.mode = if (enabled) AudioManager.MODE_IN_COMMUNICATION else AudioManager.MODE_NORMAL
                        result.success(null)
                    }
                    "forceRouteToHeadphones" -> {
                        configureAudioRouting()
                        result.success(true)
                    }
                    "getUnderrunCount" -> {
                        val count = NativeAudioBridge.getUnderrunCount()
                        result.success(count)
                    }
                    "setStereoGain" -> {
                        val leftGain = call.argument<Double>("leftGain") ?: 1.5
                        val rightGain = call.argument<Double>("rightGain") ?: 1.5
                        NativeAudioBridge.setStereoGain(leftGain.toFloat(), rightGain.toFloat())
                        result.success(null)
                    }
                    "getLeftGain" -> {
                        val gain = NativeAudioBridge.getLeftGain().toDouble()
                        result.success(gain)
                    }
                    "getRightGain" -> {
                        val gain = NativeAudioBridge.getRightGain().toDouble()
                        result.success(gain)
                    }
                    "setEqualizerBandGain" -> {
                        val bandIndex = call.argument<Int>("bandIndex") ?: 0
                        val gainDb = call.argument<Double>("gainDb") ?: 0.0
                        NativeAudioBridge.setEqualizerBandGain(bandIndex, gainDb.toFloat())
                        result.success(null)
                    }
                    "setEqualizerEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        Log.i(TAG, "MethodChannel: setEqualizerEnabled=$enabled")
                        NativeAudioBridge.setEqualizerEnabled(enabled)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        /**
         * Configure Android AudioManager to route audio to headphones.
         * For hearing amplifier: use MEDIA mode (not VOICE_COMMUNICATION which routes to earpiece).
         */
        private fun configureAudioRouting() {
            audioManager?.let { am ->
                // Use MEDIA mode for hearing amplifier (routes to headphones/aux)
                // NOT MODE_IN_COMMUNICATION (that routes to earpiece/call output - silent!)
                am.mode = AudioManager.MODE_NORMAL
                // Force speaker OFF to ensure headphone-only output
                am.isSpeakerphoneOn = false
                Log.d(TAG, "Audio routing: MODE_NORMAL (MEDIA), speaker=OFF, headphones preferred")

                // Try to explicitly select a communication device (Android 12+)
                val outputs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                var selected: AudioDeviceInfo? = null

                // Prefer wired headphones/headset
                for (dev in outputs) {
                    if (dev.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        dev.type == AudioDeviceInfo.TYPE_WIRED_HEADSET) {
                        selected = dev
                        break
                    }
                }
                // Fallback to Bluetooth SCO/A2DP if present
                if (selected == null) {
                    for (dev in outputs) {
                        if (dev.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                            dev.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP) {
                            selected = dev
                            break
                        }
                    }
                }

                // Do NOT call setCommunicationDevice here.
                // That API is intended for call/voice paths and may re-route audio to the earpiece.
                // In MEDIA mode, the system will route to the correct output (wired/Bluetooth) automatically.
                if (selected != null) {
                    Log.d(TAG, "Selected output device=${selected.productName} type=${selected.type} (MEDIA mode)")
                } else {
                    Log.d(TAG, "No specific output device selected (MEDIA mode will auto-route)")
                }
            }
        }
    }
}
