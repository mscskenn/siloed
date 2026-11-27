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
import android.provider.OpenableColumns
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
    private val shareExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val shareLock = Any()
    private var shareChannel: MethodChannel? = null
    private var pendingSharePayload: Map<String, Any?>? = null
    private var dartShareReady = false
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
        // Only handle launch-time ACTION_SEND on a fresh creation; ActivityTaskManager
        // retains the original Intent across process-death/config-change recreation.
        if (savedInstanceState == null) {
            handleIncomingShareIntent(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingShareIntent(intent)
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
        // Incoming PDF share bridge (ACTION_SEND -> RAM -> Dart). Bytes are never
        // written to disk and oversize streams abort as soon as MAX_SHARE_BYTES is exceeded.
        val incomingShareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARE_CHANNEL
        )
        incomingShareChannel.setMethodCallHandler { call, result ->
            if (call.method == "takePendingShare") {
                val payload: Map<String, Any?>?
                synchronized(shareLock) {
                    dartShareReady = true
                    payload = pendingSharePayload
                    pendingSharePayload = null
                }
                result.success(payload)
            } else {
                result.notImplemented()
            }
        }
        synchronized(shareLock) {
            shareChannel = incomingShareChannel
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        synchronized(shareLock) {
            shareChannel?.setMethodCallHandler(null)
            shareChannel = null
            dartShareReady = false
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * Reads a single incoming [Intent.ACTION_SEND] PDF into memory and forwards
     * it to Dart once the share channel is ready.
     */
    private fun handleIncomingShareIntent(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_SEND) return
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return

        val uri = extractSharedStreamUri(intent)
        val extraText = try {
            intent.getStringExtra(Intent.EXTRA_TEXT)
                ?: intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        } catch (_: Throwable) {
            null
        }

        // Clear immediately so rotation or reopening from Recents never replays this share.
        intent.action = null
        try {
            intent.removeExtra(Intent.EXTRA_STREAM)
            intent.removeExtra(Intent.EXTRA_TEXT)
        } catch (_: Throwable) {
            intent.replaceExtras(null as Bundle?)
        }
        intent.clipData = null

        if (uri == null) {
            deliverShare(shareErrorPayload(DEFAULT_SHARE_FILE_NAME, "unreadable"))
            return
        }

        try {
            shareExecutor.execute {
                deliverShare(readSharePayload(uri, extraText))
            }
        } catch (_: Exception) {
            deliverShare(shareErrorPayload(DEFAULT_SHARE_FILE_NAME, "unreadable"))
        }
    }

    private fun extractSharedStreamUri(intent: Intent): Uri? {
        val streamUri = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
            }
        } catch (_: Throwable) {
            null
        }
        return streamUri ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
    }

    private data class ShareMetadata(val displayName: String, val sizeBytes: Long?)

    private fun resolveShareMetadata(uri: Uri): ShareMetadata {
        var displayName = DEFAULT_SHARE_FILE_NAME
        var sizeBytes: Long? = null
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIdx >= 0 && !cursor.isNull(nameIdx)) {
                        val name = cursor.getString(nameIdx)?.trim()
                        if (!name.isNullOrEmpty()) {
                            displayName = name
                        }
                    }
                    val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                        val size = cursor.getLong(sizeIdx)
                        if (size > 0L) {
                            sizeBytes = size
                        }
                    }
                }
            }
        } catch (_: Throwable) {
            // Fall back to default metadata if the provider rejects metadata queries.
        }
        return ShareMetadata(displayName, sizeBytes)
    }

    private fun readSharePayload(uri: Uri, extraText: String?): Map<String, Any?> {
        val metadata = resolveShareMetadata(uri)
        val name = metadata.displayName
        val declaredSize = metadata.sizeBytes
        if (declaredSize != null && declaredSize > MAX_SHARE_BYTES) {
            return shareErrorPayload(name, "too_large")
        }
        val initialCapacity = if (declaredSize != null && declaredSize in 1L..MAX_SHARE_BYTES.toLong()) {
            declaredSize.toInt()
        } else {
            null
        }
        return try {
            val bytes = readBoundedBytes(uri, MAX_SHARE_BYTES, initialCapacity)
            if (bytes == null) {
                shareErrorPayload(name, "too_large")
            } else {
                mapOf(
                    "fileName" to name,
                    "bytes" to bytes,
                    "extraText" to extraText,
                    "error" to null
                )
            }
        } catch (_: OutOfMemoryError) {
            shareErrorPayload(name, "too_large")
        } catch (_: Throwable) {
            shareErrorPayload(name, "unreadable")
        }
    }

    private fun readBoundedBytes(uri: Uri, maxBytes: Int, initialCapacity: Int? = null): ByteArray? {
        val input = contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Could not open shared stream")
        val out = if (initialCapacity != null) {
            ByteArrayOutputStream(initialCapacity)
        } else {
            ByteArrayOutputStream()
        }
        val buf = ByteArray(65536)
        var total = 0L
        input.use { stream ->
            while (true) {
                val n = stream.read(buf)
                if (n <= 0) break
                total += n
                if (total > maxBytes) {
                    return null
                }
                out.write(buf, 0, n)
            }
        }
        return out.toByteArray()
    }

    private fun shareErrorPayload(fileName: String, error: String): Map<String, Any?> = mapOf(
        "fileName" to fileName,
        "bytes" to null,
        "extraText" to null,
        "error" to error
    )

    private fun deliverShare(payload: Map<String, Any?>) {
        runOnUiThread {
            if (isDestroyed || isFinishing) return@runOnUiThread
            val channel: MethodChannel?
            synchronized(shareLock) {
                if (dartShareReady && shareChannel != null) {
                    channel = shareChannel
                } else {
                    pendingSharePayload = payload
                    channel = null
                }
            }
            channel?.invokeMethod("onIncomingShare", payload)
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
        synchronized(shareLock) {
            shareChannel?.setMethodCallHandler(null)
            shareChannel = null
            pendingSharePayload = null
            dartShareReady = false
        }
        heicExecutor.shutdown()
        backupExecutor.shutdown()
        shareExecutor.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "com.mscskenn.dockeeper/device"
        private const val WINDOW_CHANNEL = "dockeeper/window"
        private const val HEIC_CHANNEL = "dockeeper/heic"
        private const val BACKUP_CHANNEL = "dockeeper/backup"
        private const val SHARE_CHANNEL = "dockeeper/incoming_share"
        private const val DEFAULT_SHARE_FILE_NAME = "shared.pdf"
        private const val MAX_SHARE_BYTES = 100 * 1024 * 1024
        private const val REQUEST_SAVE_BACKUP = 42801
    }
}
