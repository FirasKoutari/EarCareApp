#include "drc_processor.h"
#include <cmath>
#include <algorithm>

DRCProcessor::DRCProcessor(int32_t sampleRate)
    : sampleRate_(sampleRate) {
    updateTimeConstants();
}

void DRCProcessor::process(float* samples, int32_t numSamples) {
    if (!enabled_) return;

    for (int32_t i = 0; i < numSamples; ++i) {
        float sample = samples[i];

        // Calculate absolute value (envelope)
        float absValue = std::fabs(sample);

        // Smooth envelope with attack/release time constants
        if (absValue > envelope_) {
            // Fast attack
            envelope_ = attackCoeff_ * absValue + (1.0f - attackCoeff_) * envelope_;
        } else {
            // Slow release
            envelope_ = releaseCoeff_ * absValue + (1.0f - releaseCoeff_) * envelope_;
        }

        // Calculate gain reduction based on threshold and ratio
        gainReduction_ = calculateGainReduction(envelope_);

        // Apply hard limiter at extreme peaks
        if (std::fabs(sample) > LIMITER_THRESHOLD) {
            sample = applyHardLimiter(sample);
        } else {
            sample *= gainReduction_;
        }

        samples[i] = sample;
    }
}

void DRCProcessor::resetState() {
    envelope_ = 0.0f;
    gainReduction_ = 1.0f;
}

void DRCProcessor::setAttackMs(float ms) {
    attackMs_ = ms;
    updateTimeConstants();
}

void DRCProcessor::setReleaseMs(float ms) {
    releaseMs_ = ms;
    updateTimeConstants();
}

void DRCProcessor::updateTimeConstants() {
    // Convert milliseconds to filter coefficients
    // coeff = exp(-1 / (timeMs * sampleRate / 1000))
    float attackSamples = attackMs_ * sampleRate_ / 1000.0f;
    float releaseSamples = releaseMs_ * sampleRate_ / 1000.0f;

    attackCoeff_ = std::exp(-1.0f / attackSamples);
    releaseCoeff_ = std::exp(-1.0f / releaseSamples);
}

float DRCProcessor::calculateGainReduction(float level) {
    if (level <= threshold_.load()) {
        // Below threshold: no compression
        return 1.0f;
    }

    // Above threshold: apply compression
    float ratio = ratio_.load();
    
    // Gain reduction in dB
    // output = input / ratio^((input - threshold) / threshold)
    float excessDb = 20.0f * std::log10(level / threshold_.load());
    float gainReductionDb = -excessDb * (1.0f - 1.0f / ratio);

    // Convert back to linear
    return std::pow(10.0f, gainReductionDb / 20.0f);
}

float DRCProcessor::applyHardLimiter(float sample) {
    // Hard clipping at limiter threshold
    return std::clamp(sample, -LIMITER_THRESHOLD, LIMITER_THRESHOLD);
}
