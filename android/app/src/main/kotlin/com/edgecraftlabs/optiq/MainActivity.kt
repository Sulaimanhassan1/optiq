package com.edgecraftlabs.optiq

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val previewWorker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "optiq/pdf-preview")
            .setMethodCallHandler { call, result ->
                if (call.method != "renderPage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val args = call.arguments as? Map<*, *>
                val bytes = args?.get("pdf") as? ByteArray
                val index = args?.get("page") as? Int
                if (bytes == null || bytes.isEmpty() || bytes.size > 24 * 1024 * 1024 ||
                    index == null || index < 0
                ) {
                    result.error("invalid_preview", "Invalid PDF preview request.", null)
                    return@setMethodCallHandler
                }
                try {
                    previewWorker.execute {
                        val page = try {
                            renderPage(bytes, index)
                        } catch (_: Exception) {
                            null
                        }
                        runOnUiThread {
                            if (page == null) {
                                result.error("preview_failed", "Unable to render this PDF page.", null)
                            } else {
                                result.success(page)
                            }
                        }
                    }
                } catch (_: RejectedExecutionException) {
                    result.error("preview_failed", "PDF preview is unavailable.", null)
                }
            }
    }

    private fun renderPage(bytes: ByteArray, index: Int): Map<String, Any>? {
        val backing = File.createTempFile("optiq-preview-", ".tmp", cacheDir)
        var descriptor: ParcelFileDescriptor? = null
        try {
            val opened = ParcelFileDescriptor.open(backing, ParcelFileDescriptor.MODE_READ_WRITE)
            descriptor = opened
            // Remove the filesystem name before any plaintext enters the file.
            // The open descriptor remains seekable for the platform renderer.
            if (!backing.delete()) throw IOException("Preview staging unavailable.")
            ParcelFileDescriptor.AutoCloseOutputStream(
                ParcelFileDescriptor.dup(opened.fileDescriptor)
            ).use { it.write(bytes) }
            Os.lseek(opened.fileDescriptor, 0, OsConstants.SEEK_SET)

            val pdf = PdfRenderer(opened)
            descriptor = null // PdfRenderer now owns it.
            pdf.use {
                if (index >= pdf.pageCount) return null
                pdf.openPage(index).use { page ->
                    val scale = 1440f / max(page.width, page.height).coerceAtLeast(1)
                    val width = (page.width * scale).roundToInt().coerceAtLeast(1)
                    val height = (page.height * scale).roundToInt().coerceAtLeast(1)
                    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        val matrix = Matrix().apply { setScale(scale, scale) }
                        page.render(bitmap, null, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val output = ByteArrayOutputStream()
                        if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) return null
                        return mapOf("png" to output.toByteArray(), "pageCount" to pdf.pageCount)
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        } finally {
            try {
                descriptor?.close()
            } finally {
                // If opening or unlinking failed, any remaining file is empty.
                backing.delete()
            }
        }
    }

    override fun onDestroy() {
        previewWorker.shutdown()
        super.onDestroy()
    }
}
