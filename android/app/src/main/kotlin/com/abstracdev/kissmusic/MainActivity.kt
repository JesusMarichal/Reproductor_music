package com.abstracdev.kissmusic

import android.content.ContentValues
import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import android.app.RecoverableSecurityException
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File

// Extiende AudioServiceActivity para que audio_service comparta correctamente
// el FlutterEngine entre la Activity y el servicio en segundo plano.
class MainActivity : AudioServiceActivity() {
    private var pendingDelete: Result? = null
    private var pendingDeleteId: Long? = null
    private val deleteRequestCode = 4102
    private val writePermissionRequestCode = 4103
    private var pendingPermissionDelete: Pair<Long, Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kissmusic/media_store")
            .setMethodCallHandler { call, result ->
                if (call.method == "deleteAudio") {
                    val id = call.argument<String>("id")?.toLongOrNull()
                    if (id == null) {
                        result.error("INVALID_INPUT", "ID de canción inválido.", null)
                    } else {
                        deleteAudio(id, result)
                    }
                    return@setMethodCallHandler
                }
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

    private fun deleteAudio(id: Long, result: Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
            if (pendingPermissionDelete != null) {
                result.error("DELETE_BUSY", "Ya hay una eliminación pendiente.", null)
                return
            }
            pendingPermissionDelete = id to result
            requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), writePermissionRequestCode)
            return
        }
        if (pendingDelete != null) {
            result.error("DELETE_BUSY", "Ya hay una eliminación pendiente.", null)
            return
        }
        val uri = android.content.ContentUris.withAppendedId(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                pendingDelete = result
                val request = MediaStore.createDeleteRequest(contentResolver, listOf(uri))
                startIntentSenderForResult(request.intentSender, deleteRequestCode, null, 0, 0, 0)
            } else {
                result.success(contentResolver.delete(uri, null, null) > 0)
            }
        } catch (error: RecoverableSecurityException) {
            try {
                pendingDelete = result
                pendingDeleteId = id
                startIntentSenderForResult(
                    error.userAction.actionIntent.intentSender, deleteRequestCode, null, 0, 0, 0
                )
            } catch (launchError: Exception) {
                pendingDelete = null
                pendingDeleteId = null
                result.error("DELETE_FAILED", launchError.message, null)
            }
        } catch (error: Exception) {
            pendingDelete = null
            result.error("DELETE_FAILED", error.message, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == writePermissionRequestCode) {
            val pending = pendingPermissionDelete
            pendingPermissionDelete = null
            if (pending != null) {
                if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
                    deleteAudio(pending.first, pending.second)
                } else {
                    pending.second.success(false)
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == deleteRequestCode) {
            val result = pendingDelete
            val id = pendingDeleteId
            pendingDelete = null
            pendingDeleteId = null
            if (resultCode != RESULT_OK) {
                result?.success(false)
            } else if (id != null) {
                try {
                    val uri = android.content.ContentUris.withAppendedId(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id
                    )
                    result?.success(contentResolver.delete(uri, null, null) > 0)
                } catch (error: Exception) {
                    result?.error("DELETE_FAILED", error.message, null)
                }
            } else {
                result?.success(true)
            }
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
