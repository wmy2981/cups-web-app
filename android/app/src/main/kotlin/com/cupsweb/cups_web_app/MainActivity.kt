package com.cupsweb.cups_web_app

import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.HapticFeedbackConstants
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterActivity() {
    companion object {
        private const val BRIDGE_CHANNEL = "com.cupsweb.cups_web_app/bridge"
        private const val SHARE_EVENT_CHANNEL = "com.cupsweb.cups_web_app/share_events"
        private const val SHORTCUT_EVENT_CHANNEL = "com.cupsweb.cups_web_app/shortcut_events"
        private const val REQ_PICK_FILES = 4101
        private const val REQ_CAPTURE_PHOTO = 4102
        private const val NOTIF_CHANNEL_ID = "cups_web_jobs"
    }

    private var shareEventSink: EventChannel.EventSink? = null
    private var shortcutEventSink: EventChannel.EventSink? = null
    private val pendingSharedFiles = mutableListOf<Map<String, Any>>()
    private var pendingShortcutAction: String? = null

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingCameraResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensureNotificationChannel()
        handleIncomingIntent(intent, isInitial = true)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, isInitial = false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BRIDGE_CHANNEL)
            .setMethodCallHandler { call, result -> handleMethodCall(call, result) }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    shareEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    shareEventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SHORTCUT_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    shortcutEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    shortcutEventSink = null
                }
            })
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInitialSharedFiles" -> {
                val copy = pendingSharedFiles.toList()
                pendingSharedFiles.clear()
                result.success(copy)
            }

            "getInitialShortcutAction" -> {
                val action = pendingShortcutAction
                pendingShortcutAction = null
                result.success(action)
            }

            "pickFiles" -> {
                if (pendingPickResult != null) {
                    result.error("BUSY", "File picker already open", null)
                    return
                }
                val allowMultiple = call.argument<Boolean>("allowMultiple") ?: true
                val mimeTypes = call.argument<List<String>>("mimeTypes") ?: listOf("*/*")
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = if (mimeTypes.size == 1) mimeTypes.first() else "*/*"
                    if (mimeTypes.size > 1) {
                        putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
                    }
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, allowMultiple)
                }
                pendingPickResult = result
                startActivityForResult(intent, REQ_PICK_FILES)
            }

            "capturePhoto" -> {
                if (pendingCameraResult != null) {
                    result.error("BUSY", "Camera already open", null)
                    return
                }
                val dir = File(cacheDir, "camera_captures").apply { mkdirs() }
                val photoFile = File(dir, "photo_${System.currentTimeMillis()}.jpg")
                val uri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    photoFile
                )
                val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                    putExtra(MediaStore.EXTRA_OUTPUT, uri)
                    addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                }
                if (intent.resolveActivity(packageManager) == null) {
                    result.success(null)
                    return
                }
                pendingCameraFile = photoFile
                pendingCameraResult = result
                startActivityForResult(intent, REQ_CAPTURE_PHOTO)
            }

            "getDynamicSeedColor" -> {
                result.success(readSystemDynamicSeedColor())
            }

            "getAppStorageDir" -> {
                result.success(filesDir.absolutePath)
            }

            "saveFileToDownloads" -> {
                val filename = call.argument<String>("filename") ?: "download.bin"
                val bytes = call.argument<ByteArray>("bytes")
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                if (bytes == null) {
                    result.success(null)
                    return
                }
                result.success(saveToDownloads(filename, bytes, mimeType))
            }

            "shareFile" -> {
                val filename = call.argument<String>("filename") ?: "file.bin"
                val bytes = call.argument<ByteArray>("bytes")
                val mimeType = call.argument<String>("mimeType") ?: "*/*"
                if (bytes == null) {
                    result.success(false)
                    return
                }
                result.success(exportAndLaunch(filename, bytes, mimeType, share = true))
            }

            "openFile" -> {
                val filename = call.argument<String>("filename") ?: "file.bin"
                val bytes = call.argument<ByteArray>("bytes")
                val mimeType = call.argument<String>("mimeType") ?: "*/*"
                if (bytes == null) {
                    result.success(false)
                    return
                }
                result.success(exportAndLaunch(filename, bytes, mimeType, share = false))
            }

            "openUrl" -> {
                val url = call.argument<String>("url") ?: ""
                if (url.isBlank()) {
                    result.success(false)
                    return
                }
                try {
                    val viewIntent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    startActivity(viewIntent)
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }

            "setKeepScreenOn" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                runOnUiThread {
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                result.success(null)
            }

            "showNotification" -> {
                val id = call.argument<Int>("id") ?: 1001
                val title = call.argument<String>("title") ?: "CUPS Web"
                val body = call.argument<String>("body") ?: ""
                postNotification(id, title, body)
                result.success(null)
            }

            "performHaptic" -> {
                val type = call.argument<String>("type") ?: "light"
                result.success(triggerNativeHaptic(type))
            }

            "getDeviceBridgeInfo" -> {
                result.success(
                    mapOf(
                        "platform" to "Android",
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "dynamicColorSupported" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S),
                        "cleartextHttpEnabled" to true,
                        "shortcutsSupported" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N_MR1),
                        "notificationsSupported" to true
                    )
                )
            }

            else -> result.notImplemented()
        }
    }

    private fun handleIncomingIntent(intent: Intent?, isInitial: Boolean) {
        if (intent == null) return
        val action = intent.action ?: return

        // App Shortcuts
        if (action == "com.cupsweb.cups_web_app.SHORTCUT") {
            val shortcutAction = intent.getStringExtra("shortcut_action")
            if (!shortcutAction.isNullOrBlank()) {
                if (!isInitial && shortcutEventSink != null) {
                    shortcutEventSink?.success(shortcutAction)
                } else {
                    pendingShortcutAction = shortcutAction
                }
            }
            return
        }

        val uris = mutableListOf<Uri>()
        var source = "share"
        when (action) {
            Intent.ACTION_SEND -> {
                extractStreamUri(intent)?.let { uris.add(it) }
                // Also support sharing plain text (create a .txt file in print queue!)
                if (uris.isEmpty()) {
                    val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
                    if (!sharedText.isNullOrBlank()) {
                        val entry = saveSharedTextToQueue(sharedText)
                        if (entry != null) {
                            deliverSharedFiles(listOf(entry), isInitial)
                            return
                        }
                    }
                }
            }

            Intent.ACTION_SEND_MULTIPLE -> {
                val list = extractStreamUriList(intent)
                if (list != null) uris.addAll(list)
            }

            Intent.ACTION_VIEW -> {
                source = "view"
                intent.data?.let { uris.add(it) }
            }
        }

        if (uris.isEmpty()) return
        val staged = uris.mapNotNull { copyUriToQueue(it, source) }
        if (staged.isNotEmpty()) {
            deliverSharedFiles(staged, isInitial)
        }
    }

    private fun deliverSharedFiles(files: List<Map<String, Any>>, isInitial: Boolean) {
        if (!isInitial && shareEventSink != null) {
            runOnUiThread { shareEventSink?.success(files) }
        } else {
            pendingSharedFiles.addAll(files)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractStreamUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    @Suppress("DEPRECATION")
    private fun extractStreamUriList(intent: Intent): ArrayList<Uri>? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_PICK_FILES -> {
                val callback = pendingPickResult
                pendingPickResult = null
                if (callback == null) return
                if (resultCode != Activity.RESULT_OK || data == null) {
                    callback.success(emptyList<Map<String, Any>>())
                    return
                }
                val uris = mutableListOf<Uri>()
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        clip.getItemAt(i)?.uri?.let { uris.add(it) }
                    }
                } else {
                    data.data?.let { uris.add(it) }
                }
                val staged = uris.mapNotNull { copyUriToQueue(it, "picker") }
                callback.success(staged)
            }

            REQ_CAPTURE_PHOTO -> {
                val callback = pendingCameraResult
                val photoFile = pendingCameraFile
                pendingCameraResult = null
                pendingCameraFile = null
                if (callback == null) return
                if (resultCode != Activity.RESULT_OK || photoFile == null || !photoFile.exists()) {
                    callback.success(null)
                    return
                }
                val queueDir = File(filesDir, "print_queue").apply { mkdirs() }
                val dest = File(queueDir, photoFile.name)
                photoFile.copyTo(dest, overwrite = true)
                photoFile.delete()
                callback.success(
                    mapOf(
                        "path" to dest.absolutePath,
                        "filename" to dest.name,
                        "mimeType" to "image/jpeg",
                        "sizeBytes" to dest.length(),
                        "source" to "camera"
                    )
                )
            }
        }
    }

    private fun saveSharedTextToQueue(text: String): Map<String, Any>? {
        return try {
            val queueDir = File(filesDir, "print_queue").apply { mkdirs() }
            val filename = "shared_note_${System.currentTimeMillis()}.txt"
            val dest = File(queueDir, filename)
            dest.writeText(text, Charsets.UTF_8)
            mapOf(
                "path" to dest.absolutePath,
                "filename" to filename,
                "mimeType" to "text/plain",
                "sizeBytes" to dest.length(),
                "source" to "share"
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun copyUriToQueue(uri: Uri, source: String): Map<String, Any>? {
        return try {
            val mimeType = contentResolver.getType(uri) ?: guessMimeFromUri(uri)
            val displayName = resolveDisplayName(uri, mimeType)
            val safeName = displayName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
            val queueDir = File(filesDir, "print_queue").apply { mkdirs() }
            val dest = File(queueDir, "${UUID.randomUUID().toString().take(8)}_$safeName")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(dest).use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            mapOf(
                "path" to dest.absolutePath,
                "filename" to displayName,
                "mimeType" to mimeType,
                "sizeBytes" to dest.length(),
                "source" to source
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveDisplayName(uri: Uri, mimeType: String): String {
        if (uri.scheme == "content") {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val name = cursor.getString(idx)
                            if (!name.isNullOrBlank()) return name
                        }
                    }
                }
        }
        val last = uri.lastPathSegment?.substringAfterLast('/')
        if (!last.isNullOrBlank()) return last
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType) ?: "bin"
        return "shared_${System.currentTimeMillis()}.$ext"
    }

    private fun guessMimeFromUri(uri: Uri): String {
        val ext = MimeTypeMap.getFileExtensionFromUrl(uri.toString())
        if (!ext.isNullOrBlank()) {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext.lowercase())?.let { return it }
        }
        return "application/octet-stream"
    }

    private fun readSystemDynamicSeedColor(): Int? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return try {
                ContextCompat.getColor(this, android.R.color.system_accent1_500)
            } catch (_: Exception) {
                null
            }
        }
        return null
    }

    private fun saveToDownloads(filename: String, bytes: ByteArray, mimeType: String): String? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, filename)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/CUPS-Web")
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: return null
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return null
                "Downloads/CUPS-Web/$filename"
            } else {
                @Suppress("DEPRECATION")
                val dir = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "CUPS-Web"
                ).apply { mkdirs() }
                val out = File(dir, filename)
                out.writeBytes(bytes)
                out.absolutePath
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun exportAndLaunch(
        filename: String,
        bytes: ByteArray,
        mimeType: String,
        share: Boolean
    ): Boolean {
        return try {
            val exportDir = File(cacheDir, "shared_export").apply { mkdirs() }
            val safe = filename.replace(Regex("[\\\\/:*?\"<>|]"), "_")
            val file = File(exportDir, safe)
            file.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                file
            )
            val targetIntent = if (share) {
                Intent(Intent.ACTION_SEND).apply {
                    type = mimeType
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }.let { Intent.createChooser(it, filename) }
            } else {
                Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, mimeType)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }
            startActivity(targetIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                NOTIF_CHANNEL_ID,
                "打印与扫描状态通知",
                NotificationManager.IMPORTANCE_DEFAULT
            )
            nm.createNotificationChannel(channel)
        }
    }

    private fun postNotification(id: Int, title: String, body: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    android.Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
        }
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, NOTIF_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .build()
        nm.notify(id, notification)
    }

    private fun triggerNativeHaptic(type: String): Boolean {
        val view = window?.decorView ?: return false
        val constant = when (type) {
            "selection" -> HapticFeedbackConstants.CLOCK_TICK
            "light" -> HapticFeedbackConstants.KEYBOARD_TAP
            "medium" -> HapticFeedbackConstants.CONTEXT_CLICK
            "heavy" -> HapticFeedbackConstants.LONG_PRESS
            "success" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                HapticFeedbackConstants.CONFIRM
            } else {
                HapticFeedbackConstants.CONTEXT_CLICK
            }
            "warning", "error" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                HapticFeedbackConstants.REJECT
            } else {
                HapticFeedbackConstants.LONG_PRESS
            }
            else -> HapticFeedbackConstants.KEYBOARD_TAP
        }
        return view.performHapticFeedback(constant)
    }
}
