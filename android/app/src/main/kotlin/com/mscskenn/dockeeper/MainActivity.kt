package com.mscskenn.dockeeper

import android.app.KeyguardManager
import android.content.Context
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// biometric_storage shows the system fingerprint prompt through androidx.biometric,
// which needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
    }
}
