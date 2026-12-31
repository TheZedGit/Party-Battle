#include "pb_whisper.h"

#include <jni.h>

#include <cstring>

extern "C" JNIEXPORT jboolean JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_prepare(
    JNIEnv *env, jobject, jstring path
) {
    const char *model = env->GetStringUTFChars(path, nullptr);
    if (!model) return JNI_FALSE;
    const bool ready = pb_prepare(model);
    env->ReleaseStringUTFChars(path, model);
    return ready ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_begin(
    JNIEnv *, jobject, jlong generation
) {
    pb_begin(generation);
}

extern "C" JNIEXPORT void JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_feed(
    JNIEnv *env, jobject, jlong generation, jfloatArray pcm, jint count
) {
    if (count <= 0 || count > env->GetArrayLength(pcm)) return;
    jfloat *samples = env->GetFloatArrayElements(pcm, nullptr);
    if (!samples) return;
    pb_feed(generation, samples, count);
    env->ReleaseFloatArrayElements(pcm, samples, JNI_ABORT);
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_poll(
    JNIEnv *env, jobject, jlong generation
) {
    const char *text = pb_poll(generation);
    if (!text) return nullptr;
    const auto length = static_cast<jsize>(std::strlen(text));
    jbyteArray bytes = env->NewByteArray(length);
    if (bytes) {
        env->SetByteArrayRegion(bytes, 0, length, reinterpret_cast<const jbyte *>(text));
    }
    return bytes;
}

extern "C" JNIEXPORT void JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_stop(
    JNIEnv *, jobject, jlong generation
) {
    pb_stop(generation);
}

extern "C" JNIEXPORT jint JNICALL
Java_gr_partybattle_party_1battle_PartyWhisper_signal(
    JNIEnv *, jobject, jlong generation
) {
    return pb_signal(generation);
}
