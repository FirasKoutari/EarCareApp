#include "audio_engine.h"
#include "drc_processor.h"
#include "feedback_cancellation.h"
#include "equalizer.h"
#include "noise_suppressor.h"
#include <android/log.h>
#include <chrono>
#include <algorithm>
#include <vector>
#include <cstring>
#include <thread>

#define TAG "EarApp::AudioEngine"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN, TAG, __VA_ARGS__)

AudioEngine::AudioEngine() {
    drcProcessor_ = std::make_unique<DRCProcessor>();
    feedbackCancellation_ = std::make_unique<FeedbackCancellation>();
    noiseSuppressor_ = std::make_unique<NoiseSuppressor>();
    equalizerLeft_ = std::make_unique<GraphicEqualizer>();
    equalizerRight_ = std::make_unique<GraphicEqualizer>();
    micRingBuffer_.resize(ringCapacity_);
}

AudioEngine::~AudioEngine() {
    stop();
}

bool AudioEngine::initialize() {
    if (!configureInputOutputStream()) {
        LOGE("Failed to configure audio streams");
        return false;
    }
    LOGI("AudioEngine initialized successfully (Full Duplex)");
    return true;
}

bool AudioEngine::configureInputOutputStream() {
    // ========================================
    // 1. CREATE INPUT STREAM (Microphone capture)
    // ========================================
    oboe::AudioStreamBuilder inputBuilder;
    inputBuilder.setDirection(oboe::Direction::Input);
    inputBuilder.setPerformanceMode(oboe::PerformanceMode::LowLatency);
    inputBuilder.setSharingMode(oboe::SharingMode::Exclusive);
    inputBuilder.setFormat(oboe::AudioFormat::Float);
    inputBuilder.setChannelCount(1);  // Mono input
    inputBuilder.setSampleRate(48000);
    
    // CRITICAL: Enable hardware AEC (Acoustic Echo Cancellation)
    inputBuilder.setInputPreset(oboe::InputPreset::VoiceCommunication);

    LOGI("🎤 Opening INPUT stream with VoiceCommunication preset...");
    auto inputResult = inputBuilder.openStream(inputStream_);
    if (inputResult != oboe::Result::OK) {
        LOGE("❌ Failed to create INPUT stream: %s", oboe::convertToText(inputResult));
        LOGE("❌ Error code: %d", static_cast<int>(inputResult));
        return false;
    }
    
    if (!inputStream_) {
        LOGE("❌ inputStream_ is NULL after openStream!");
        return false;
    }
    
    LOGI("✅ INPUT stream created: %d Hz, %d channels, state=%d", 
         inputStream_->getSampleRate(), inputStream_->getChannelCount(), 
         static_cast<int>(inputStream_->getState()));

    // ========================================
    // 2. CREATE OUTPUT STREAM (Headphone playback)
    // ========================================
    oboe::AudioStreamBuilder outputBuilder;
    outputBuilder.setDirection(oboe::Direction::Output);
    outputBuilder.setPerformanceMode(oboe::PerformanceMode::LowLatency);
    outputBuilder.setSharingMode(oboe::SharingMode::Exclusive);
    outputBuilder.setFormat(oboe::AudioFormat::Float);
    outputBuilder.setChannelCount(2);  // Stereo output for L/R balance
    outputBuilder.setSampleRate(48000);
    outputBuilder.setCallback(this);  // Output callback drives the processing
    outputBuilder.setErrorCallback(this);
    
    // CRITICAL: Route audio to MEDIA (not VOICE_COMMUNICATION)
        // VOICE_COMMUNICATION routes to earpiece/call output (no sound on headphones!)
        // MEDIA routes to headphones/speakers (correct for hearing amplifier)
        outputBuilder.setUsage(oboe::Usage::Media);
        outputBuilder.setContentType(oboe::ContentType::Speech);
        LOGI("🎧 Output routing: MEDIA mode (will route to headphones, not earpiece)");

    auto outputResult = outputBuilder.openStream(outputStream_);
    if (outputResult != oboe::Result::OK) {
        LOGE("Failed to create OUTPUT stream: %s", oboe::convertToText(outputResult));
        inputStream_->close();
        inputStream_.reset();
        return false;
    }
    LOGI("OUTPUT stream created: %d Hz, %d channels", 
         outputStream_->getSampleRate(), outputStream_->getChannelCount());

    return true;
}

bool AudioEngine::start() {
    if (!inputStream_ || !outputStream_) {
        LOGW("⚠️ Streams missing on start; re-initializing audio engine");
        if (!initialize()) {
            LOGE("❌ Re-initialize failed in start()");
            return false;
        }
    }

    LOGI("🚀 Starting audio engine...");
    LOGI("   INPUT: %d Hz, %d ch, state=%d", 
         inputStream_->getSampleRate(), inputStream_->getChannelCount(),
         static_cast<int>(inputStream_->getState()));
    LOGI("   OUTPUT: %d Hz, %d ch, state=%d",
         outputStream_->getSampleRate(), outputStream_->getChannelCount(),
         static_cast<int>(outputStream_->getState()));
    LOGI("   Gains: left=%.2f, right=%.2f, master=%.2f",
         leftGain_.load(), rightGain_.load(), gain_.load());
    LOGI("   NoiseSuppression: enabled=%d, strength=%.2f",
         noiseSuppressionEnabled_.load(), noiseSuppressionStrength_.load());

    // Start INPUT stream first
    auto inputResult = inputStream_->start();
    if (inputResult != oboe::Result::OK) {
        LOGE("❌ Failed to start INPUT stream: %s", oboe::convertToText(inputResult));
        return false;
    }
    LOGI("✅ INPUT stream started");

    // Start OUTPUT stream (this drives the audio callback)
    auto outputResult = outputStream_->start();
    if (outputResult != oboe::Result::OK) {
        LOGE("❌ Failed to start OUTPUT stream: %s", oboe::convertToText(outputResult));
        inputStream_->stop();
        return false;
    }
    LOGI("✅ OUTPUT stream started");

    // Reset DSP state and buffers to avoid artifacts on restart
    rbReadIndex_.store(0, std::memory_order_release);
    rbWriteIndex_.store(0, std::memory_order_release);
    std::fill(micRingBuffer_.begin(), micRingBuffer_.end(), 0.0f);
    lastLeftSample_ = 0.0f;
    lastRightSample_ = 0.0f;
    if (equalizerLeft_) equalizerLeft_->resetState();
    if (equalizerRight_) equalizerRight_->resetState();
    if (drcProcessor_) drcProcessor_->resetState();
    if (feedbackCancellation_) feedbackCancellation_->resetState();
    if (noiseSuppressor_) noiseSuppressor_->resetState();

    // Start dedicated input capture thread and prefill buffer
    startInputThread();

    // Optional: wait briefly for prefill (up to ~100ms)
    int32_t bursts = outputStream_->getFramesPerBurst();
    int32_t targetPrefill = bursts * 2; // ~2 bursts
    auto t0 = std::chrono::high_resolution_clock::now();
    while (ringAvailableToRead() < targetPrefill) {
        auto t1 = std::chrono::high_resolution_clock::now();
        if (std::chrono::duration<float, std::milli>(t1 - t0).count() > 100.0f) break;
        std::this_thread::sleep_for(std::chrono::milliseconds(2));
    }
    LOGI("✅ Prefill complete: ringAvail=%d (target=%d)", ringAvailableToRead(), targetPrefill);

    LOGI("✅ Audio engine started (Full Duplex: MIC → DSP → HEADPHONES)");
    return true;
}

void AudioEngine::stop() {
    stopInputThread();
    if (outputStream_) {
        outputStream_->stop();
        outputStream_->close();
        outputStream_.reset();
    }
    if (inputStream_) {
        inputStream_->stop();
        inputStream_->close();
        inputStream_.reset();
    }
    LOGI("Audio engine stopped");
}

void AudioEngine::setGain(float gain) {
    gain_ = std::clamp(gain, 0.0f, 10.0f);
}

void AudioEngine::setDRCEnabled(bool enabled) {
    drcEnabled_ = enabled;
    if (drcProcessor_) {
        drcProcessor_->setEnabled(enabled);
    }
}

void AudioEngine::setDRCThreshold(float threshold) {
    if (drcProcessor_) {
        drcProcessor_->setThreshold(std::clamp(threshold, 0.0f, 1.0f));
    }
}

void AudioEngine::setDRCRatio(float ratio) {
    if (drcProcessor_) {
        drcProcessor_->setRatio(std::clamp(ratio, 1.0f, 16.0f));
    }
}

void AudioEngine::setFeedbackCancellationEnabled(bool enabled) {
    feedbackCancellationEnabled_ = enabled;
    if (feedbackCancellation_) {
        feedbackCancellation_->setEnabled(enabled);
    }
}

void AudioEngine::setNoiseGateEnabled(bool enabled) {
    noiseSuppressionEnabled_ = enabled;
    if (noiseSuppressor_) {
        noiseSuppressor_->setEnabled(enabled);
    }
    LOGI("⚙️ Noise suppression state updated: enabled=%d", enabled ? 1 : 0);
}

void AudioEngine::setNoiseGateThreshold(float threshold) {
    // Threshold is now strength (0.0 to 1.0)
    float strength = std::clamp(threshold * 10.0f, 0.0f, 1.0f);
    noiseSuppressionStrength_ = strength;
    if (noiseSuppressor_) {
        noiseSuppressor_->setStrength(strength);
    }
}

float AudioEngine::getAudioLevel() const {
    return audioLevel_.load();
}

float AudioEngine::getLatencyMs() const {
    return latencyMs_.load();
}

float AudioEngine::getProcessingTimeMs() const {
    return processingTimeMs_.load();
}

void AudioEngine::setEqualizerBandGain(int32_t bandIndex, float gainDb) {
    if (equalizerLeft_) {
        equalizerLeft_->setBandGain(bandIndex, gainDb);
    }
    if (equalizerRight_) {
        equalizerRight_->setBandGain(bandIndex, gainDb);
    }
}

void AudioEngine::setStereoGain(float leftGain, float rightGain) {
    leftGain_ = std::clamp(leftGain, 0.0f, 10.0f);
    rightGain_ = std::clamp(rightGain, 0.0f, 10.0f);
}

float AudioEngine::getLeftGain() const {
    return leftGain_.load();
}

float AudioEngine::getRightGain() const {
    return rightGain_.load();
}

oboe::DataCallbackResult AudioEngine::onAudioReady(
    oboe::AudioStream* oboeStream,
    void* audioData,
    int32_t numFrames) {

    auto startTime = std::chrono::high_resolution_clock::now();

    // This callback is for the OUTPUT stream
    // audioData is the OUTPUT buffer we need to fill
    float* outputBuffer = static_cast<float*>(audioData);
    int32_t outputChannels = outputStream_->getChannelCount();  // 2 (stereo)
    
    // Create temp buffer for consumption from ring (mono)
    std::vector<float> inputBuffer(numFrames);
    int32_t framesRead = 0;
    
    static int callbackCount = 0;
    if (++callbackCount % 100 == 0) {  // Log every 100 frames
        LOGI("📊 Callback #%d: INPUT state=%d, OUTPUT state=%d",
             callbackCount,
             static_cast<int>(inputStream_->getState()),
             static_cast<int>(oboeStream->getState()));
    }
    
    // Consume from ring buffer filled by input thread
    framesRead = ringRead(inputBuffer.data(), numFrames);
    
    if (framesRead <= 0) {
        // No input available, output near-silence and count underrun
        if (callbackCount % 100 == 0) {
            LOGW("⚠️ Input underrun (got %d), ringAvail=%d, underruns=%lld",
                 framesRead,
                 ringAvailableToRead(),
                 (long long)underrunCount_.load());
        }
        underrunCount_.fetch_add(1);
            // Exponential decay toward zero from last sample values
            float g = 1.0f;
            float decay = 0.98f; // ~ gentle fade
            for (int32_t i = 0; i < numFrames; ++i) {
                outputBuffer[i * 2] = lastLeftSample_ * g;
                outputBuffer[i * 2 + 1] = lastRightSample_ * g;
                g *= decay;
            }
        return oboe::DataCallbackResult::Continue;
    }

    if (callbackCount % 100 == 0) {
        LOGI("✅ Read %d frames from microphone (ringAvail=%d, underruns=%lld)",
             framesRead,
             ringAvailableToRead(),
             (long long)underrunCount_.load());
    }

    // Process mono input → stereo output
    float currentLeftGain = leftGain_.load() * gain_.load();
    float currentRightGain = rightGain_.load() * gain_.load();
    bool useNoiseSuppression = noiseSuppressionEnabled_.load();
    
    // Log gain values first callback
    static int logOnceGain = 0;
    if (logOnceGain == 0) {
        LOGI("📊 GAIN DEBUG: leftGain_=%.2f, rightGain_=%.2f, gain_=%.2f → currentLeftGain=%.2f, currentRightGain=%.2f",
             leftGain_.load(), rightGain_.load(), gain_.load(), currentLeftGain, currentRightGain);
        LOGI("📊 NOISE SUPPRESSION: enabled=%d, strength=%.2f", useNoiseSuppression, noiseSuppressionStrength_.load());
        logOnceGain = 1;
    }
    
    // Apply advanced noise suppression (Discord-style) to input buffer
    if (noiseSuppressor_ && useNoiseSuppression) {
        noiseSuppressor_->process(inputBuffer.data(), framesRead);
    }
    
    // Track max input level for diagnostics
    float maxInputLevel = 0.0f;
    float maxOutputLevel = 0.0f;

    for (int32_t i = 0; i < framesRead; i++) {
        float monoSample = inputBuffer[i];
        
        // Apply input limiter to prevent feedback loop amplification
        // Clips at 0.9 to prevent recursive feedback from building up
        monoSample = std::clamp(monoSample, -0.9f, 0.9f);
        
        // Track max level
        if (std::abs(monoSample) > maxInputLevel) {
            maxInputLevel = std::abs(monoSample);
        }

        // LEFT CHANNEL processing
        float leftSample = monoSample * currentLeftGain;
        if (equalizerLeft_ && equalizerEnabled_.load()) {
            leftSample = equalizerLeft_->process(leftSample);
        }
        if (drcProcessor_ && drcEnabled_.load()) {
            drcProcessor_->process(&leftSample, 1);
        }
        if (feedbackCancellation_ && feedbackCancellationEnabled_.load()) {
            feedbackCancellation_->processFeedbackCancellation(&leftSample, 1);
        }

        // RIGHT CHANNEL processing (separate EQ chain)
        float rightSample = monoSample * currentRightGain;
        if (equalizerRight_ && equalizerEnabled_.load()) {
            rightSample = equalizerRight_->process(rightSample);
        }
        if (drcProcessor_ && drcEnabled_.load()) {
            drcProcessor_->process(&rightSample, 1);
        }
        if (feedbackCancellation_ && feedbackCancellationEnabled_.load()) {
            feedbackCancellation_->processFeedbackCancellation(&rightSample, 1);
        }

        // Write stereo output (interleaved L, R, L, R, ...)
        outputBuffer[i * 2] = leftSample;
        outputBuffer[i * 2 + 1] = rightSample;
        
        // Log first processed output value
        static int logOnceOutput = 0;
        if (logOnceOutput == 0 && (std::abs(leftSample) > 0.001f || std::abs(rightSample) > 0.001f)) {
            LOGI("📊 FIRST OUTPUT SAMPLE: L=%.4f, R=%.4f (from input %.4f with gain %.2f)",
                 leftSample, rightSample, monoSample, currentLeftGain);
            logOnceOutput = 1;
        }
        
        // Track max output
        float outLevel = std::max(std::abs(leftSample), std::abs(rightSample));
        if (outLevel > maxOutputLevel) {
            maxOutputLevel = outLevel;
        }
        
        // Store last samples for underrun smoothing
        lastLeftSample_ = leftSample;
        lastRightSample_ = rightSample;
    }
    
    // Log max levels periodically (every ~1 second = 100 callbacks at 48kHz/480 frames)
    static int levelLogCounter = 0;
    if (++levelLogCounter % 100 == 0) {
        LOGI("🔊 AUDIO LEVELS: maxInput=%.4f, maxOutput=%.4f, noiseSuppression=%s",
             maxInputLevel, maxOutputLevel, useNoiseSuppression ? "ON" : "OFF");
    }

    // Fill remaining frames with silence if input was shorter
    for (int32_t i = framesRead; i < numFrames; i++) {
        outputBuffer[i * 2] = 0.0f;
        outputBuffer[i * 2 + 1] = 0.0f;
    }

    // Calculate RMS level for visualization
    audioLevel_ = calculateRMSLevel(outputBuffer, numFrames * outputChannels);

    // Estimate round-trip latency
    int32_t framesPerBurst = outputStream_->getFramesPerBurst();
    int32_t sampleRate = outputStream_->getSampleRate();
    latencyMs_ = (framesPerBurst * 1000.0f) / sampleRate * 2;

    // Calculate processing time
    auto endTime = std::chrono::high_resolution_clock::now();
    processingTimeMs_ = std::chrono::duration<float, std::milli>(endTime - startTime).count();

    return oboe::DataCallbackResult::Continue;
}

float AudioEngine::calculateRMSLevel(const float* samples, int32_t numSamples) {
    float sumSquares = 0.0f;
    for (int32_t i = 0; i < numSamples; ++i) {
        sumSquares += samples[i] * samples[i];
    }
    return std::sqrt(sumSquares / numSamples);
}

// =============================
// Ring buffer helpers + thread
// =============================

int32_t AudioEngine::ringAvailableToRead() const {
    int32_t w = rbWriteIndex_.load(std::memory_order_acquire);
    int32_t r = rbReadIndex_.load(std::memory_order_acquire);
    int32_t avail = w - r;
    if (avail < 0) avail += ringCapacity_;
    return avail;
}

int32_t AudioEngine::ringAvailableToWrite() const {
    return ringCapacity_ - 1 - ringAvailableToRead();
}

void AudioEngine::ringWrite(const float* data, int32_t frames) {
    int32_t w = rbWriteIndex_.load(std::memory_order_relaxed);
    int32_t r = rbReadIndex_.load(std::memory_order_acquire);
    int32_t space = ringCapacity_ - 1 - ((w - r + ringCapacity_) % ringCapacity_);
    if (frames > space) {
        // Drop oldest to make space
        int32_t drop = frames - space;
        r = (r + drop) % ringCapacity_;
        rbReadIndex_.store(r, std::memory_order_release);
    }
    int32_t first = std::min(frames, ringCapacity_ - w);
    std::memcpy(&micRingBuffer_[w], data, first * sizeof(float));
    int32_t remaining = frames - first;
    if (remaining > 0) {
        std::memcpy(&micRingBuffer_[0], data + first, remaining * sizeof(float));
    }
    w = (w + frames) % ringCapacity_;
    rbWriteIndex_.store(w, std::memory_order_release);
}

int32_t AudioEngine::ringRead(float* out, int32_t maxFrames) {
    int32_t w = rbWriteIndex_.load(std::memory_order_acquire);
    int32_t r = rbReadIndex_.load(std::memory_order_relaxed);
    int32_t avail = (w - r + ringCapacity_) % ringCapacity_;
    int32_t toRead = std::min(avail, maxFrames);
    int32_t first = std::min(toRead, ringCapacity_ - r);
    std::memcpy(out, &micRingBuffer_[r], first * sizeof(float));
    int32_t remaining = toRead - first;
    if (remaining > 0) {
        std::memcpy(out + first, &micRingBuffer_[0], remaining * sizeof(float));
    }
    r = (r + toRead) % ringCapacity_;
    rbReadIndex_.store(r, std::memory_order_release);
    return toRead;
}

void AudioEngine::startInputThread() {
    if (inputThreadRunning_.exchange(true)) return;
    inputThread_ = std::thread([this]() {
        const int32_t chunks = (inputStream_ && inputStream_->getFramesPerBurst() > 0)
                                   ? inputStream_->getFramesPerBurst()
                                   : 480; // ~10ms at 48kHz
        std::vector<float> temp(chunks);
        
        LOGI("🎙️ Input thread started, reading %d frames per chunk", chunks);
        int64_t totalFramesRead = 0;
        
        while (inputThreadRunning_.load()) {
            // Use boolean conversion for proper success check
            auto res = inputStream_->read(temp.data(), chunks, 20000000 /*20ms*/);
            if (res) {  // Correct: uses operator bool() to check success
                int32_t n = res.value();
                if (n > 0) {
                    ringWrite(temp.data(), n);
                    totalFramesRead += n;
                    
                    // Log first successful read and periodically after
                    static int logCount = 0;
                    if (logCount == 0 || (logCount % 500 == 0)) {
                        LOGI("🎙️ Input read: %d frames (total: %lld, ringAvail: %d)", 
                             n, (long long)totalFramesRead, ringAvailableToRead());
                    }
                    logCount++;
                }
            } else if (res.error() != oboe::Result::ErrorWouldBlock) {
                // Log read errors occasionally
                static int errCount = 0;
                if ((++errCount % 50) == 0) {
                    LOGW("⚠️ Input thread read error: %s (code %d)", 
                         oboe::convertToText(res.error()), (int)res.error());
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(2));
            }
        }
        LOGI("🎙️ Input thread stopped (total frames read: %lld)", (long long)totalFramesRead);
    });
}

void AudioEngine::stopInputThread() {
    if (!inputThreadRunning_.exchange(false)) return;
    if (inputThread_.joinable()) inputThread_.join();
}

    void AudioEngine::setUseVoiceCommunication(bool enabled) {
        bool current = useVoiceComm_.load();
        if (current == enabled) return;
        bool wasRunning = (inputStream_ && outputStream_);
        // Stop and reconfigure with new routing
        stop();
        useVoiceComm_.store(enabled);
        if (initialize() && wasRunning) {
            start();
        }
    }
