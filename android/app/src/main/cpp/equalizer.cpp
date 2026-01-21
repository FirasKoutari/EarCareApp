#include "equalizer.h"
#include <cmath>
#include <algorithm>

#ifndef M_PI
static constexpr float M_PI = 3.14159265358979323846f;
#endif

EqualizerBand::EqualizerBand(float centerFreqHz, int32_t sampleRate)
    : centerFreqHz_(centerFreqHz), sampleRate_(sampleRate) {
    updateCoefficients();
}

float EqualizerBand::process(float sample) {
    // Direct Form II biquad filter
    float w = sample - a1_ * y1_ - a2_ * y2_;
    float output = coeffs_.b0 * w + coeffs_.b1 * x1_ + coeffs_.b2 * x2_;

    // Update state
    x2_ = x1_;
    x1_ = w;
    y2_ = y1_;
    y1_ = output;

    return output;
}

void EqualizerBand::resetState() {
    x1_ = 0.0f;
    x2_ = 0.0f;
    y1_ = 0.0f;
    y2_ = 0.0f;
}

void EqualizerBand::setGainDb(float gainDb) {
    gainDb_ = std::clamp(gainDb, -12.0f, 12.0f);
    updateCoefficients();
}

void EqualizerBand::updateCoefficients() {
    if (std::abs(centerFreqHz_ - 60.0f) < 1.0f) {
        // Low-shelf for bass band
        designLowShelfFilter(gainDb_);
    } else if (std::abs(centerFreqHz_ - 8000.0f) < 100.0f) {
        // High-shelf for treble band
        designHighShelfFilter(gainDb_);
    } else {
        // Peaking filter for mid bands
        designPeakingFilter(gainDb_);
    }
}

void EqualizerBand::designPeakingFilter(float gainDb) {
    // Peaking EQ filter
    float A = std::pow(10.0f, gainDb / 40.0f);
    float w0 = 2.0f * M_PI * centerFreqHz_ / sampleRate_;
    float alpha = std::sin(w0) / (2.0f * Q_);

    float b0 = 1.0f + alpha * A;
    float b1 = -2.0f * std::cos(w0);
    float b2 = 1.0f - alpha * A;
    float a0 = 1.0f + alpha / A;
    float a1 = -2.0f * std::cos(w0);
    float a2 = 1.0f - alpha / A;

    // Normalize by a0
    coeffs_.b0 = b0 / a0;
    coeffs_.b1 = b1 / a0;
    coeffs_.b2 = b2 / a0;
    a1_ = a1 / a0;
    a2_ = a2 / a0;
}

void EqualizerBand::designLowShelfFilter(float gainDb) {
    // Low-shelf filter (for bass)
    float A = std::pow(10.0f, gainDb / 40.0f);
    float w0 = 2.0f * M_PI * centerFreqHz_ / sampleRate_;
    float cosw = std::cos(w0);
    float sinw = std::sin(w0);
    float alpha = sinw / (2.0f * Q_);

    float b0 = A * ((A + 1.0f) - (A - 1.0f) * cosw + 2.0f * std::sqrt(A) * alpha);
    float b1 = 2.0f * A * ((A - 1.0f) - (A + 1.0f) * cosw);
    float b2 = A * ((A + 1.0f) - (A - 1.0f) * cosw - 2.0f * std::sqrt(A) * alpha);
    float a0 = (A + 1.0f) + (A - 1.0f) * cosw + 2.0f * std::sqrt(A) * alpha;
    float a1 = -2.0f * ((A - 1.0f) + (A + 1.0f) * cosw);
    float a2 = (A + 1.0f) + (A - 1.0f) * cosw - 2.0f * std::sqrt(A) * alpha;

    // Normalize
    coeffs_.b0 = b0 / a0;
    coeffs_.b1 = b1 / a0;
    coeffs_.b2 = b2 / a0;
    a1_ = a1 / a0;
    a2_ = a2 / a0;
}

void EqualizerBand::designHighShelfFilter(float gainDb) {
    // High-shelf filter (for treble)
    float A = std::pow(10.0f, gainDb / 40.0f);
    float w0 = 2.0f * M_PI * centerFreqHz_ / sampleRate_;
    float cosw = std::cos(w0);
    float sinw = std::sin(w0);
    float alpha = sinw / (2.0f * Q_);

    float b0 = A * ((A + 1.0f) + (A - 1.0f) * cosw + 2.0f * std::sqrt(A) * alpha);
    float b1 = -2.0f * A * ((A - 1.0f) + (A + 1.0f) * cosw);
    float b2 = A * ((A + 1.0f) + (A - 1.0f) * cosw - 2.0f * std::sqrt(A) * alpha);
    float a0 = (A + 1.0f) - (A - 1.0f) * cosw + 2.0f * std::sqrt(A) * alpha;
    float a1 = 2.0f * ((A - 1.0f) - (A + 1.0f) * cosw);
    float a2 = (A + 1.0f) - (A - 1.0f) * cosw - 2.0f * std::sqrt(A) * alpha;

    // Normalize
    coeffs_.b0 = b0 / a0;
    coeffs_.b1 = b1 / a0;
    coeffs_.b2 = b2 / a0;
    a1_ = a1 / a0;
    a2_ = a2 / a0;
}

// GraphicEqualizer implementation

GraphicEqualizer::GraphicEqualizer(int32_t sampleRate)
    : sampleRate_(sampleRate),
      bands_{
          EqualizerBand(BAND_FREQUENCIES[0], sampleRate),
          EqualizerBand(BAND_FREQUENCIES[1], sampleRate),
          EqualizerBand(BAND_FREQUENCIES[2], sampleRate),
          EqualizerBand(BAND_FREQUENCIES[3], sampleRate),
          EqualizerBand(BAND_FREQUENCIES[4], sampleRate),
      } {}

float GraphicEqualizer::process(float sample) {
    // Apply all 5 bands in series
    float output = sample;
    for (auto& band : bands_) {
        output = band.process(output);
    }
    return output;
}

void GraphicEqualizer::setBandGain(int32_t bandIndex, float gainDb) {
    if (bandIndex >= 0 && bandIndex < 5) {
        bands_[bandIndex].setGainDb(gainDb);
    }
}

float GraphicEqualizer::getBandGain(int32_t bandIndex) const {
    if (bandIndex >= 0 && bandIndex < 5) {
        return bands_[bandIndex].getGainDb();
    }
    return 0.0f;
}

float GraphicEqualizer::getBandFrequency(int32_t bandIndex) const {
    if (bandIndex >= 0 && bandIndex < 5) {
        return BAND_FREQUENCIES[bandIndex];
    }
    return 0.0f;
}

void GraphicEqualizer::reset() {
    for (auto& band : bands_) {
        band.setGainDb(0.0f);
    }
}

void GraphicEqualizer::resetState() {
    for (auto& band : bands_) {
        band.resetState();
    }
}

void GraphicEqualizer::applyHearingLossProfile(float severity) {
    severity = std::clamp(severity, 0.0f, 1.0f);

    // Typical age-related hearing loss profile:
    // - Minimal loss at 60Hz and 250Hz
    // - Increasing loss at 1kHz
    // - Maximum loss at 4-8kHz (start of presbycusis)
    
    setBandGain(0, 0.0f * severity);           // 60Hz: No boost
    setBandGain(1, 1.0f * severity);           // 250Hz: Slight boost
    setBandGain(2, 2.0f * severity);           // 1kHz: Moderate boost
    setBandGain(3, 6.0f * severity);           // 4kHz: Significant boost (consonant clarity)
    setBandGain(4, 8.0f * severity);           // 8kHz: Maximum boost (high-frequency detail)
}
