#include "feedback_cancellation.h"
#include <cmath>
#include <algorithm>

// Hilbert transform coefficients for 65-tap filter at fs=48000Hz
// These approximate a 90-degree phase shift across the audio spectrum
static constexpr std::array<float, 65> HILBERT_COEFFICIENTS = {
    0.0f, -0.0001f, -0.0001f, -0.0002f, -0.0002f, -0.0003f, -0.0003f, -0.0004f,
    -0.0005f, -0.0006f, -0.0007f, -0.0008f, -0.0009f, -0.0011f, -0.0013f, -0.0015f,
    -0.0017f, -0.0020f, -0.0023f, -0.0027f, -0.0031f, -0.0036f, -0.0041f, -0.0048f,
    -0.0055f, -0.0064f, -0.0074f, -0.0087f, -0.0101f, -0.0119f, -0.0139f, -0.0165f,
    -0.0196f, -0.0234f, -0.0281f, -0.0341f, -0.0419f, -0.0524f, -0.0667f, -0.0866f,
    -0.1154f, -0.1644f, -0.2562f, -0.4518f, -1.0f, 0.0f, 1.0f, 0.4518f,
    0.2562f, 0.1644f, 0.1154f, 0.0866f, 0.0667f, 0.0524f, 0.0419f, 0.0341f,
    0.0281f, 0.0234f, 0.0196f, 0.0165f, 0.0139f, 0.0119f, 0.0101f, 0.0087f,
    0.0074f
};

FeedbackCancellation::FeedbackCancellation(int32_t sampleRate)
    : sampleRate_(sampleRate) {
    initializeHilbertFilter();
    updatePhaseIncrement();
}

void FeedbackCancellation::processFeedbackCancellation(
    float* samples,
    int32_t numSamples) {

    if (!enabled_) return;

    for (int32_t i = 0; i < numSamples; ++i) {
        float sample = samples[i];

        // Method 1: Frequency shifting via complex exponential
        // Generate sine/cosine for frequency shift
        float sine = std::sin(phase_);
        float cosine = std::cos(phase_);

        // Get Hilbert transform (90-degree phase shift)
        float hilbertOut = getHilbertTransform(sample);

        // Apply frequency shift:
        // shifted = (sample * cos(wt) - hilbert * sin(wt))
        float shifted = sample * cosine - hilbertOut * sine;

        // Update phase for next sample
        phase_ += phaseIncrement_;
        if (phase_ > 2.0f * M_PI) {
            phase_ -= 2.0f * M_PI;
        }

        // Method 2: Backup adaptive notch filter for residual feedback
        // This helps suppress remaining feedback at specific frequencies
        shifted = applyAdaptiveNotch(shifted);

        samples[i] = shifted;
    }
}

void FeedbackCancellation::setFrequencyShiftHz(float hz) {
    frequencyShiftHz_ = std::clamp(hz, 1.0f, 20.0f);
    updatePhaseIncrement();
}

void FeedbackCancellation::resetState() {
    std::fill(hilbertBuffer_.begin(), hilbertBuffer_.end(), 0.0f);
    hilbertIndex_ = 0;
    notchBufferX1_ = 0.0f;
    notchBufferX2_ = 0.0f;
    phase_ = 0.0f;
    updatePhaseIncrement();
}

void FeedbackCancellation::initializeHilbertFilter() {
    hilbertCoeffs_ = HILBERT_COEFFICIENTS;
    std::fill(hilbertBuffer_.begin(), hilbertBuffer_.end(), 0.0f);
}

void FeedbackCancellation::updatePhaseIncrement() {
    // phaseIncrement = 2π * freqHz / sampleRate
    phaseIncrement_ = 2.0f * M_PI * frequencyShiftHz_.load() / sampleRate_;
}

float FeedbackCancellation::getHilbertTransform(float sample) {
    // Circular buffer implementation of Hilbert filter
    hilbertBuffer_[hilbertIndex_] = sample;
    
    float output = 0.0f;
    for (int32_t i = 0; i < HILBERT_ORDER; ++i) {
        int32_t idx = (hilbertIndex_ - i + HILBERT_ORDER) % HILBERT_ORDER;
        output += hilbertBuffer_[idx] * hilbertCoeffs_[i];
    }

    hilbertIndex_ = (hilbertIndex_ + 1) % HILBERT_ORDER;
    return output;
}

float FeedbackCancellation::applyAdaptiveNotch(float sample) {
    // Second-order notch filter to suppress feedback at ~3kHz
    // Transfer function: H(z) = (1 - 2*cos(w0)*z^-1 + z^-2) / 
    //                          (a - 2*a*cos(w0)*z^-1 + a*z^-2)
    // where w0 = 2π * notchFreq / sampleRate
    // and a = (1 - tan(w0/2Q)) / (1 + tan(w0/2Q))

    float w0 = 2.0f * M_PI * NOTCH_FREQ_HZ / sampleRate_;
    float alpha = (1.0f - std::tan(w0 / (2.0f * NOTCH_Q))) /
                  (1.0f + std::tan(w0 / (2.0f * NOTCH_Q)));
    float b0 = 1.0f;
    float b1 = -2.0f * std::cos(w0);
    float b2 = 1.0f;
    float a0 = alpha;
    float a1 = -2.0f * alpha * std::cos(w0);
    float a2 = alpha;

    // Normalize
    b0 /= a0;
    b1 /= a0;
    b2 /= a0;
    a1 /= a0;
    a2 /= a0;

    // Direct Form II
    float output = b0 * sample + notchBufferX1_;
    notchBufferX1_ = b1 * sample - a1 * output + notchBufferX2_;
    notchBufferX2_ = b2 * sample - a2 * output;

    return output;
}
