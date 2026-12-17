// The core as the Android shell's class net.chreekat.chartta.core.Core sees it.

#include <jni.h>
#include <stdlib.h>
#include "HsFFI.h"

// Exported by Chartta.Foreign.
extern void chartta_start(const char *store);
extern char *chartta_dispatch(const char *event, int length, int *replyLength);

JNIEXPORT jint JNI_OnLoad(JavaVM *vm, void *reserved) {
    hs_init(NULL, NULL);
    return JNI_VERSION_1_6;
}

JNIEXPORT void JNICALL Java_net_chreekat_chartta_core_Core_start(JNIEnv *env, jclass class, jstring store) {
    const char *path = (*env)->GetStringUTFChars(env, store, NULL);
    chartta_start(path);
    (*env)->ReleaseStringUTFChars(env, store, path);
}

JNIEXPORT jbyteArray JNICALL Java_net_chreekat_chartta_core_Core_dispatch(JNIEnv *env, jclass class, jbyteArray event) {
    jsize length = (*env)->GetArrayLength(env, event);
    jbyte *bytes = (*env)->GetByteArrayElements(env, event, NULL);
    int replyLength = 0;
    char *reply = chartta_dispatch((const char *)bytes, length, &replyLength);
    (*env)->ReleaseByteArrayElements(env, event, bytes, JNI_ABORT);
    jbyteArray result = (*env)->NewByteArray(env, replyLength);
    (*env)->SetByteArrayRegion(env, result, 0, replyLength, (const jbyte *)reply);
    free(reply);
    return result;
}
