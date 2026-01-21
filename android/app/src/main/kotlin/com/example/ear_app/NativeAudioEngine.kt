package com.example.ear_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.*
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/**
 * Native Audio Engine for real-time audio processing
 * Uses Android's native AudioRecord and AudioTrack with hardware AEC when available.
 * Routes audio ONLY to headphones, explicitly disabling speaker.
 *
 * IMPORTANT CHANGE:
 * - Replaced hard noise gate (robot/choppy voice) with a soft downward expander + smoothing.
 * - Optional hardware NS/AGC are kept but disabled by default (some devices make voice "robotic").
 */
class NativeAudioEngine(private val context: Context) {

    companion object {
        private const val TAG = "NativeAudioEngine"
        private const val SAMPLE_RATE = 44100
        private const val CHANNEL_CONFIG_IN = AudioFormat.CHANNEL_IN_MONO
        private const val CHANNEL_CONFIG_OUT = AudioFormat.CHANNEL_OUT_STEREO  // Stereo for L/R balance
        private const val AUDIO_FORMAT = AudioFormat.ENCODING_PCM_16BIT
    }

    private var audioManager: AudioManager? = null
    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null

    // Hardware audio effects
    private var echoCanceler: AcousticEchoCanceler? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private var automaticGainControl: AutomaticGainControl? = null

    // Processing state
    private val isRunning = AtomicBoolean(false)
    private var processingThread: Thread? = null

    // Audio parameters
    private var gain: Float = 1.5f
    private var leftGain: Float = 1.5f   // Left channel gain for stereo balance
    private var rightGain: Float = 1.5f  // Right channel gain for stereo balance
    private var maxOutputLevel: Float = 0.85f

    // ===== Noise reduction (SOFT EXPANDER) =====
    // (keeps same external API names: setNoiseSuppression + setNoiseGateStrength)
    private var noiseReductionEnabled: Boolean = true

    // 0.0 = light, 1.0 = stronger (but still natural)
    private var noiseReductionStrength: Float = 0.35f

    // Expander envelope (smooth changes to avoid robotic artifacts)
    private var expanderGain: Float = 1.0f
    private val expanderAttack: Float = 0.18f   // opens fairly fast
    private val expanderRelease: Float = 0.03f  // closes slowly (prevents choppy)

    // Adaptive noise floor (very light & stable)
    private var noiseFloor: Float = 0.012f       // starting estimate
    private val noiseFloorUpAlpha: Float = 0.00035f  // adapts up very slowly
    private val noiseFloorDownAlpha: Float = 0.004f  // adapts down faster

    // Minimum gain under noise reduction (never fully mutes -> more natural)
    private val minExpanderGain: Float = 0.22f

    // ===== Simple high-pass filter (reduce rumble / mic handling noise) =====
    // One-pole high-pass: y[n] = x[n] - x[n-1] + R*y[n-1]
    private var hpPrevX: Float = 0f
    private var hpPrevY: Float = 0f
    private val hpCutoffHz: Float = 80f
    private val hpR: Float by lazy {
        // R = exp(-2*pi*fc/fs)
        kotlin.math.exp((-2.0 * PI * hpCutoffHz / SAMPLE_RATE).toFloat())
    }

    // Hardware effect toggles (disabled by default to avoid "robot voice" on some devices)
    private var useHardwareNS: Boolean = false
    private var useHardwareAGC: Boolean = false

    // Callbacks
    private var onAudioLevelCallback: ((Float) -> Unit)? = null
    private var onStateCallback: ((String) -> Unit)? = null

    // Buffer sizes
    private var minBufferSizeIn = 0
    private var minBufferSizeOut = 0

    // Speaker monitoring
    private val handler = Handler(Looper.getMainLooper())
    private var speakerMonitorRunnable: Runnable? = null

    init {
        audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }

    fun initialize(): Boolean {
        try {
            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO)
                != PackageManager.PERMISSION_GRANTED
            ) {
                Log.e(TAG, "Microphone permission not granted")
                onStateCallback?.invoke("permissionDenied")
                return false
            }

            minBufferSizeIn = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL_CONFIG_IN, AUDIO_FORMAT)
            minBufferSizeOut = AudioTrack.getMinBufferSize(SAMPLE_RATE, CHANNEL_CONFIG_OUT, AUDIO_FORMAT)

            if (minBufferSizeIn == AudioRecord.ERROR || minBufferSizeIn == AudioRecord.ERROR_BAD_VALUE) {
                Log.e(TAG, "Invalid buffer size for AudioRecord")
                return false
            }

            // Keep buffers reasonable for stability (and still low-latency)
            minBufferSizeIn = max(minBufferSizeIn, 4096)
            minBufferSizeOut = max(minBufferSizeOut, 4096)

            Log.d(TAG, "Audio engine initialized. Buffer sizes: in=$minBufferSizeIn, out=$minBufferSizeOut")
            onStateCallback?.invoke("ready")
            return true
        } catch (e: Exception) {
            Log.e(TAG, "Initialization error: ${e.message}")
            onStateCallback?.invoke("error")
            return false
        }
    }

    fun start(): Boolean {
        if (isRunning.get()) {
            Log.w(TAG, "Already running")
            return true
        }

        try {
            onStateCallback?.invoke("starting")

            configureAudioRouting()

            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION, // helps AEC on many devices
                SAMPLE_RATE,
                CHANNEL_CONFIG_IN,
                AUDIO_FORMAT,
                minBufferSizeIn * 2
            )

            if (audioRecord?.state != AudioRecord.STATE_INITIALIZED) {
                Log.e(TAG, "AudioRecord initialization failed")
                release()
                return false
            }

            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()

            val audioFormat = AudioFormat.Builder()
                .setSampleRate(SAMPLE_RATE)
                .setChannelMask(CHANNEL_CONFIG_OUT)
                .setEncoding(AUDIO_FORMAT)
                .build()

            audioTrack = AudioTrack(
                audioAttributes,
                audioFormat,
                minBufferSizeOut * 2,
                AudioTrack.MODE_STREAM,
                AudioManager.AUDIO_SESSION_ID_GENERATE
            )

            if (audioTrack?.state != AudioTrack.STATE_INITIALIZED) {
                Log.e(TAG, "AudioTrack initialization failed")
                release()
                return false
            }

            enableHardwareEffects()
            forceSpeakerOff()

            // Reset filter/envelopes each start
            hpPrevX = 0f
            hpPrevY = 0f
            expanderGain = 1.0f
            noiseFloor = 0.012f

            audioRecord?.startRecording()
            audioTrack?.play()

            isRunning.set(true)
            startProcessingThread()
            startSpeakerMonitor()

            Log.d(TAG, "Audio processing started")
            onStateCallback?.invoke("amplifying")
            return true
        } catch (e: Exception) {
            Log.e(TAG, "Start error: ${e.message}")
            release()
            onStateCallback?.invoke("error")
            return false
        }
    }

    private fun configureAudioRouting() {
        audioManager?.let { am ->
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            am.isSpeakerphoneOn = false

            if (isBluetoothHeadsetConnected()) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                    @Suppress("DEPRECATION")
                    am.startBluetoothSco()
                }
            }

            Log.d(TAG, "Audio routing configured: mode=IN_COMMUNICATION, speaker=OFF")
        }
    }

    fun forceSpeakerOff() {
        audioManager?.let { am ->
            repeat(3) { am.isSpeakerphoneOn = false }

            if (am.mode != AudioManager.MODE_IN_COMMUNICATION) {
                am.mode = AudioManager.MODE_IN_COMMUNICATION
                am.isSpeakerphoneOn = false
            }

            Log.d(TAG, "Speaker forced off. speakerOn=${am.isSpeakerphoneOn}")
        }
    }

    private fun startSpeakerMonitor() {
        speakerMonitorRunnable = object : Runnable {
            override fun run() {
                if (isRunning.get()) {
                    audioManager?.let { am ->
                        if (am.isSpeakerphoneOn) {
                            Log.w(TAG, "Speaker turned on unexpectedly, forcing off")
                            am.isSpeakerphoneOn = false
                        }
                    }
                    handler.postDelayed(this, 500)
                }
            }
        }
        handler.post(speakerMonitorRunnable!!)
    }

    private fun stopSpeakerMonitor() {
        speakerMonitorRunnable?.let { handler.removeCallbacks(it) }
        speakerMonitorRunnable = null
    }

    private fun enableHardwareEffects() {
        val sessionId = audioRecord?.audioSessionId ?: return

        if (AcousticEchoCanceler.isAvailable()) {
            try {
                echoCanceler = AcousticEchoCanceler.create(sessionId)
                echoCanceler?.enabled = true
                Log.d(TAG, "Hardware AEC enabled: ${echoCanceler?.enabled}")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to enable AEC: ${e.message}")
            }
        } else {
            Log.w(TAG, "Hardware AEC not available")
        }

        if (NoiseSuppressor.isAvailable()) {
            try {
                noiseSuppressor = NoiseSuppressor.create(sessionId)
                noiseSuppressor?.enabled = useHardwareNS && noiseReductionEnabled
                Log.d(TAG, "Hardware NS created. enabled=${noiseSuppressor?.enabled} (useHardwareNS=$useHardwareNS)")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to create NS: ${e.message}")
            }
        }

        if (AutomaticGainControl.isAvailable()) {
            try {
                automaticGainControl = AutomaticGainControl.create(sessionId)
                automaticGainControl?.enabled = useHardwareAGC
                Log.d(TAG, "Hardware AGC created. enabled=${automaticGainControl?.enabled} (useHardwareAGC=$useHardwareAGC)")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to create AGC: ${e.message}")
            }
        }
    }

    private fun startProcessingThread() {
        processingThread = Thread({
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO)

            val buffer = ShortArray(minBufferSizeIn / 2)

            while (isRunning.get()) {
                try {
                    val readResult = audioRecord?.read(buffer, 0, buffer.size) ?: -1
                    if (readResult <= 0) continue

                    // Level for UI (max sample)
                    var maxSample = 0
                    for (i in 0 until readResult) {
                        val a = abs(buffer[i].toInt())
                        if (a > maxSample) maxSample = a
                    }
                    onAudioLevelCallback?.invoke(maxSample / 32768f)

                    // Stereo output buffer (2 samples per mono input sample: L, R, L, R...)
                    val outputBuffer = ShortArray(readResult * 2)
                    val maxValue = (32767 * maxOutputLevel).toInt()

                    for (i in 0 until readResult) {
                        // Convert to float
                        var x = buffer[i].toFloat()

                        // High-pass (reduce rumble)
                        x = highPass(x)

                        // Soft noise reduction (expander)
                        val nrGain = if (noiseReductionEnabled) computeExpanderGain(x) else 1.0f

                        // Apply NR + per-channel gain for stereo balance
                        var yLeft = x * nrGain * leftGain
                        var yRight = x * nrGain * rightGain

                        // Safety limiter
                        yLeft = yLeft.coerceIn(-maxValue.toFloat(), maxValue.toFloat())
                        yRight = yRight.coerceIn(-maxValue.toFloat(), maxValue.toFloat())

                        // Interleaved stereo: L, R, L, R...
                        outputBuffer[i * 2] = yLeft.toInt().toShort()      // Left channel
                        outputBuffer[i * 2 + 1] = yRight.toInt().toShort() // Right channel
                    }

                    audioTrack?.write(outputBuffer, 0, outputBuffer.size)
                } catch (e: Exception) {
                    Log.e(TAG, "Processing error: ${e.message}")
                }
            }

            Log.d(TAG, "Processing thread stopped")
        }, "NativeAudioEngine-Processing")

        processingThread?.start()
    }

    private fun highPass(x: Float): Float {
        val y = x - hpPrevX + hpR * hpPrevY
        hpPrevX = x
        hpPrevY = y
        return y
    }

    /**
     * Soft downward expander:
     * - Learns a gentle noise floor
     * - Reduces only low-level noise (doesn't hard-mute like a gate)
     */
    private fun computeExpanderGain(sample: Float): Float {
        val level = (abs(sample) / 32768f).coerceAtMost(1.0f)

        // Update noise floor gently (stable)
        val alpha = if (level > noiseFloor) noiseFloorUpAlpha else noiseFloorDownAlpha
        noiseFloor = (noiseFloor * (1f - alpha)) + (level * alpha)
        noiseFloor = noiseFloor.coerceIn(0.0015f, 0.08f)

        // Threshold derived from noise floor (strength raises separation, but stays natural)
        // strength 0..1 => multiplier about 1.6 .. 4.8
        val threshold = noiseFloor * (1.6f + noiseReductionStrength * 3.2f)

        // If we're below threshold, reduce gain smoothly, never fully to zero
        val targetGain = if (level < threshold) {
            val ratio = 1.4f + noiseReductionStrength * 2.6f // 1.4 .. 4.0
            val t = (level / max(threshold, 1e-6f)).coerceIn(0f, 1f)
            // Softer curve (less robotic): t^(ratio) but clamp to minimum gain
            max(minExpanderGain, t.pow(ratio))
        } else {
            1.0f
        }

        // Smooth envelope to avoid artifacts
        val k = if (targetGain > expanderGain) expanderAttack else expanderRelease
        expanderGain += (targetGain - expanderGain) * k
        expanderGain = expanderGain.coerceIn(minExpanderGain, 1.0f)

        return expanderGain
    }

    fun stop() {
        if (!isRunning.get()) return

        onStateCallback?.invoke("stopping")
        isRunning.set(false)

        stopSpeakerMonitor()

        try {
            processingThread?.join(1000)
        } catch (_: InterruptedException) {
        }
        processingThread = null

        try {
            audioRecord?.stop()
            audioTrack?.stop()
        } catch (e: Exception) {
            Log.w(TAG, "Error stopping audio: ${e.message}")
        }

        releaseHardwareEffects()

        audioRecord?.release()
        audioTrack?.release()
        audioRecord = null
        audioTrack = null

        audioManager?.mode = AudioManager.MODE_NORMAL

        Log.d(TAG, "Audio processing stopped")
        onStateCallback?.invoke("ready")
    }

    private fun releaseHardwareEffects() {
        echoCanceler?.release()
        noiseSuppressor?.release()
        automaticGainControl?.release()
        echoCanceler = null
        noiseSuppressor = null
        automaticGainControl = null
    }

    fun release() {
        stop()
        audioManager = null
    }

    // ===== Public controls (compatible with your existing MainActivity MethodChannel) =====

    fun setGain(value: Float) {
        gain = value.coerceIn(0.0f, 5.0f)
        // When setting single gain, apply to both channels
        leftGain = gain
        rightGain = gain
        Log.d(TAG, "Gain set to $gain (L=$leftGain, R=$rightGain)")
    }

    fun setStereoGain(left: Float, right: Float) {
        leftGain = left.coerceIn(0.0f, 5.0f)
        rightGain = right.coerceIn(0.0f, 5.0f)
        gain = (leftGain + rightGain) / 2f
        Log.d(TAG, "Stereo gain set: L=$leftGain, R=$rightGain")
    }

    fun setMaxOutputLevel(value: Float) {
        maxOutputLevel = value.coerceIn(0.5f, 1.0f)
    }

    fun setEchoCancellation(enabled: Boolean) {
        echoCanceler?.enabled = enabled
        Log.d(TAG, "Echo cancellation ${if (enabled) "enabled" else "disabled"}")
    }

    /**
     * Called by Flutter as "setNoiseSuppression(enabled)".
     * We treat this as "enable/disable noise reduction".
     */
    fun setNoiseSuppression(enabled: Boolean) {
        noiseReductionEnabled = enabled
        // Keep hardware NS off by default, but if you ever enable it:
        noiseSuppressor?.enabled = enabled && useHardwareNS
        Log.d(TAG, "Noise reduction ${if (enabled) "enabled" else "disabled"} (hardwareNS=$useHardwareNS)")
    }

    /**
     * Called by Flutter as "setNoiseGateStrength(strength)".
     * We map it to the new "noiseReductionStrength" (0..1).
     *
     * Tip: Start around 0.2 - 0.4 for natural voice.
     */
    fun setNoiseGateStrength(strength: Float) {
        noiseReductionStrength = strength.coerceIn(0f, 1f)
        Log.d(TAG, "Noise reduction strength set to $noiseReductionStrength")
    }

    // Optional (not called from Flutter right now). Keep if you want to experiment later.
    fun setUseHardwareNoiseSuppressor(enabled: Boolean) {
        useHardwareNS = enabled
        noiseSuppressor?.enabled = enabled && noiseReductionEnabled
    }

    fun setUseHardwareAgc(enabled: Boolean) {
        useHardwareAGC = enabled
        automaticGainControl?.enabled = enabled
    }

    // ===== Headphone checks =====

    fun isWiredHeadsetConnected(): Boolean {
        audioManager?.let { am ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                for (device in devices) {
                    if (device.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        device.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        device.type == AudioDeviceInfo.TYPE_USB_HEADSET
                    ) return true
                }
            } else {
                @Suppress("DEPRECATION")
                return am.isWiredHeadsetOn
            }
        }
        return false
    }

    fun isBluetoothHeadsetConnected(): Boolean {
        audioManager?.let { am ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                for (device in devices) {
                    if (device.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                        device.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO
                    ) return true
                }
            }
        }
        return false
    }

    fun isHeadphoneConnected(): Boolean {
        return isWiredHeadsetConnected() || isBluetoothHeadsetConnected()
    }

    fun isAecAvailable(): Boolean = AcousticEchoCanceler.isAvailable()
    fun isNsAvailable(): Boolean = NoiseSuppressor.isAvailable()
    fun isRunning(): Boolean = isRunning.get()

    fun setOnAudioLevelCallback(callback: (Float) -> Unit) {
        onAudioLevelCallback = callback
    }

    fun setOnStateCallback(callback: (String) -> Unit) {
        onStateCallback = callback
    }
}
