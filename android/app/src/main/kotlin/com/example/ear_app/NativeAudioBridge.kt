package com.example.ear_app

/**
 * JNI bridge to native C++ audio engine (Oboe-based).
 * Provides low-latency audio I/O with sub-20ms round-trip latency.
 */
object NativeAudioBridge {
    init {
        System.loadLibrary("ear_audio_engine")
    }

    /**
     * Initialize the native audio engine.
     * Must be called before start().
     */
    external fun initialize(): Boolean

    /**
     * Start audio I/O (microphone → processing → speaker).
     */
    external fun start(): Boolean

    /**
     * Stop audio I/O and release resources.
     */
    external fun stop()

    /**
     * Set overall amplification gain.
     * @param gain Linear gain value (1.0 = no change, 2.0 = 2x louder)
     */
    external fun setGain(gain: Float)

    /**
     * Enable/disable Dynamic Range Compression.
     */
    external fun setDRCEnabled(enabled: Boolean)

    /**
     * Set DRC compression threshold (0.0 - 1.0).
     */
    external fun setDRCThreshold(threshold: Float)

    /**
     * Set DRC compression ratio (1.0 - 16.0).
     * 1.0 = no compression, 4.0 = 4:1, 16.0 = hard limiter
     */
    external fun setDRCRatio(ratio: Float)

    /**
     * Enable/disable acoustic feedback cancellation (frequency shifting).
     */
    external fun setFeedbackCancellationEnabled(enabled: Boolean)

    /**
     * Enable/disable noise gate for background noise suppression.
     */
    external fun setNoiseGateEnabled(enabled: Boolean)

    /**
     * Set noise gate threshold (0.0 - 0.1, default 0.01 = -40dB).
     */
    external fun setNoiseGateThreshold(threshold: Float)

    /**
     * Get current RMS audio level (0.0 - 1.0) for visualization.
     */
    external fun getAudioLevel(): Float

    /**
     * Get estimated round-trip latency in milliseconds.
     */
    external fun getLatencyMs(): Float

    /**
     * Get processing time per audio callback in milliseconds.
     */
    external fun getProcessingTimeMs(): Float

    /** Enable/disable equalizer processing (bypass when false). */
    external fun setEqualizerEnabled(enabled: Boolean)

    /**
     * Set equalizer gain for a specific band.
     * @param bandIndex 0=60Hz, 1=250Hz, 2=1kHz, 3=4kHz, 4=8kHz
     * @param gainDb Boost/cut -12 to +12 dB
     */
    external fun setEqualizerBandGain(bandIndex: Int, gainDb: Float)

    /**
     * Set independent left/right channel gains.
     */
    external fun setStereoGain(leftGain: Float, rightGain: Float)

    /**
     * Get left channel gain.
     */
    external fun getLeftGain(): Float

    /**
     * Get right channel gain.
     */
    external fun getRightGain(): Float

    /**
     * Toggle routing profile. When true, uses VOICE_COMMUNICATION (speech path);
     * when false, uses MEDIA (music path). Engine will reconfigure/restart.
     */
    external fun setUseVoiceCommunication(enabled: Boolean)

    /** Get total input underrun count for diagnostics/UI. */
    external fun getUnderrunCount(): Long
}
