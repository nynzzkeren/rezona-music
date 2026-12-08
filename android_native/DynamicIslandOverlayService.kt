package com.aetherani.aether_ani

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.SurfaceTexture
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.io.File
import kotlin.math.abs

/**
 * Real System-Wide Outside-APK Dynamic Island + Draggable 16:9 Floating Video Window!
 * Appears on top of Android Home Screen / WhatsApp / other apps when the user leaves AetherAni:
 * - Collapsed top-center Dynamic Island capsule: tap it to toggle the Draggable 16:9 Floating Video Window!
 * - Floating Video Window can be dragged freely anywhere on the phone screen.
 */
class DynamicIslandOverlayService : Service() {

    companion object {
        @Volatile
        var isRunning: Boolean = false

        @Volatile
        var hasPendingReturn: Boolean = false

        @Volatile
        var lastPositionMs: Int = 0

        @Volatile
        var lastIsPlaying: Boolean = true

        @Volatile
        var wasClosedByUser: Boolean = false

        private var activePlayerRef: MediaPlayer? = null

        fun consumeLatestPositionMs(): Int {
            try {
                val p = activePlayerRef
                if (p != null) {
                    lastPositionMs = p.currentPosition
                }
            } catch (_: Throwable) {
            }
            return lastPositionMs
        }
    }

    private var windowManager: WindowManager? = null
    private var islandRoot: View? = null
    private var floatingVideoRoot: FrameLayout? = null
    private var floatingHudLayer: FrameLayout? = null

    private var islandParams: WindowManager.LayoutParams? = null
    private var videoParams: WindowManager.LayoutParams? = null

    private var mediaPlayer: MediaPlayer? = null
    private var videoSurface: Surface? = null
    private var isPlayerPrepared: Boolean = false
    private var isFloatingVideoVisible: Boolean = false
    private var isHudVisible: Boolean = true

    private var dotView: View? = null
    private var islandPlayBtn: TextView? = null
    private var videoPlayBtn: TextView? = null

    private var titleText: String = "AetherAni"
    private var episodeText: String = "1"
    private var streamUrl: String = ""
    private var offlinePath: String = ""
    private var targetSeekMs: Int = 0
    private var shouldPlayOnReady: Boolean = true

    override fun onBind(intent: Intent?): IBinder? = null

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        titleText = intent.getStringExtra("title") ?: "AetherAni"
        episodeText = intent.getStringExtra("episode") ?: "1"
        streamUrl = intent.getStringExtra("streamUrl") ?: ""
        offlinePath = intent.getStringExtra("offlinePath") ?: ""
        targetSeekMs = intent.getIntExtra("positionMs", 0)
        shouldPlayOnReady = intent.getBooleanExtra("isPlaying", true)

        lastPositionMs = targetSeekMs
        lastIsPlaying = shouldPlayOnReady
        wasClosedByUser = false
        hasPendingReturn = true
        isRunning = true

        tearDownViewsAndPlayer()
        setupWindowOverlays()
        prepareMediaPlayer()

        return START_NOT_STICKY
    }

    private fun overlayLayoutType(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
    }

    private fun setupWindowOverlays() {
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm

        // 1. Build Outside-APK Dynamic Island Capsule (Top-Center)
        val islandLayout = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(10), dp(7))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(999).toFloat()
                setColor(Color.parseColor("#EE080B14"))
                setStroke(dp(1), Color.parseColor("#887CB9FF"))
            }
            elevation = dp(12).toFloat()
        }

        val liveDot = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(9), dp(9)).apply {
                rightMargin = dp(8)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(
                    if (shouldPlayOnReady) Color.parseColor("#4ADE80")
                    else Color.parseColor("#E9C46A")
                )
            }
        }
        dotView = liveDot
        islandLayout.addView(liveDot)

        val labelCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                rightMargin = dp(8)
            }
        }

        val titleTv = TextView(this).apply {
            text = "Ep $episodeText · $titleText"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val subTv = TextView(this).apply {
            text = "Tap = Layar Mengambang"
            setTextColor(Color.parseColor("#7CB9FF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.5f)
            maxLines = 1
        }
        labelCol.addView(titleTv)
        labelCol.addView(subTv)
        islandLayout.addView(labelCol)

        val playPill = TextView(this).apply {
            text = if (shouldPlayOnReady) "⏸" else "▶"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(28), dp(28)).apply {
                rightMargin = dp(6)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#28FFFFFF"))
            }
            setOnClickListener { togglePlayPause() }
        }
        islandPlayBtn = playPill
        islandLayout.addView(playPill)

        val closePill = TextView(this).apply {
            text = "✕"
            setTextColor(Color.parseColor("#FB7185"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(26))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#22FFFFFF"))
            }
            setOnClickListener {
                wasClosedByUser = true
                stopSelf()
            }
        }
        islandLayout.addView(closePill)

        val iParams = WindowManager.LayoutParams(
            dp(264),
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayLayoutType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            x = 0
            y = dp(32)
        }
        islandParams = iParams

        attachDragAndClick(
            targetView = islandLayout,
            paramsProvider = { islandParams },
            onClick = { toggleFloatingVideoWindow() }
        )

        // 2. Build Outside-APK Draggable 16:9 Floating Video Window (Initially hidden until user taps Dynamic Island!)
        val videoContainer = FrameLayout(this).apply {
            visibility = View.GONE
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(18).toFloat()
                setColor(Color.BLACK)
                setStroke(dp(1), Color.parseColor("#77FFFFFF"))
            }
            clipToOutline = true
            elevation = dp(16).toFloat()
        }

        val textureView = TextureView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                override fun onSurfaceTextureAvailable(st: SurfaceTexture, width: Int, height: Int) {
                    val surf = Surface(st)
                    videoSurface = surf
                    try {
                        mediaPlayer?.setSurface(surf)
                    } catch (_: Throwable) {
                    }
                }

                override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, width: Int, height: Int) {}

                override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean {
                    try {
                        mediaPlayer?.setSurface(null)
                    } catch (_: Throwable) {
                    }
                    videoSurface?.release()
                    videoSurface = null
                    return true
                }

                override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
            }
        }
        videoContainer.addView(textureView)

        // HUD Overlay inside Draggable Floating Video Window
        val hud = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            setBackgroundColor(Color.parseColor("#4D000000"))
        }

        // Top bar inside floating video: Ep badge + Minimize + Open Full APK + Close
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(4))
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        }

        val epBadge = TextView(this).apply {
            text = "Ep $episodeText"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(7), dp(3), dp(7), dp(3))
            background = GradientDrawable().apply {
                cornerRadius = dp(8).toFloat()
                setColor(Color.parseColor("#88000000"))
            }
        }
        topBar.addView(epBadge)

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(1), 1f)
        }
        topBar.addView(spacer)

        // Minimize back to Dynamic Island button
        topBar.addView(makeMiniHudButton("—") {
            toggleFloatingVideoWindow()
        })

        // Re-open full AetherAni APK button
        topBar.addView(makeMiniHudButton("⤢") {
            openFullApp()
        })

        // Close button
        topBar.addView(makeMiniHudButton("✕") {
            wasClosedByUser = true
            stopSelf()
        })

        hud.addView(topBar)

        // Center Play/Pause button inside floating video
        val centerPlay = TextView(this).apply {
            text = if (shouldPlayOnReady) "⏸" else "▶"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(dp(40), dp(40), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#99000000"))
                setStroke(dp(1), Color.parseColor("#88FFFFFF"))
            }
            setOnClickListener { togglePlayPause() }
        }
        videoPlayBtn = centerPlay
        hud.addView(centerPlay)

        floatingHudLayer = hud
        videoContainer.addView(hud)

        val vParams = WindowManager.LayoutParams(
            dp(252),
            dp(142),
            overlayLayoutType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = (resources.displayMetrics.widthPixels - dp(268)).coerceAtLeast(dp(12))
            y = dp(96)
        }
        videoParams = vParams

        attachDragAndClick(
            targetView = videoContainer,
            paramsProvider = { videoParams },
            onClick = {
                isHudVisible = !isHudVisible
                floatingHudLayer?.visibility = if (isHudVisible) View.VISIBLE else View.GONE
            }
        )

        islandRoot = islandLayout
        floatingVideoRoot = videoContainer

        try {
            wm.addView(videoContainer, vParams)
            wm.addView(islandLayout, iParams)
        } catch (_: Throwable) {
            stopSelf()
        }
    }

    private fun makeMiniHudButton(symbol: String, onClick: () -> Unit): TextView {
        return TextView(this).apply {
            text = symbol
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(26)).apply {
                leftMargin = dp(5)
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#99000000"))
            }
            setOnClickListener { onClick() }
        }
    }

    private fun attachDragAndClick(
        targetView: View,
        paramsProvider: () -> WindowManager.LayoutParams?,
        onClick: () -> Unit
    ) {
        var startX = 0
        var startY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false

        targetView.setOnTouchListener { _, event ->
            val lp = paramsProvider() ?: return@setOnTouchListener false
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = lp.x
                    startY = lp.y
                    touchX = event.rawX
                    touchY = event.rawY
                    moved = false
                    true
                }

                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - touchX).toInt()
                    val dy = (event.rawY - touchY).toInt()
                    if (abs(dx) > dp(5) || abs(dy) > dp(5)) {
                        moved = true
                    }
                    if (moved) {
                        lp.x = startX + dx
                        lp.y = (startY + dy).coerceAtLeast(dp(12))
                        try {
                            windowManager?.updateViewLayout(targetView, lp)
                        } catch (_: Throwable) {
                        }
                    }
                    true
                }

                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        onClick()
                    }
                    true
                }

                else -> false
            }
        }
    }

    private fun toggleFloatingVideoWindow() {
        val card = floatingVideoRoot ?: return
        isFloatingVideoVisible = !isFloatingVideoVisible
        card.visibility = if (isFloatingVideoVisible) View.VISIBLE else View.GONE
        if (isFloatingVideoVisible && isPlayerPrepared && mediaPlayer?.isPlaying == false) {
            togglePlayPause()
        }
    }

    private fun prepareMediaPlayer() {
        val mp = MediaPlayer()
        mediaPlayer = mp
        activePlayerRef = mp

        try {
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .build()
            )

            if (offlinePath.isNotEmpty() && File(offlinePath).exists()) {
                mp.setDataSource(offlinePath)
            } else if (streamUrl.isNotEmpty()) {
                val headers = mapOf(
                    "User-Agent" to "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0"
                )
                mp.setDataSource(applicationContext, Uri.parse(streamUrl), headers)
            } else {
                return
            }

            videoSurface?.let { mp.setSurface(it) }

            mp.setOnPreparedListener { player ->
                isPlayerPrepared = true
                if (targetSeekMs > 0 && targetSeekMs < player.duration) {
                    player.seekTo(targetSeekMs)
                }
                if (shouldPlayOnReady) {
                    player.start()
                    updatePlayUi(true)
                } else {
                    updatePlayUi(false)
                }
            }

            mp.setOnCompletionListener {
                lastPositionMs = it.duration
                updatePlayUi(false)
            }

            mp.prepareAsync()
        } catch (_: Throwable) {
        }
    }

    private fun togglePlayPause() {
        val mp = mediaPlayer ?: return
        if (!isPlayerPrepared) return
        try {
            if (mp.isPlaying) {
                lastPositionMs = mp.currentPosition
                mp.pause()
                updatePlayUi(false)
            } else {
                mp.start()
                updatePlayUi(true)
            }
        } catch (_: Throwable) {
        }
    }

    private fun updatePlayUi(playing: Boolean) {
        lastIsPlaying = playing
        islandPlayBtn?.text = if (playing) "⏸" else "▶"
        videoPlayBtn?.text = if (playing) "⏸" else "▶"
        (dotView?.background as? GradientDrawable)?.setColor(
            if (playing) Color.parseColor("#4ADE80") else Color.parseColor("#E9C46A")
        )
    }

    private fun openFullApp() {
        consumeLatestPositionMs()
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        }
        if (launch != null) {
            startActivity(launch)
        }
        stopSelf()
    }

    private fun tearDownViewsAndPlayer() {
        try {
            mediaPlayer?.let { mp ->
                if (isPlayerPrepared) {
                    lastPositionMs = mp.currentPosition
                }
                mp.stop()
                mp.release()
            }
        } catch (_: Throwable) {
        }
        mediaPlayer = null
        activePlayerRef = null
        isPlayerPrepared = false

        videoSurface?.release()
        videoSurface = null

        val wm = windowManager
        islandRoot?.let {
            try {
                wm?.removeView(it)
            } catch (_: Throwable) {
            }
        }
        floatingVideoRoot?.let {
            try {
                wm?.removeView(it)
            } catch (_: Throwable) {
            }
        }
        islandRoot = null
        floatingVideoRoot = null
        isFloatingVideoVisible = false
    }

    override fun onDestroy() {
        isRunning = false
        tearDownViewsAndPlayer()
        super.onDestroy()
    }
}
