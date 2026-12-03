package com.altverse.app

import android.content.ContentValues
import android.Manifest
import android.content.pm.PackageManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val MEDIA_CHANNEL = "com.altverse.app/media_saver"
        private const val SAVE_PERMISSION_REQUEST = 401
    }
    private var pendingMediaSave: Triple<ByteArray, String, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "altverse_high_importance", "Notifikasi Altverse", NotificationManager.IMPORTANCE_HIGH
            ).apply { enableVibration(true) }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "savePngToGallery") {
                    val bytes = call.argument<ByteArray>("bytes")
                    val filename = call.argument<String>("filename") ?: "qris_altverse.png"
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("INVALID_ARGS", "Missing PNG bytes", null)
                        return@setMethodCallHandler
                    }
                    val safeFilename = File(filename).name
                    if (safeFilename.isBlank() || !safeFilename.endsWith(".png", ignoreCase = true)) {
                        result.error("INVALID_ARGS", "Invalid PNG filename", null)
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                        checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                        if (pendingMediaSave != null) {
                            result.error("SAVE_BUSY", "A save is already pending", null)
                            return@setMethodCallHandler
                        }
                        pendingMediaSave = Triple(bytes, safeFilename, result)
                        requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), SAVE_PERMISSION_REQUEST)
                        return@setMethodCallHandler
                    }
                    completeMediaSave(bytes, safeFilename, result)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != SAVE_PERMISSION_REQUEST) return
        val (bytes, name, result) = pendingMediaSave ?: return
        pendingMediaSave = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            completeMediaSave(bytes, name, result)
        } else {
            result.error("STORAGE_PERMISSION", "Izinkan akses penyimpanan untuk menyimpan gambar.", null)
        }
    }

    private fun completeMediaSave(bytes: ByteArray, filename: String, result: MethodChannel.Result) {
        val savedPath = savePngToPicturesOrDownloads(bytes, filename)
        if (savedPath != null) result.success(savedPath)
        else result.error("SAVE_FAILED", "Gambar tidak dapat disimpan.", null)
    }

    private fun savePngToPicturesOrDownloads(bytes: ByteArray, filename: String): String? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, filename)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Altverse")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val resolver = applicationContext.contentResolver
                val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return null
                resolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return null
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                "Galeri/Pictures/Altverse/$filename"
            } else {
                val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                if (!dir.exists()) dir.mkdirs()
                val outFile = File(dir, filename)
                FileOutputStream(outFile).use { it.write(bytes) }
                outFile.absolutePath
            }
        } catch (_: Exception) {
            null
        }
    }
}


