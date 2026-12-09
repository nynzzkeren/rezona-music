package com.aetherani.aether_ani

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.aetherani/system_pip_island"
        private const val REQ_PICK_GALLERY_MEDIA = 4419
    }

    private var channel: MethodChannel? = null
    private var pendingGalleryResult: MethodChannel.Result? = null
    private var pendingMediaPrefix: String = "media"

    private var hasActiveVideo: Boolean = false
    private var activeTitle: String = ""
    private var activeStudio: String = ""
    private var activeCoverUrl: String = ""
    private var activeEpisode: String = ""
    private var activeStreamUrl: String = ""
    private var activeOfflinePath: String = ""
    private var activePositionMs: Int = 0
    private var activeIsPlaying: Boolean = false
    private var activePlaylistJson: String = "[]"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val mc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        channel = mc

        mc.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasOverlayPermission" -> {
                    val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        Settings.canDrawOverlays(this)
                    } else {
                        true
                    }
                    result.success(granted)
                }

                "requestOverlayPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                    }
                    result.success(true)
                }

                "pickGalleryMedia" -> {
                    if (pendingGalleryResult != null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    pendingGalleryResult = result
                    val argMap = call.arguments as? Map<*, *>
                    pendingMediaPrefix = (argMap?.get("prefix") as? String) ?: "media"
                    try {
                        val pickIntent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("image/gif", "image/jpeg", "image/png", "image/webp")
                            )
                        }
                        startActivityForResult(
                            Intent.createChooser(pickIntent, "Pilih Gambar atau GIF"),
                            REQ_PICK_GALLERY_MEDIA
                        )
                    } catch (_: Throwable) {
                        pendingGalleryResult = null
                        result.success(null)
                    }
                }

                "updatePlaybackState" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args != null) {
                        hasActiveVideo = (args["hasActiveVideo"] as? Boolean) ?: false
                        activeTitle = (args["title"] as? String) ?: ""
                        activeStudio = (args["studio"] as? String) ?: ""
                        activeCoverUrl = (args["coverUrl"] as? String) ?: ""
                        activeEpisode = (args["episode"] as? String) ?: ""
                        activeStreamUrl = (args["streamUrl"] as? String) ?: ""
                        activeOfflinePath = (args["offlineFilePath"] as? String) ?: ""
                        activePositionMs = (args["positionMs"] as? Number)?.toInt() ?: 0
                        activeIsPlaying = (args["isPlaying"] as? Boolean) ?: false
                        activePlaylistJson = (args["playlistJson"] as? String) ?: "[]"
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_GALLERY_MEDIA) {
            val cb = pendingGalleryResult
            pendingGalleryResult = null
            if (cb == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }

            val uri = data.data!!
            try {
                val mime = (contentResolver.getType(uri) ?: "").lowercase()
                val uriStr = uri.toString().lowercase()
                val ext = when {
                    mime.contains("gif") || uriStr.endsWith(".gif") -> ".gif"
                    mime.contains("png") || uriStr.endsWith(".png") -> ".png"
                    mime.contains("webp") || uriStr.endsWith(".webp") -> ".webp"
                    else -> ".jpg"
                }

                val outDir = File(filesDir, "profile_media")
                if (!outDir.exists()) outDir.mkdirs()
                val outFile = File(outDir, "${pendingMediaPrefix}_${System.currentTimeMillis()}$ext")

                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(outFile).use { output ->
                        input.copyTo(output)
                    }
                }

                if (outFile.exists() && outFile.length() > 0L) {
                    cb.success(outFile.absolutePath)
                } else {
                    cb.success(null)
                }
            } catch (_: Throwable) {
                cb.success(null)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        channel?.invokeMethod("onOverlayPermissionUpdated", null)

        if (DynamicIslandOverlayService.isRunning || DynamicIslandOverlayService.hasPendingReturn) {
            val latestPos = DynamicIslandOverlayService.consumeLatestPositionMs()
            val latestEp = DynamicIslandOverlayService.lastEpisodeNumber
            val latestPlay = DynamicIslandOverlayService.lastIsPlaying
            val wasClosed = DynamicIslandOverlayService.wasClosedByUser
            DynamicIslandOverlayService.hasPendingReturn = false
            DynamicIslandOverlayService.wasClosedByUser = false

            stopService(Intent(this, DynamicIslandOverlayService::class.java))

            channel?.invokeMethod(
                "onOverlayReturned",
                mapOf(
                    "episode" to latestEp,
                    "positionMs" to latestPos,
                    "isPlaying" to latestPlay,
                    "closed" to wasClosed
                )
            )
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!hasActiveVideo) return

        val canOverlay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }

        if (canOverlay && (activeStreamUrl.isNotEmpty() || activeOfflinePath.isNotEmpty())) {
            val svcIntent = Intent(this, DynamicIslandOverlayService::class.java).apply {
                putExtra("title", activeTitle)
                putExtra("studio", activeStudio)
                putExtra("coverUrl", activeCoverUrl)
                putExtra("episode", activeEpisode)
                putExtra("streamUrl", activeStreamUrl)
                putExtra("offlinePath", activeOfflinePath)
                putExtra("positionMs", activePositionMs)
                putExtra("isPlaying", activeIsPlaying)
                putExtra("playlistJson", activePlaylistJson)
            }
            startService(svcIntent)
        } else if (activeIsPlaying && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val params = PictureInPictureParams.Builder()
                    .setAspectRatio(Rational(16, 9))
                    .build()
                enterPictureInPictureMode(params)
            } catch (_: Throwable) {
            }
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("onPipModeChanged", isInPictureInPictureMode)
    }
}
