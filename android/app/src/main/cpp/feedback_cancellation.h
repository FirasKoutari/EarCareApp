#ifndef EAR_APP_FEEDBACK_CANCELLATION_H
#define EAR_APP_FEEDBACK_CANCELLATION_H

#include <atomic>
#include <array>
#include <cmath>
#include <complex>

/**
 * Acoustic Feedback Cancellation using frequency shifting.
 * 
 * Problem: Microphone input → Amplification → Speaker → Microphone again
 *          This creates a feedback loop and high-pitched screeching.
 * 
 * Solution: Shift the output frequency by ~5Hz to break the acoustic path.
 *          Human ear doesn't notice a 5Hz shift, but the feedback is eliminated.
 * 
 * Implementation: Use Hilbert transform to generate analytic signal,
 *                 then apply complex exponential frequency shift.
 */
class FeedbackCancellation {
public:
    FeedbackCancellation(int32_t sampleRate = 48000);

    /**
     * Process output samples with frequency shifting to cancel feedback.
     * Typically applied to speaker output after DRC.
     */
    void processFeedbackCancellation(float* samples, int32_t numSamples);

    /**
     * Enable/disable feedback cancellation.
     */
    void setEnabled(bool enabled) { 
        enabled_ = enabled; 
        // Reset state when toggling to avoid phase discontinuities
        if (enabled) {
            resetState();
        }
    }

    /**
     * Set frequency shift amount in Hz.
     * Typical: 5Hz (imperceptible to human ear)
     * Range: 1-20Hz
     */
    void setFrequencyShiftHz(float hz);

    /** Reset internal buffers and phase to avoid artifacts on restart. */
    void resetState();

    /**
     * Get current frequency shift in Hz.
     */
    float getFrequencyShiftHz() const { return frequencyShiftHz_; }

private:
    bool enabled_ = true;
    int32_t sampleRate_;
    std::atomic<float> frequencyShiftHz_{8.0f};

    // Phase accumulator for frequency shift oscillator
    float phase_ = 0.0f;
    float phaseIncrement_ = 0.0f;

    // Hilbert transform filter coefficients (for analytic signal generation)
    // Using a 65-tap Hilbert transformer
    static constexpr int32_t HILBERT_ORDER = 65;
    std::array<float, HILBERT_ORDER> hilbertCoeffs_;
    std::array<float, HILBERT_ORDER> hilbertBuffer_;
    int32_t hilbertIndex_ = 0;

    // Notch filter to suppress specific feedback frequency if detected
    // Backup method: adaptive notch filter at ~3kHz (typical feedback frequency)
    float notchBufferX1_ = 0.0f;
    float notchBufferX2_ = 0.0f;
    float notchBufferY1_ = 0.0f;
    float notchBufferY2_ = 0.0f;
    static constexpr float NOTCH_FREQ_HZ = 3000.0f; // Typical feedback freq
    static constexpr float NOTCH_Q = 15.0f;         // Stronger notch (was 10)

    // Internal methods
    void initializeHilbertFilter();
    void updatePhaseIncrement();
    float getHilbertTransform(float sample);
    float applyAdaptiveNotch(float sample);
};

#endif // EAR_APP_FEEDBACK_CANCELLATION_H
