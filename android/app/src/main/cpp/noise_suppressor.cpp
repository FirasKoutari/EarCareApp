#include "noise_suppressor.h"
#include <cstring>

#ifndef M_PI
static constexpr float M_PI = 3.14159265358979323846f;
#endif

NoiseSuppressor::NoiseSuppressor(int32_t sampleRate)
    : sampleRate_(sampleRate) {
    resetState();
}

void NoiseSuppressor::process(float* samples, int32_t numSamples) {
    if (!enabled_) return;
    
    // Process in frames (like Discord's approach)
    for (int32_t i = 0; i < numSamples; ++i) {
        frameBuffer_[frameIndex_++] = samples[i];
        
        if (frameIndex_ >= FRAME_SIZE) {
            processFrame();
            
            // Copy processed frame back
            std::memcpy(samples + i - FRAME_SIZE + 1, 
                       frameBuffer_.data(), 
                       FRAME_SIZE * sizeof(float));
            
            frameIndex_ = 0;
        }
    }
}

void NoiseSuppressor::processFrame() {
    float* frame = frameBuffer_.data();
    
    // Step 1: Detect if this frame contains voice
    float voiceProbability = detectVoiceActivity(frame);
    
    // Step 2: Update noise floor estimate (only when voice is unlikely)
    if (voiceProbability < 0.3f) {
        estimateNoiseFloor(frame);
    }
    
    // Step 3: Apply spectral-based noise suppression
    applySpectralSubtraction(frame);
}

float NoiseSuppressor::detectVoiceActivity(const float* frame) {
    // Compute current frame energy
    float currentRMS = computeRMS(frame, FRAME_SIZE);
    
    // Update RMS history
    rmsHistory_[historyIndex_] = currentRMS;
    historyIndex_ = (historyIndex_ + 1) % 8;
    
    // Calculate average and variance of recent RMS
    float avgRMS = 0.0f;
    float maxRMS = 0.0f;
    for (int i = 0; i < 8; ++i) {
        avgRMS += rmsHistory_[i];
        maxRMS = std::max(maxRMS, rmsHistory_[i]);
    }
    avgRMS /= 8.0f;
    
    // Voice activity indicators:
    // 1. Current energy significantly above average (speech burst)
    // 2. Energy above absolute threshold
    // 3. Dynamic range (variation in energy suggests voice)
    
    float energyRatio = (avgRMS > 0.001f) ? (currentRMS / avgRMS) : 1.0f;
    float dynamicRange = (avgRMS > 0.001f) ? (maxRMS / avgRMS) : 1.0f;
    
    // Combined voice probability
    float prob = 0.0f;
    
    // Strong signal above threshold (higher threshold = more strict)
    if (currentRMS > VAD_THRESHOLD * 1.5f) {
        prob += 0.5f;
    }
    
    // Energy burst (typical of speech) - must be significant
    if (energyRatio > 2.0f) {
        prob += 0.3f;
    }
    
    // High dynamic range (voice varies, noise is steady) - stricter
    if (dynamicRange > 2.5f) {
        prob += 0.2f;
    }
    
    // Smooth the probability over time
    speechProbability_ = 0.7f * speechProbability_ + 0.3f * std::clamp(prob, 0.0f, 1.0f);
    
    return speechProbability_;
}

void NoiseSuppressor::estimateNoiseFloor(const float* frame) {
    // Analyze frame in frequency bands
    float bandEnergy[NUM_BANDS];
    analyzeSpectrum(frame, bandEnergy);
    
    // Update noise floor estimate (exponential moving average)
    for (int32_t i = 0; i < NUM_BANDS; ++i) {
        noiseFloor_[i] = NOISE_FLOOR_ALPHA * noiseFloor_[i] + 
                         (1.0f - NOISE_FLOOR_ALPHA) * bandEnergy[i];
    }
}

void NoiseSuppressor::applySpectralSubtraction(float* frame) {
    // Analyze current frame spectrum
    float bandEnergy[NUM_BANDS];
    analyzeSpectrum(frame, bandEnergy);
    
    // Calculate suppression gain for each sample based on band analysis
    float suppressionGain = 1.0f;
    
    for (int32_t band = 0; band < NUM_BANDS; ++band) {
        float gain = getSuppressionGain(
            bandEnergy[band], 
            noiseFloor_[band], 
            speechProbability_
        );
        
        // Accumulate weighted gain (simplified spectral approach)
        suppressionGain = std::min(suppressionGain, gain);
    }
    
    // Apply smooth gain to entire frame
    // Use gentle transition to avoid artifacts
    static float previousGain = 1.0f;
    float smoothingFactor = 0.2f;  // Smooth gain changes over time
    
    for (int32_t i = 0; i < FRAME_SIZE; ++i) {
        // Interpolate gain within frame
        float t = static_cast<float>(i) / FRAME_SIZE;
        float currentGain = previousGain + t * (suppressionGain - previousGain);
        
        frame[i] *= currentGain;
    }
    
    previousGain = suppressionGain;
}

float NoiseSuppressor::getSuppressionGain(
    float signalLevel, 
    float noiseLevel, 
    float voiceProbability) {
    
    // Avoid division by zero
    if (noiseLevel < 0.0001f) {
        return 1.0f;
    }
    
    // Calculate Signal-to-Noise Ratio
    float snr = signalLevel / noiseLevel;
    
    // Adjust suppression based on voice probability
    // When voice is detected, reduce suppression to preserve speech
    float adjustedStrength = strength_.load() * (1.0f - 0.8f * voiceProbability);
    
    // Calculate gain using smooth curve
    float gain = 1.0f;
    
    if (snr < 2.0f) {  // Likely noise (more aggressive threshold)
        // Apply strong suppression with smooth transition
        gain = MIN_SUPPRESSION + (1.0f - MIN_SUPPRESSION) * 
               (1.0f - adjustedStrength) * (snr / 2.0f);
    } else if (snr < 4.0f) {  // Transition zone (wider zone)
        // Gentle reduction in transition region
        float t = (snr - 2.0f) / 2.0f;
        float noiseGain = MIN_SUPPRESSION + (1.0f - MIN_SUPPRESSION) * 
                         (1.0f - adjustedStrength);
        gain = noiseGain + t * (1.0f - noiseGain);
    }
    // else: Strong signal (snr >= 4.0), gain = 1.0 (no suppression)
    
    return gain;
}

void NoiseSuppressor::analyzeSpectrum(const float* frame, float* bandEnergy) {
    // Simplified frequency analysis using band-pass energy calculation
    // This approximates spectral analysis without full FFT
    
    const int samplesPerBand = FRAME_SIZE / NUM_BANDS;
    
    for (int32_t band = 0; band < NUM_BANDS; ++band) {
        float energy = 0.0f;
        int startIdx = band * samplesPerBand;
        
        // Simple band energy calculation
        for (int32_t i = 0; i < samplesPerBand; ++i) {
            int idx = startIdx + i;
            if (idx < FRAME_SIZE) {
                energy += frame[idx] * frame[idx];
            }
        }
        
        bandEnergy[band] = std::sqrt(energy / samplesPerBand);
    }
}

float NoiseSuppressor::computeRMS(const float* samples, int32_t count) {
    float sum = 0.0f;
    for (int32_t i = 0; i < count; ++i) {
        sum += samples[i] * samples[i];
    }
    return std::sqrt(sum / count);
}

void NoiseSuppressor::resetState() {
    std::fill(frameBuffer_.begin(), frameBuffer_.end(), 0.0f);
    std::fill(noiseFloor_.begin(), noiseFloor_.end(), 0.001f);
    std::fill(signalEnergy_.begin(), signalEnergy_.end(), 0.0f);
    std::memset(rmsHistory_, 0, sizeof(rmsHistory_));
    frameIndex_ = 0;
    historyIndex_ = 0;
    speechProbability_ = 0.0f;
}
