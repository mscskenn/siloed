package com.mscskenn.dockeeper

import android.app.KeyguardManager
import android.content.Context
import android.os.Bundle
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// biometric_storage shows the system fingerprint prompt through androidx.biometric,
// which needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Screen guard: on by default for every creation of the activity
        // (also after rotation or process death). Dart can change it through
        // the dockeeper/window channel (demo builds only).
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WINDOW_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    val secure = call.arguments as? Boolean
                    if (secure == null) {
                        result.error("bad_args", "setSecure needs a boolean", null)
                    } else {
                        runOnUiThread {
                            if (secure) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                            result.success(null)
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
        // Prompt-free check used to decide whether to offer fingerprint unlock:
        // the phone has a secure lock screen AND a strong fingerprint is enrolled.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "isSecureWithStrongBiometric") {
                    try {
                        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        val ready = keyguard.isDeviceSecure &&
                            BiometricManager.from(this).canAuthenticate(BIOMETRIC_STRONG) ==
                            BiometricManager.BIOMETRIC_SUCCESS
                        result.success(ready)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    companion object {
        private const val CHANNEL = "com.mscskenn.dockeeper/device"
        private const val WINDOW_CHANNEL = "dockeeper/window"
    }
}
