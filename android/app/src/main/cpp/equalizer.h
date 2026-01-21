#ifndef EAR_APP_EQUALIZER_H
#define EAR_APP_EQUALIZER_H

#include <array>
#include <atomic>
#include <cmath>

/**
 * 5-Band Graphic Equalizer using biquad filters.
 * 
 * Designed for hearing aid users:
 * - 60Hz (Bass): Low rumble control
 * - 250Hz (Low-mid): Voice clarity for men
 * - 1kHz (Mid): Speech intelligibility
 * - 4kHz (High-mid): Consonant clarity
 * - 8kHz (Treble): High-frequency detail
 * 
 * Most hearing loss starts at 4kHz-8kHz (high frequencies),
 * so users need independent control of these bands.
 */
class EqualizerBand {
public:
    /**
     * Biquad filter coefficients.
     * Implements: H(z) = (b0 + b1*z^-1 + b2*z^-2) / (a0 + a1*z^-1 + a2*z^-2)
     */
    struct BiquadCoefficients {
        float b0, b1, b2;  // Numerator coefficients
        float a1, a2;      // Denominator coefficients (a0=1.0)
    };

    EqualizerBand(float centerFreqHz, int32_t sampleRate);

    /**
     * Process a single sample through the biquad filter.
     */
    float process(float sample);

    /**
     * Set gain for this band in dB.
     * @param gainDb Boost (+) or cut (-) in decibels
     *               Range: -12dB to +12dB (typical)
     */
    void setGainDb(float gainDb);

    /**
     * Get current gain in dB.
     */
    float getGainDb() const { return gainDb_; }

    /**
     * Get center frequency in Hz.
     */
    float getCenterFreqHz() const { return centerFreqHz_; }

    /** Reset internal filter history to avoid artifacts across restarts. */
    void resetState();

private:
    float centerFreqHz_;
    int32_t sampleRate_;
    std::atomic<float> gainDb_{0.0f};
    float Q_ = 0.707f;  // Butterworth Q factor

    // State variables for Direct Form II
    float x1_ = 0.0f, x2_ = 0.0f;
    float y1_ = 0.0f, y2_ = 0.0f;

    BiquadCoefficients coeffs_;

    // Coefficients (normalized by a0)
    float a1_ = 0.0f, a2_ = 0.0f;

    /**
     * Recalculate biquad coefficients based on current gain.
     * Uses shelving filter for 60Hz and 8kHz (end bands)
     * Uses peaking filter for mid bands.
     */
    void updateCoefficients();

    /**
     * Design peaking EQ filter (for mid-range bands).
     */
    void designPeakingFilter(float gainDb);

    /**
     * Design low-shelf filter (for 60Hz bass band).
     */
    void designLowShelfFilter(float gainDb);

    /**
     * Design high-shelf filter (for 8kHz treble band).
     */
    void designHighShelfFilter(float gainDb);
};

/**
 * 5-Band Graphic Equalizer for hearing aid frequency adjustments.
 * Applies independent filtering to each frequency band.
 */
class GraphicEqualizer {
public:
    /**
     * Standard hearing aid EQ bands.
     * Most hearing loss occurs at high frequencies.
     */
    static constexpr std::array<float, 5> BAND_FREQUENCIES = {
        60.0f,      // Bass
        250.0f,     // Low-mid (male speech)
        1000.0f,    // Mid (speech intelligibility)
        4000.0f,    // High-mid (consonants, clarity)
        8000.0f,    // Treble (high-frequency detail)
    };

    GraphicEqualizer(int32_t sampleRate = 48000);

    /**
     * Process audio sample through all EQ bands.
     */
    float process(float sample);

    /**
     * Set gain for a specific band.
     * @param bandIndex 0-4 (see BAND_FREQUENCIES)
     * @param gainDb Boost/cut in dB (-12 to +12)
     */
    void setBandGain(int32_t bandIndex, float gainDb);

    /**
     * Get gain for a specific band.
     */
    float getBandGain(int32_t bandIndex) const;

    /**
     * Get center frequency for a specific band.
     */
    float getBandFrequency(int32_t bandIndex) const;

    /**
     * Reset all bands to 0dB (flat response).
     */
    void reset();

    /** Reset internal filter histories for all bands. */
    void resetState();

    /**
     * Apply hearing loss compensation profile.
     * Boosts high frequencies (4-8kHz) to compensate for typical age-related loss.
     * @param severity 0.0 (none) to 1.0 (severe)
     */
    void applyHearingLossProfile(float severity);

private:
    int32_t sampleRate_;
    std::array<EqualizerBand, 5> bands_;
};

#endif // EAR_APP_EQUALIZER_H
