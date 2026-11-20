package com.mscskenn.dockeeper_spike

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.os.Build
import androidx.heifwriter.HeifWriter
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// biometric_storage requires FlutterFragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dkspike/log")
            .setMethodCallHandler { call, result ->
                if (call.method == "log") {
                    android.util.Log.i("DKSPIKE", call.arguments as String)
                    result.success(null)
                } else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dkspike/heic")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Args: width, height. Draws a synthetic gradient bitmap, writes it as HEIC
                    // with HeifWriter, decodes it with ImageDecoder, returns a report map and
                    // the HEIC bytes (so Dart can try opencv imdecode on them).
                    "heicRoundTrip" -> Thread {
                        val report = HashMap<String, Any?>()
                        try {
                            val w = (call.argument<Int>("width") ?: 640)
                            val h = (call.argument<Int>("height") ?: 480)
                            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                            val px = IntArray(w * h)
                            for (y in 0 until h) for (x in 0 until w) {
                                px[y * w + x] = (0xFF shl 24) or ((x * 255 / w) shl 16) or ((y * 255 / h) shl 8) or 128
                            }
                            bmp.setPixels(px, 0, w, 0, 0, w, h)
                            val f = File(cacheDir, "dkspike_test.heic")
                            try {
                                val writer = HeifWriter.Builder(f.absolutePath, w, h, HeifWriter.INPUT_MODE_BITMAP)
                                    .setQuality(90).build()
                                writer.start()
                                writer.addBitmap(bmp)
                                writer.stop(10000)
                                writer.close()
                                report["heifWriter"] = "ok, ${f.length()} bytes"
                            } catch (e: Throwable) {
                                report["heifWriter"] = "FAILED: $e"
                            }
                            if (f.exists() && f.length() > 0) {
                                val bytes = f.readBytes()
                                report["heicBytes"] = bytes
                                try {
                                    val src = ImageDecoder.createSource(f)
                                    val dec = ImageDecoder.decodeBitmap(src)
                                    report["imageDecoder"] = "ok ${dec.width}x${dec.height}"
                                } catch (e: Throwable) {
                                    report["imageDecoder"] = "FAILED: $e"
                                }
                                try {
                                    val dec2 = BitmapFactory.decodeFile(f.absolutePath)
                                    report["bitmapFactory"] = if (dec2 != null) "ok ${dec2.width}x${dec2.height}" else "returned null"
                                } catch (e: Throwable) {
                                    report["bitmapFactory"] = "FAILED: $e"
                                }
                            }
                            report["sdk"] = Build.VERSION.SDK_INT
                            f.delete()
                        } catch (e: Throwable) {
                            report["error"] = e.toString()
                        }
                        runOnUiThread { result.success(report) }
                    }.start()
                    else -> result.notImplemented()
                }
            }
    }
}
