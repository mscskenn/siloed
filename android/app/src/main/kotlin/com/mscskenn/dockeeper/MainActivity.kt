package com.mscskenn.dockeeper

import android.app.Activity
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
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

// biometric_storage shows the system fingerprint prompt through androidx.biometric,
// which needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private val heicExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val backupExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var pendingBackupResult: MethodChannel.Result? = null
    private var pendingBackupSourcePath: String? = null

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
                try {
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
                } catch (e: Exception) {
                    result.error("decode_failed", e.message, null)
                }
            }
        // Streamed encrypted backup save via Android's Storage Access Framework
        // (ACTION_CREATE_DOCUMENT). Streams in 64 KiB chunks so even a 200 MB
        // backup never allocates the whole file in memory.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKUP_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFileFromPath") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingBackupResult != null) {
                    result.error("already_active", "Backup save picker is already open", null)
                    return@setMethodCallHandler
                }
                val args = call.arguments as? Map<*, *>
                val sourcePath = args?.get("sourcePath") as? String
                val fileName = args?.get("fileName") as? String
                val mimeType = (args?.get("mimeType") as? String) ?: "application/octet-stream"
                if (sourcePath.isNullOrEmpty() || fileName.isNullOrEmpty()) {
                    result.error("bad_args", "saveFileFromPath needs sourcePath and fileName", null)
                    return@setMethodCallHandler
                }
                pendingBackupResult = result
                pendingBackupSourcePath = sourcePath
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mimeType
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQUEST_SAVE_BACKUP)
                } catch (e: Exception) {
                    pendingBackupResult = null
                    pendingBackupSourcePath = null
                    result.error("picker_failed", e.message, null)
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_SAVE_BACKUP) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val res = pendingBackupResult
        val srcPath = pendingBackupSourcePath
        pendingBackupResult = null
        pendingBackupSourcePath = null
        if (res == null) return

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || srcPath == null) {
            res.success(false)
            return
        }

        try {
            backupExecutor.execute {
                try {
                    val srcFile = File(srcPath)
                    FileInputStream(srcFile).use { input ->
                        val output = contentResolver.openOutputStream(uri, "w")
                            ?: throw IllegalStateException("Could not open destination")
                        output.use { out ->
                            val buf = ByteArray(65536)
                            while (true) {
                                val n = input.read(buf)
                                if (n <= 0) break
                                out.write(buf, 0, n)
                            }
                            out.flush()
                        }
                    }
                    runOnUiThread { res.success(true) }
                } catch (e: Throwable) {
                    runOnUiThread { res.error("save_failed", e.message, null) }
                }
            }
        } catch (e: Exception) {
            res.error("save_failed", e.message, null)
        }
    }

    override fun onDestroy() {
        pendingBackupResult = null
        pendingBackupSourcePath = null
        heicExecutor.shutdown()
        backupExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "com.mscskenn.dockeeper/device"
        private const val WINDOW_CHANNEL = "dockeeper/window"
        private const val HEIC_CHANNEL = "dockeeper/heic"
        private const val BACKUP_CHANNEL = "dockeeper/backup"
        private const val REQUEST_SAVE_BACKUP = 42801
    }
}
