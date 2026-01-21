#include <jni.h>
#include <memory>
#include "audio_engine.h"
#include <android/log.h>

#define TAG "EarApp::NativeBridge"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)

// Global pointer to audio engine (singleton)
static std::unique_ptr<AudioEngine> g_audioEngine;

extern "C" {

JNIEXPORT jboolean JNICALL
Java_com_example_ear_1app_NativeAudioBridge_initialize(
    JNIEnv* env,
    jobject thiz) {
    try {
        g_audioEngine = std::make_unique<AudioEngine>();
        return g_audioEngine->initialize();
    } catch (const std::exception& e) {
        return false;
    }
}

JNIEXPORT jboolean JNICALL
Java_com_example_ear_1app_NativeAudioBridge_start(
    JNIEnv* env,
    jobject thiz) {
    // Lazily (re)create + initialize the engine if needed
    if (!g_audioEngine) {
        g_audioEngine = std::make_unique<AudioEngine>();
        if (!g_audioEngine->initialize()) {
            return false;
        }
    }
    return g_audioEngine->start();
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_stop(
    JNIEnv* env,
    jobject thiz) {
    if (g_audioEngine) {
        // Stop streams but keep engine instance so we can start again without re-init from Dart
        g_audioEngine->stop();
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setGain(
    JNIEnv* env,
    jobject thiz,
    jfloat gain) {
    if (g_audioEngine) {
        g_audioEngine->setGain(gain);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setDRCEnabled(
    JNIEnv* env,
    jobject thiz,
    jboolean enabled) {
    if (g_audioEngine) {
        g_audioEngine->setDRCEnabled(enabled);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setDRCThreshold(
    JNIEnv* env,
    jobject thiz,
    jfloat threshold) {
    if (g_audioEngine) {
        g_audioEngine->setDRCThreshold(threshold);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setDRCRatio(
    JNIEnv* env,
    jobject thiz,
    jfloat ratio) {
    if (g_audioEngine) {
        g_audioEngine->setDRCRatio(ratio);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setFeedbackCancellationEnabled(
    JNIEnv* env,
    jobject thiz,
    jboolean enabled) {
    if (g_audioEngine) {
        g_audioEngine->setFeedbackCancellationEnabled(enabled);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setNoiseGateEnabled(
    JNIEnv* env,
    jobject thiz,
    jboolean enabled) {
    LOGI("JNI: setNoiseGateEnabled=%d", enabled ? 1 : 0);
    if (g_audioEngine) {
        g_audioEngine->setNoiseGateEnabled(enabled);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setNoiseGateThreshold(
    JNIEnv* env,
    jobject thiz,
    jfloat threshold) {
    if (g_audioEngine) {
        g_audioEngine->setNoiseGateThreshold(threshold);
    }
}

JNIEXPORT jfloat JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getAudioLevel(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 0.0f;
    return g_audioEngine->getAudioLevel();
}

JNIEXPORT jfloat JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getLatencyMs(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 0.0f;
    return g_audioEngine->getLatencyMs();
}

JNIEXPORT jfloat JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getProcessingTimeMs(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 0.0f;
    return g_audioEngine->getProcessingTimeMs();
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setEqualizerEnabled(
    JNIEnv* env,
    jobject thiz,
    jboolean enabled) {
    if (g_audioEngine) {
        g_audioEngine->setEqualizerEnabled(enabled);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setEqualizerBandGain(
    JNIEnv* env,
    jobject thiz,
    jint bandIndex,
    jfloat gainDb) {
    if (g_audioEngine) {
        g_audioEngine->setEqualizerBandGain(bandIndex, gainDb);
    }
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setStereoGain(
    JNIEnv* env,
    jobject thiz,
    jfloat leftGain,
    jfloat rightGain) {
    if (g_audioEngine) {
        g_audioEngine->setStereoGain(leftGain, rightGain);
    }
}

JNIEXPORT jfloat JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getLeftGain(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 1.5f;
    return g_audioEngine->getLeftGain();
}

JNIEXPORT jfloat JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getRightGain(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 1.5f;
    return g_audioEngine->getRightGain();
}

JNIEXPORT void JNICALL
Java_com_example_ear_1app_NativeAudioBridge_setUseVoiceCommunication(
    JNIEnv* env,
    jobject thiz,
    jboolean enabled) {
    if (g_audioEngine) {
        g_audioEngine->setUseVoiceCommunication(enabled);
    }
}

JNIEXPORT jlong JNICALL
Java_com_example_ear_1app_NativeAudioBridge_getUnderrunCount(
    JNIEnv* env,
    jobject thiz) {
    if (!g_audioEngine) return 0;
    return static_cast<jlong>(g_audioEngine->getUnderrunCount());
}

}  // extern "C"
