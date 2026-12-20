package com.cupsweb.cups_web_app

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationChannelGroup
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsIntent
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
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
        private const val REQ_POST_NOTIFICATIONS = 4103
        private const val PREFS_NAME = "cups_web_native_prefs"
        private const val KEY_NOTIF_PERMISSION_ASKED = "notif_permission_asked"
        private const val NOTIF_GROUP_ID = "cups_web_tasks"
        private const val LEGACY_NOTIF_CHANNEL_ID = "cups_web_jobs"
        private const val CHANNEL_PRINT_COMPLETED = "cups_print_completed"
        private const val CHANNEL_PRINT_FAILED = "cups_print_failed"
        private const val CHANNEL_PRINT_SUBMITTED = "cups_print_submitted"
        private const val CHANNEL_SCAN_COMPLETED = "cups_scan_completed"
        private val VALID_CHANNELS = setOf(
            CHANNEL_PRINT_COMPLETED,
            CHANNEL_PRINT_FAILED,
            CHANNEL_PRINT_SUBMITTED,
            CHANNEL_SCAN_COMPLETED
        )
    }

    private var shareEventSink: EventChannel.EventSink? = null
    private var shortcutEventSink: EventChannel.EventSink? = null
    private val pendingSharedFiles = mutableListOf<Map<String, Any>>()
    private var pendingShortcutAction: String? = null

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingCameraResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private var pendingNotifPermissionResult: MethodChannel.Result? = null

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

            "openInAppBrowser" -> {
                val url = call.argument<String>("url") ?: ""
                val toolbarColor = call.argument<Number>("toolbarColor")?.toInt()
                result.success(launchInAppBrowser(url, toolbarColor))
            }

            "openDownloadsFolder" -> {
                result.success(openDownloadsFolder())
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

            "getNotificationPermissionStatus" -> {
                result.success(queryNotificationPermissionStatus())
            }

            "requestNotificationPermission" -> {
                requestNotificationPermission(result)
            }

            "openNotificationSettings" -> {
                val channelId = call.argument<String>("channelId")
                result.success(openAppNotificationSettings(channelId))
            }

            "showNotification" -> {
                val id = call.argument<Int>("id") ?: 1001
                val title = call.argument<String>("title") ?: "CUPS Web"
                val body = call.argument<String>("body") ?: ""
                val channelId = call.argument<String>("channelId") ?: CHANNEL_PRINT_COMPLETED
                postNotification(id, title, body, channelId)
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

    /**
     * Opens the public Downloads folder in the system file manager. When logs
     * were exported to Downloads/CUPS-Web, that folder is opened directly.
     */
    private fun openDownloadsFolder(): Boolean {
        val candidates = mutableListOf<Intent>()
        try {
            @Suppress("DEPRECATION")
            val appFolder = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "CUPS-Web"
            )
            if (appFolder.exists()) {
                candidates.add(
                    Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(
                            DocumentsContract.buildDocumentUri(
                                "com.android.externalstorage.documents",
                                "primary:Download/CUPS-Web"
                            ),
                            "vnd.android.document/directory"
                        )
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                )
            }
        } catch (_: Exception) {
        }
        candidates.add(
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(
                    DocumentsContract.buildDocumentUri(
                        "com.android.externalstorage.documents",
                        "primary:Download"
                    ),
                    "vnd.android.document/directory"
                )
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        )
        for (intent in candidates) {
            try {
                if (intent.resolveActivity(packageManager) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Exception) {
            }
        }
        return false
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val callback = pendingNotifPermissionResult
            pendingNotifPermissionResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            callback?.success(granted && NotificationManagerCompat.from(this).areNotificationsEnabled())
        }
    }

    private fun launchInAppBrowser(url: String, toolbarColor: Int?): Boolean {
        val uri = try {
            Uri.parse(url)
        } catch (_: Exception) {
            return false
        }
        val scheme = uri.scheme?.lowercase()
        if (scheme != "http" && scheme != "https") return false
        return try {
            val builder = CustomTabsIntent.Builder()
                .setShowTitle(true)
                .setUrlBarHidingEnabled(true)
                .setShareState(CustomTabsIntent.SHARE_STATE_ON)
            if (toolbarColor != null) {
                val colors = CustomTabColorSchemeParams.Builder()
                    .setToolbarColor(toolbarColor)
                    .build()
                builder.setDefaultColorSchemeParams(colors)
            }
            builder.build().launchUrl(this, uri)
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri))
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun queryNotificationPermissionStatus(): Map<String, Any> {
        val systemEnabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
        val runtimeGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
        val canRequest = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !runtimeGranted) {
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val askedBefore = prefs.getBoolean(KEY_NOTIF_PERMISSION_ASKED, false)
            !askedBefore || ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            )
        } else {
            false
        }
        return mapOf(
            "granted" to (systemEnabled && runtimeGranted),
            "systemEnabled" to systemEnabled,
            "canRequest" to canRequest,
            "supportsChannels" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
        )
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
            return
        }
        if (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
            return
        }
        if (pendingNotifPermissionResult != null) {
            result.success(false)
            return
        }
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_NOTIF_PERMISSION_ASKED, true)
            .apply()
        pendingNotifPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQ_POST_NOTIFICATIONS
        )
    }

    private fun openAppNotificationSettings(channelId: String?): Boolean {
        val intents = mutableListOf<Intent>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (!channelId.isNullOrBlank() && channelId in VALID_CHANNELS) {
                intents.add(
                    Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                    }
                )
            }
            intents.add(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            )
        }
        intents.add(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null)
            )
        )
        for (intent in intents) {
            try {
                startActivity(intent)
                return true
            } catch (_: Exception) {
                // Try next fallback intent.
            }
        }
        return false
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.deleteNotificationChannel(LEGACY_NOTIF_CHANNEL_ID)
            nm.createNotificationChannelGroup(
                NotificationChannelGroup(NOTIF_GROUP_ID, "任务通知")
            )
            val channels = listOf(
                NotificationChannel(
                    CHANNEL_PRINT_COMPLETED,
                    "打印完成",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "打印任务完成时发送通知"
                    group = NOTIF_GROUP_ID
                },
                NotificationChannel(
                    CHANNEL_PRINT_FAILED,
                    "打印异常",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "打印失败或任务被取消时发送通知"
                    group = NOTIF_GROUP_ID
                },
                NotificationChannel(
                    CHANNEL_PRINT_SUBMITTED,
                    "任务提交",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "打印任务提交至服务器时发送通知"
                    group = NOTIF_GROUP_ID
                },
                NotificationChannel(
                    CHANNEL_SCAN_COMPLETED,
                    "扫描完成",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "扫描任务完成时发送通知"
                    group = NOTIF_GROUP_ID
                }
            )
            nm.createNotificationChannels(channels)
        }
    }

    private fun postNotification(id: Int, title: String, body: String, channelId: String) {
        if (!NotificationManagerCompat.from(this).areNotificationsEnabled()) {
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
        }
        val targetChannel = if (channelId in VALID_CHANNELS) channelId else CHANNEL_PRINT_COMPLETED
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val contentIntent = PendingIntent.getActivity(this, id, launchIntent, pendingFlags)

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, targetChannel)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(contentIntent)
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
