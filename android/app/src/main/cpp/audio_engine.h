#ifndef EAR_APP_AUDIO_ENGINE_H
#define EAR_APP_AUDIO_ENGINE_H

#include <oboe/Oboe.h>
#include <memory>
#include <atomic>
#include <array>
#include <thread>
#include <vector>

class DRCProcessor;
class FeedbackCancellation;
class GraphicEqualizer;
class NoiseSuppressor;

/**
 * Low-latency audio engine using Google's Oboe library.
 * Handles real-time audio I/O with sub-20ms round-trip latency.
 * Features:
 * - Dynamic Range Compression (DRC) for safe amplification
 * - Acoustic Feedback Cancellation via frequency shifting
 * - Direct audio buffer manipulation (bypass GC pauses)
 */
class AudioEngine : public oboe::AudioStreamCallback {
public:
    AudioEngine();
    ~AudioEngine();

    /**
     * Initialize the audio engine with optimal settings.
     * Must be called before start().
     */
    bool initialize();

    /**
     * Start audio I/O (microphone input → processing → speaker output).
     */
    bool start();

    /**
     * Stop audio I/O.
     */
    void stop();

    /**
     * Set overall amplification gain (1.0 = unity, 2.0 = 2x louder).
     */
    void setGain(float gain);

    /**
     * Enable/disable Dynamic Range Compression.
     */
    void setDRCEnabled(bool enabled);

    /**
     * Set DRC threshold (above which compression applies).
     * Range: 0.0 - 1.0
     */
    void setDRCThreshold(float threshold);

    /**
     * Set DRC ratio (compression strength).
     * Range: 1.0 (no compression) to 16.0 (extreme)
     */
    void setDRCRatio(float ratio);

    /**
     * Enable/disable acoustic feedback cancellation.
     */
    void setFeedbackCancellationEnabled(bool enabled);

    /**
     * Enable/disable noise gate for background noise suppression.
     */
    void setNoiseGateEnabled(bool enabled);

    /**
     * Set noise gate threshold (0.0 to 0.1, default 0.01 = -40dB).
     */
    void setNoiseGateThreshold(float threshold);

    /**
     * Get current RMS audio level for visualization.
     * Range: 0.0 - 1.0
     */
    float getAudioLevel() const;

    /**
     * Get current round-trip latency in milliseconds.
     */
    float getLatencyMs() const;

    /**
     * Get estimated processing time per callback in milliseconds.
     */
    float getProcessingTimeMs() const;

    /**
     * Set equalizer gain for a specific band (0-4).
     * Band 0: 60Hz (bass)
     * Band 1: 250Hz (low-mid)
     * Band 2: 1kHz (mid)
     * Band 3: 4kHz (high-mid)
     * Band 4: 8kHz (treble)
     * @param bandIndex 0-4
     * @param gainDb Boost/cut -12 to +12dB
     */
    void setEqualizerBandGain(int32_t bandIndex, float gainDb);

    /**
     * Set independent left/right channel gains.
     * @param leftGain Left channel amplification (1.0 = unity)
     * @param rightGain Right channel amplification (1.0 = unity)
     */
    void setStereoGain(float leftGain, float rightGain);

    /** Enable/disable equalizer processing (bypass when false). */
    void setEqualizerEnabled(bool enabled) { equalizerEnabled_.store(enabled); }

    /**
     * Get left channel gain.
     */
    float getLeftGain() const;

    /**
     * Get right channel gain.
     */
    float getRightGain() const;

    /**
     * Toggle routing profile: true = VoiceCommunication (speech path), false = Media.
     * Will reconfigure streams; if running, restarts with new routing.
     */
    void setUseVoiceCommunication(bool enabled);

    /** Get total input underrun count (for diagnostics/UI). */
    int64_t getUnderrunCount() const { return underrunCount_.load(); }

    // AudioStreamCallback interface
    oboe::DataCallbackResult onAudioReady(
        oboe::AudioStream* oboeStream,
        void* audioData,
        int32_t numFrames) override;

    void onErrorAfterClose(oboe::AudioStream*, oboe::Result) override {}
    void onErrorBeforeClose(oboe::AudioStream*, oboe::Result) override {}

private:
    // Full Duplex: separate INPUT and OUTPUT streams
    std::shared_ptr<oboe::AudioStream> inputStream_;
    std::shared_ptr<oboe::AudioStream> outputStream_;

    // Audio processors
    std::unique_ptr<DRCProcessor> drcProcessor_;
    std::unique_ptr<FeedbackCancellation> feedbackCancellation_;
    std::unique_ptr<NoiseSuppressor> noiseSuppressor_;

    // Processing parameters
    std::atomic<float> gain_{1.5f};
    std::atomic<bool> drcEnabled_{true};
    std::atomic<bool> feedbackCancellationEnabled_{true};
    std::atomic<bool> noiseSuppressionEnabled_{true};
    std::atomic<float> noiseSuppressionStrength_{0.75f};
    
    // Stereo channel gains
    std::atomic<float> leftGain_{1.5f};
    std::atomic<float> rightGain_{1.5f};

    // Equalizer for hearing loss compensation
    std::unique_ptr<GraphicEqualizer> equalizerLeft_;
    std::unique_ptr<GraphicEqualizer> equalizerRight_;
    std::atomic<bool> equalizerEnabled_{false};

    // Metrics
    std::atomic<float> audioLevel_{0.0f};
    std::atomic<float> latencyMs_{0.0f};
    std::atomic<float> processingTimeMs_{0.0f};

    // Audio I/O circular buffers for latency measurement
    static constexpr int32_t LATENCY_BUFFER_SIZE = 48000; // 1 second at 48kHz
    std::array<float, LATENCY_BUFFER_SIZE> inputBuffer_;
    std::array<float, LATENCY_BUFFER_SIZE> outputBuffer_;
    int32_t bufferWriteIndex_ = 0;

    // Mic ring buffer (SPSC) for safe cross-thread transfer
    std::vector<float> micRingBuffer_;
    int32_t ringCapacity_ = 48000; // 1s mono at 48kHz
    std::atomic<int32_t> rbWriteIndex_{0};
    std::atomic<int32_t> rbReadIndex_{0};
    std::atomic<int64_t> underrunCount_{0};

    // Underrun smoothing state
    float lastLeftSample_ = 0.0f;
    float lastRightSample_ = 0.0f;

    // Routing mode
    std::atomic<bool> useVoiceComm_{true};

    // Input capture thread
    std::thread inputThread_;
    std::atomic<bool> inputThreadRunning_{false};

    // Internal methods
    float calculateRMSLevel(const float* samples, int32_t numSamples);
    bool configureInputOutputStream();
    void startInputThread();
    void stopInputThread();
    int32_t ringAvailableToRead() const;
    int32_t ringAvailableToWrite() const;
    void ringWrite(const float* data, int32_t frames);
    int32_t ringRead(float* out, int32_t maxFrames);
};

#endif // EAR_APP_AUDIO_ENGINE_H
