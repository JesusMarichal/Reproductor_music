package com.example.reproductor_music

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Extiende AudioServiceActivity para que audio_service comparta correctamente
// el FlutterEngine entre la Activity y el servicio en segundo plano.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kissmusic/media_store")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveAudio") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                val mimeType = call.argument<String>("mimeType") ?: "audio/mpeg"
                if (path.isNullOrBlank() || name.isNullOrBlank()) {
                    result.error("INVALID_INPUT", "Falta el archivo o su nombre.", null)
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        val uri = saveAudio(File(path), name, mimeType)
                        runOnUiThread { result.success(uri) }
                    } catch (error: Exception) {
                        runOnUiThread {
                            result.error("SAVE_FAILED", error.message ?: "No se pudo guardar el audio.", null)
                        }
                    }
                }.start()
            }
    }

    private fun saveAudio(source: File, name: String, mimeType: String): String {
        if (!source.isFile || source.length() == 0L) {
            throw IllegalArgumentException("El archivo de audio está vacío.")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, name)
                put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
                put(MediaStore.Audio.Media.RELATIVE_PATH, "Music/KISS")
                put(MediaStore.Audio.Media.IS_PENDING, 1)
                put(MediaStore.Audio.Media.IS_MUSIC, 1)
            }
            val uri = contentResolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("No se pudo crear el archivo de música.")
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    source.inputStream().use { input -> input.copyTo(output) }
                } ?: throw IllegalStateException("No se pudo escribir el archivo de música.")
                contentResolver.update(uri, ContentValues().apply {
                    put(MediaStore.Audio.Media.IS_PENDING, 0)
                }, null, null)
                return uri.toString()
            } catch (error: Exception) {
                contentResolver.delete(uri, null, null)
                throw error
            }
        }

        val directory = getExternalFilesDir(Environment.DIRECTORY_MUSIC)
            ?: throw IllegalStateException("No hay almacenamiento de música disponible.")
        directory.mkdirs()
        val target = File(directory, name)
        source.copyTo(target, overwrite = true)
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), arrayOf(mimeType), null)
        return target.toURI().toString()
    }
}
