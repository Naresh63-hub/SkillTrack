package com.skilltrack.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class UpdateBridge(
    private val activity: Activity,
    flutterEngine: FlutterEngine
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "com.skilltrack.app/update"
        const val EVENT_CHANNEL = "com.skilltrack.app/update_events"
        private const val MAX_REDIRECTS = 8
        private const val MIN_VALID_APK_BYTES = 100L * 1024L // 100 KB
        private const val CONNECT_TIMEOUT_MS = 15000
        private const val READ_TIMEOUT_MS = 30000
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var isDownloading = false

    @Volatile
    private var pendingApkFile: File? = null

    init {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL
        ).setMethodCallHandler(this)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL
        ).setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAppVersion" -> {
                try {
                    val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        activity.packageManager.getPackageInfo(
                            activity.packageName,
                            PackageManager.PackageInfoFlags.of(0)
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        activity.packageManager.getPackageInfo(activity.packageName, 0)
                    }
                    val versionName = info.versionName ?: "1.0.0"
                    val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode.toLong()
                    }
                    result.success(
                        mapOf(
                            "versionName" to versionName,
                            "versionCode" to versionCode
                        )
                    )
                } catch (e: Exception) {
                    result.error("VERSION_ERROR", e.message, null)
                }
            }

            "canRequestPackageInstalls" -> {
                result.success(hasInstallPermission())
            }

            "openUnknownSourcesSettings" -> {
                openUnknownAppSourcesSettings()
                result.success(true)
            }

            "downloadAndInstall" -> {
                val url = call.argument<String>("url")
                val versionName = call.argument<String>("versionName") ?: "latest"
                if (url.isNullOrBlank()) {
                    result.error("INVALID_URL", "Download URL cannot be empty.", null)
                    return
                }
                if (!url.startsWith("https://", ignoreCase = true)) {
                    result.error("INSECURE_URL", "Only HTTPS URLs are permitted for APK downloads.", null)
                    return
                }
                if (isDownloading) {
                    result.error("BUSY", "An APK download is already in progress.", null)
                    return
                }
                result.success(true)
                startDownload(url, versionName)
            }

            "installPendingApk" -> {
                val pending = pendingApkFile
                if (pending != null && pending.exists() && hasInstallPermission()) {
                    launchPackageInstaller(pending)
                    pendingApkFile = null
                    emitEvent(mapOf("event" to "complete", "path" to pending.absolutePath))
                    result.success(true)
                } else {
                    result.success(false)
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun hasInstallPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openUnknownAppSourcesSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}")
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(intent)
        }
    }

    private fun startDownload(initialUrl: String, versionName: String) {
        isDownloading = true
        emitEvent(
            mapOf(
                "event" to "progress",
                "progress" to 0,
                "downloadedBytes" to 0L,
                "totalBytes" to -1L
            )
        )

        executor.execute {
            var connection: HttpURLConnection? = null
            var tempFile: File? = null
            try {
                var currentUrl = initialUrl
                var redirects = 0

                while (true) {
                    if (!currentUrl.startsWith("https://", ignoreCase = true)) {
                        throw SecurityException("Blocked non-HTTPS redirect: $currentUrl")
                    }

                    val url = URL(currentUrl)
                    connection = (url.openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        connectTimeout = CONNECT_TIMEOUT_MS
                        readTimeout = READ_TIMEOUT_MS
                        setRequestProperty("User-Agent", "SkillTrack-Android-Updater")
                        setRequestProperty("Accept", "application/vnd.android.package-archive, application/octet-stream, */*")
                    }

                    val code = connection.responseCode
                    if (code in listOf(
                            HttpURLConnection.HTTP_MOVED_PERM,
                            HttpURLConnection.HTTP_MOVED_TEMP,
                            HttpURLConnection.HTTP_SEE_OTHER,
                            307,
                            308
                        )
                    ) {
                        val location = connection.getHeaderField("Location")
                            ?: throw IllegalStateException("Redirect missing Location header")
                        connection.disconnect()
                        redirects++
                        if (redirects > MAX_REDIRECTS) {
                            throw IllegalStateException("Too many HTTP redirects")
                        }
                        currentUrl = URL(url, location).toString()
                        continue
                    }

                    if (code !in 200..299) {
                        throw IllegalStateException("Server returned HTTP $code")
                    }

                    val contentType = (connection.contentType ?: "").lowercase()
                    if (contentType.contains("text/html")) {
                        throw IllegalStateException("Download URL returned an HTML page instead of an APK.")
                    }
                    break
                }

                val totalBytes = connection!!.contentLengthLong
                val downloadsDir = activity.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                    ?: activity.cacheDir

                // Clean up older APK files to avoid storage bloat
                downloadsDir.listFiles()?.forEach { file ->
                    if (file.name.startsWith("SkillTrack-") && file.name.endsWith(".apk")) {
                        file.delete()
                    }
                }

                val sanitizedVersion = versionName.replace(Regex("[^a-zA-Z0-9._-]"), "")
                val finalName = if (sanitizedVersion.isNotEmpty()) {
                    "SkillTrack-v$sanitizedVersion.apk"
                } else {
                    "SkillTrack-latest.apk"
                }
                tempFile = File(downloadsDir, "$finalName.part")
                val targetFile = File(downloadsDir, finalName)

                connection.inputStream.use { input ->
                    FileOutputStream(tempFile).use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var bytesRead: Int
                        var downloaded = 0L
                        var lastEmitTime = 0L
                        var lastPct = -1

                        while (input.read(buffer).also { bytesRead = it } != -1) {
                            output.write(buffer, 0, bytesRead)
                            downloaded += bytesRead

                            val now = System.currentTimeMillis()
                            val pct = if (totalBytes > 0) {
                                ((downloaded * 100) / totalBytes).toInt().coerceIn(0, 100)
                            } else {
                                -1
                            }

                            if (pct != lastPct || now - lastEmitTime >= 150) {
                                lastPct = pct
                                lastEmitTime = now
                                emitEvent(
                                    mapOf(
                                        "event" to "progress",
                                        "progress" to if (pct >= 0) pct else 0,
                                        "downloadedBytes" to downloaded,
                                        "totalBytes" to totalBytes
                                    )
                                )
                            }
                        }
                        output.flush()
                    }
                }

                if (tempFile.length() < MIN_VALID_APK_BYTES) {
                    tempFile.delete()
                    throw IllegalStateException("Downloaded file is too small (${tempFile.length()} bytes) to be a valid APK.")
                }

                if (targetFile.exists()) {
                    targetFile.delete()
                }
                if (!tempFile.renameTo(targetFile)) {
                    tempFile.copyTo(targetFile, overwrite = true)
                    tempFile.delete()
                }

                pendingApkFile = targetFile

                mainHandler.post {
                    isDownloading = false
                    if (!hasInstallPermission()) {
                        emitEvent(
                            mapOf(
                                "event" to "permission_needed",
                                "path" to targetFile.absolutePath
                            )
                        )
                        openUnknownAppSourcesSettings()
                    } else {
                        launchPackageInstaller(targetFile)
                        pendingApkFile = null
                        emitEvent(
                            mapOf(
                                "event" to "complete",
                                "path" to targetFile.absolutePath
                            )
                        )
                    }
                }
            } catch (e: Exception) {
                tempFile?.delete()
                mainHandler.post {
                    isDownloading = false
                    emitEvent(
                        mapOf(
                            "event" to "error",
                            "message" to (e.message ?: "APK download failed")
                        )
                    )
                }
            } finally {
                connection?.disconnect()
            }
        }
    }

    private fun launchPackageInstaller(apkFile: File) {
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            apkFile
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
    }

    private fun emitEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}
