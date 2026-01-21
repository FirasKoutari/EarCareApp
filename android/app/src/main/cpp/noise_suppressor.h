#ifndef EAR_APP_NOISE_SUPPRESSOR_H
#define EAR_APP_NOISE_SUPPRESSOR_H

#include <array>
#include <cmath>
#include <algorithm>
#include <atomic>

/**
 * Advanced Noise Suppressor inspired by Discord's approach.
 * 
 * Uses spectral subtraction with adaptive noise estimation and voice activity detection.
 * This provides smooth, natural noise reduction without cutting speech.
 * 
 * Features:
 * - Adaptive noise floor estimation
 * - Voice Activity Detection (VAD)
 * - Spectral smoothing for artifact-free processing
 * - Frequency-weighted suppression (protects voice frequencies)
 */
class NoiseSuppressor {
public:
    NoiseSuppressor(int32_t sampleRate = 48000);
    
    /**
     * Process audio samples with advanced noise suppression.
     * @param samples Input/output buffer
     * @param numSamples Number of samples to process
     */
    void process(float* samples, int32_t numSamples);
    
    /**
     * Enable/disable noise suppression.
     */
    void setEnabled(bool enabled) { enabled_ = enabled; }
    
    /**
     * Set suppression strength (0.0 = none, 1.0 = maximum).
     * Default: 0.5 for balanced noise reduction
     */
    void setStrength(float strength) {
        strength_ = std::clamp(strength, 0.0f, 1.0f);
    }
    
    /**
     * Reset internal state.
     */
    void resetState();
    
private:
    bool enabled_ = true;
    int32_t sampleRate_;
    std::atomic<float> strength_{0.75f};
    
    // Frame-based processing (like Discord uses 10ms frames)
    static constexpr int32_t FRAME_SIZE = 480;  // 10ms at 48kHz
    std::array<float, FRAME_SIZE> frameBuffer_;
    int32_t frameIndex_ = 0;
    
    // Noise estimation using exponential moving average
    static constexpr int32_t NUM_BANDS = 32;  // Frequency bands for analysis
    std::array<float, NUM_BANDS> noiseFloor_;
    std::array<float, NUM_BANDS> signalEnergy_;
    
    // Voice Activity Detection state
    float speechProbability_ = 0.0f;
    float rmsHistory_[8] = {0};  // Recent RMS values
    int historyIndex_ = 0;
    
    // Smoothing parameters
    static constexpr float NOISE_FLOOR_ALPHA = 0.98f;    // Slow noise adaptation
    static constexpr float SIGNAL_ALPHA = 0.3f;          // Fast signal tracking
    static constexpr float VAD_THRESHOLD = 0.02f;        // Voice detection threshold
    static constexpr float MIN_SUPPRESSION = 0.05f;      // Can suppress up to -26dB
    
    // Processing methods
    void processFrame();
    void estimateNoiseFloor(const float* frame);
    float detectVoiceActivity(const float* frame);
    void applySpectralSubtraction(float* frame);
    float computeRMS(const float* samples, int32_t count);
    void analyzeSpectrum(const float* frame, float* bandEnergy);
    float getSuppressionGain(float signalLevel, float noiseLevel, float voiceProbability);
};

#endif // EAR_APP_NOISE_SUPPRESSOR_H
