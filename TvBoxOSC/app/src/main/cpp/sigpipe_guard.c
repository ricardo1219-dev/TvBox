#include <jni.h>
#include <signal.h>

/*
 * Ignore SIGPIPE (signal 13) after ART finishes initializing.
 * Uses signal(SIGPIPE, SIG_IGN) rather than sigaction() so the ABI
 * (int signum = 13, void* handler = (void*)1) is identical across
 * Linux aarch64 (Android) and Darwin arm64 (macOS droidsim).
 */
static int ignore_sigpipe_once(void) {
    signal(SIGPIPE, SIG_IGN);
    return signal(SIGPIPE, SIG_IGN) == SIG_IGN ? 1 : 0;
}

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void* reserved) {
    (void)vm;
    (void)reserved;
    ignore_sigpipe_once();
    return JNI_VERSION_1_6;
}

JNIEXPORT jint JNICALL
Java_com_github_tvbox_osc_util_SigpipeGuard_nativeIgnoreSigpipe(JNIEnv* env, jclass clazz) {
    (void)env;
    (void)clazz;
    return ignore_sigpipe_once();
}
