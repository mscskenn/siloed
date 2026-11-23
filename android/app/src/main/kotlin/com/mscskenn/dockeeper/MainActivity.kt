package com.mscskenn.dockeeper

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

// biometric_storage shows the system fingerprint prompt through androidx.biometric,
// which needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private val heicExecutor: ExecutorService = Executors.newSingleThreadExecutor()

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
                } else if (call.method == "openAppSettings") {
                    // The system settings page of this app, where the camera
                    // permission can be allowed again.
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        )
                        startActivity(intent)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("settings_failed", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
        // HEIC/HEIF to JPEG, in memory (opencv cannot read HEIC). ImageDecoder
        // (API 28+) applies the HEIC orientation. Runs on a background thread,
        // never the main thread; no file is written.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HEIC_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "toJpeg") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.arguments as? ByteArray
                if (bytes == null) {
                    result.error("bad_args", "toJpeg needs the image bytes", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
                    result.error("unsupported", "HEIC needs Android 9 or newer", null)
                    return@setMethodCallHandler
                }
                heicExecutor.execute {
                    try {
                        val source = ImageDecoder.createSource(ByteBuffer.wrap(bytes))
                        val bitmap = ImageDecoder.decodeBitmap(source) { decoder, _, _ ->
                            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                        }
                        val out = ByteArrayOutputStream()
                        val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, 95, out)
                        bitmap.recycle()
                        if (!ok) throw IllegalStateException("JPEG encoding failed")
                        val jpeg = out.toByteArray()
                        runOnUiThread { result.success(jpeg) }
                    } catch (e: Throwable) {
                        runOnUiThread { result.error("decode_failed", e.message, null) }
                    }
                }
            }
    }

    override fun onDestroy() {
        heicExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "com.mscskenn.dockeeper/device"
        private const val WINDOW_CHANNEL = "dockeeper/window"
        private const val HEIC_CHANNEL = "dockeeper/heic"
    }
}
