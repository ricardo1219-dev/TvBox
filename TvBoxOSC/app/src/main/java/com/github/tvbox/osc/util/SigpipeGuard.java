package com.github.tvbox.osc.util;

public final class SigpipeGuard {
    private static volatile boolean loaded = false;

    private SigpipeGuard() {
    }

    public static void install() {
        try {
            if (!loaded) {
                System.loadLibrary("sigpipe_guard");
                loaded = true;
            }
            int ok = nativeIgnoreSigpipe();
            LOG.i("SigpipeGuard: SIGPIPE=SIG_IGN verified=" + (ok == 1));
        } catch (Throwable t) {
            LOG.e("SigpipeGuard: failed to install: " + t.getMessage());
        }
    }

    private static native int nativeIgnoreSigpipe();
}
