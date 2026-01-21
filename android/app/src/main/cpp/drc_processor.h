#ifndef EAR_APP_DRC_PROCESSOR_H
#define EAR_APP_DRC_PROCESSOR_H

#include <atomic>
#include <cmath>

/**
 * Dynamic Range Compression (DRC) with integrated limiter.
 * Makes quiet sounds louder (whispers) while protecting against loud sounds.
 * 
 * Key stages:
 * 1. Fast attack (~5ms) catches sudden loud noises
 * 2. Gentle compression on mid-range (speech)
 * 3. Hard limiting at peak (prevents clipping & hearing damage)
 */
class DRCProcessor {
public:
    DRCProcessor(int32_t sampleRate = 48000);

    /**
     * Process audio samples with dynamic range compression.
     */
    void process(float* samples, int32_t numSamples);

    /**
     * Enable/disable DRC.
     */
    void setEnabled(bool enabled) { enabled_ = enabled; }

    /**
     * Set compression threshold (signals above this are compressed).
     * Range: 0.0 - 1.0 (where 1.0 = max float value)
     * Typical: 0.3 (compress audio above 30% of max)
     */
    void setThreshold(float threshold) { threshold_ = threshold; }

    /**
     * Set compression ratio.
     * Range: 1.0 (no compression) to 16.0 (extreme)
     * - 1.0: No compression
     * - 4.0: For every 4dB increase in input, output increases 1dB
     * - 16.0: Hard limiter
     */
    void setRatio(float ratio) { ratio_ = ratio; }

    /**
     * Set attack time (how fast compressor responds to transients).
     * In milliseconds. Typical: 5-50ms
     * Lower = faster response to loud noises
     */
    void setAttackMs(float ms);

    /**
     * Set release time (how long compressor stays active after input drops).
     * In milliseconds. Typical: 100-500ms
     */
    void setReleaseMs(float ms);

    /** Reset envelope and gain state to avoid artifacts after restart. */
    void resetState();

private:
    bool enabled_ = true;
    int32_t sampleRate_;

    // DRC parameters
    std::atomic<float> threshold_{0.2f};    // 20% of max (lower to catch more)
    std::atomic<float> ratio_{6.0f};        // 6:1 compression (stronger)
    float attackMs_ = 10.0f;
    float releaseMs_ = 100.0f;

    // Time constants (calculated from attack/release)
    float attackCoeff_ = 0.0f;
    float releaseCoeff_ = 0.0f;

    // Peak detector state (envelope follower)
    float envelope_ = 0.0f;
    float gainReduction_ = 1.0f;

    // Hard limiter threshold (absolute peak protection)
    static constexpr float LIMITER_THRESHOLD = 0.95f;

    // Internal methods
    void updateTimeConstants();
    float calculateGainReduction(float level);
    float applyHardLimiter(float sample);
};

#endif // EAR_APP_DRC_PROCESSOR_H
