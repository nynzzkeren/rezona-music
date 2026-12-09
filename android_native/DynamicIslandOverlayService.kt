package com.aetherani.aether_ani

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.SurfaceTexture
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.sin

/**
 * Outside-APK Sapphire-Glass Dynamic Island + Resizable ±10s Floating Video Window!
 * Matches the user's reference Dynamic Island UI:
 * 1. Compact Stadium Pill: Rounded anime cover on left + sapphire blurred cover backdrop + animated 5-bar white waveform on right.
 * 2. Expanded Island Card: Cover + Anime Title + Episode/Studio + waveform + `1:06 ━━━──── -22:44` progress bar + `⏮ | ⏸/▶ | ⏭ (Next Episode)` + `🎬 Layar Video` toggle!
 * 3. Floating 16:9 Video Window: `-10s` rewind + `⏸/▶` + `+10s` skip + `Perbesar` (cycles Small/Medium/Large size) + `⤢` Full APK.
 */
class DynamicIslandOverlayService : Service() {

    data class EpEntry(
        val episode: String,
        val streamUrl: String,
        val offlinePath: String
    )

    companion object {
        @Volatile
        var isRunning: Boolean = false

        @Volatile
        var hasPendingReturn: Boolean = false

        @Volatile
        var lastPositionMs: Int = 0

        @Volatile
        var lastEpisodeNumber: String = "1"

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

    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null

    private var islandHost: FrameLayout? = null
    private var compactIslandView: FrameLayout? = null
    private var expandedIslandView: FrameLayout? = null
    private var floatingVideoRoot: FrameLayout? = null
    private var floatingHudLayer: FrameLayout? = null

    private var islandParams: WindowManager.LayoutParams? = null
    private var videoParams: WindowManager.LayoutParams? = null

    private var mediaPlayer: MediaPlayer? = null
    private var videoSurface: Surface? = null
    private var isPlayerPrepared: Boolean = false
    private var isIslandExpanded: Boolean = false
    private var isFloatingVideoVisible: Boolean = false
    private var isHudVisible: Boolean = true

    private var sizePresetIndex: Int = 0
    private val presetWidthsDp = intArrayOf(244, 304, 354)

    private var compactCoverIv: ImageView? = null
    private var expandedCoverIv: ImageView? = null
    private var compactBackdropView: SapphireCoverGlassView? = null
    private var expandedBackdropView: SapphireCoverGlassView? = null
    private var compactWaveform: WaveformBarsView? = null
    private var expandedWaveform: WaveformBarsView? = null

    private var expandedSubtitleTv: TextView? = null
    private var elapsedTv: TextView? = null
    private var remainingTv: TextView? = null
    private var progressBarView: CapsuleProgressView? = null
    private var islandPlayBtn: TextView? = null
    private var videoPlayBtn: TextView? = null
    private var videoEpBadge: TextView? = null

    private var titleText: String = "AetherAni"
    private var studioText: String = "Anime Sub Indo"
    private var coverUrl: String = ""
    private var episodeText: String = "1"
    private var streamUrl: String = ""
    private var offlinePath: String = ""
    private var targetSeekMs: Int = 0
    private var shouldPlayOnReady: Boolean = true

    private val playlist = mutableListOf<EpEntry>()
    private var currentPlaylistIdx: Int = -1
    private var coverBitmap: Bitmap? = null

    private val progressTicker = object : Runnable {
        override fun run() {
            if (!isRunning) return
            try {
                val mp = mediaPlayer
                if (mp != null && isPlayerPrepared) {
                    val pos = mp.currentPosition.coerceAtLeast(0)
                    val dur = mp.duration.coerceAtLeast(1)
                    lastPositionMs = pos
                    elapsedTv?.text = formatTime(pos)
                    remainingTv?.text = "-${formatTime((dur - pos).coerceAtLeast(0))}"
                    progressBarView?.progress = (pos.toFloat() / dur.toFloat()).coerceIn(0f, 1f)
                }
                compactWaveform?.isAnimating = lastIsPlaying
                expandedWaveform?.isAnimating = lastIsPlaying
                compactWaveform?.tick()
                expandedWaveform?.tick()
            } catch (_: Throwable) {
            }
            mainHandler.postDelayed(this, 180L)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private fun dpF(value: Float): Float {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            resources.displayMetrics
        )
    }

    private fun formatTime(ms: Int): String {
        val totalSec = (ms / 1000).coerceAtLeast(0)
        val hrs = totalSec / 3600
        val mins = (totalSec % 3600) / 60
        val secs = totalSec % 60
        return if (hrs > 0) {
            String.format("%d:%02d:%02d", hrs, mins, secs)
        } else {
            String.format("%d:%02d", mins, secs)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        titleText = intent.getStringExtra("title") ?: "AetherAni"
        studioText = (intent.getStringExtra("studio") ?: "").ifEmpty { "Sub Indo" }
        coverUrl = intent.getStringExtra("coverUrl") ?: ""
        episodeText = intent.getStringExtra("episode") ?: "1"
        streamUrl = intent.getStringExtra("streamUrl") ?: ""
        offlinePath = intent.getStringExtra("offlinePath") ?: ""
        targetSeekMs = intent.getIntExtra("positionMs", 0)
        shouldPlayOnReady = intent.getBooleanExtra("isPlaying", true)
        parsePlaylist(intent.getStringExtra("playlistJson") ?: "[]")

        lastPositionMs = targetSeekMs
        lastEpisodeNumber = episodeText
        lastIsPlaying = shouldPlayOnReady
        wasClosedByUser = false
        hasPendingReturn = true
        isRunning = true

        mainHandler.removeCallbacks(progressTicker)
        tearDownViewsAndPlayer()
        setupWindowOverlays()
        prepareMediaPlayer()
        loadCoverArtworkAsync(coverUrl)
        mainHandler.post(progressTicker)

        return START_NOT_STICKY
    }

    private fun parsePlaylist(rawJson: String) {
        playlist.clear()
        currentPlaylistIdx = -1
        try {
            val arr = JSONArray(rawJson)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val ep = obj.optString("episode", "")
                val url = obj.optString("streamUrl", "")
                val off = obj.optString("offlinePath", "")
                if (ep.isNotEmpty() && (url.isNotEmpty() || off.isNotEmpty())) {
                    playlist.add(EpEntry(ep, url, off))
                    if (ep == episodeText) {
                        currentPlaylistIdx = playlist.size - 1
                    }
                }
            }
        } catch (_: Throwable) {
        }
    }

    private fun loadCoverArtworkAsync(urlStr: String) {
        if (urlStr.isEmpty()) return
        thread {
            try {
                val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 7000
                    readTimeout = 7000
                    setRequestProperty("User-Agent", "Mozilla/5.0")
                }
                conn.inputStream.use { stream ->
                    val bmp = BitmapFactory.decodeStream(stream)
                    if (bmp != null) {
                        // Create soft blurred miniature for center glass glow
                        val tiny = Bitmap.createScaledBitmap(bmp, 18, 18, true)
                        val softBlur = Bitmap.createScaledBitmap(tiny, 96, 96, true)
                        coverBitmap = bmp
                        mainHandler.post {
                            compactCoverIv?.setImageBitmap(makeRoundedSquareBitmap(bmp, dp(9).toFloat()))
                            expandedCoverIv?.setImageBitmap(makeRoundedSquareBitmap(bmp, dp(11).toFloat()))
                            compactBackdropView?.blurredArt = softBlur
                            expandedBackdropView?.blurredArt = softBlur
                            compactBackdropView?.invalidate()
                            expandedBackdropView?.invalidate()
                        }
                    }
                }
            } catch (_: Throwable) {
            }
        }
    }

    private fun makeRoundedSquareBitmap(src: Bitmap, radiusPx: Float): Bitmap {
        val size = 128
        val scaled = Bitmap.createScaledBitmap(src, size, size, true)
        val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        val path = Path().apply {
            addRoundRect(RectF(0f, 0f, size.toFloat(), size.toFloat()), radiusPx * 2f, radiusPx * 2f, Path.Direction.CW)
        }
        canvas.clipPath(path)
        canvas.drawBitmap(scaled, 0f, 0f, Paint(Paint.ANTI_ALIAS_FLAG))
        return out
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

        val host = FrameLayout(this)

        // ============================================================
        // A. COMPACT DYNAMIC ISLAND PILL (Matches Photo 2!)
        // ============================================================
        val compact = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(236), dp(48), Gravity.CENTER_HORIZONTAL)
            elevation = dp(12).toFloat()
        }
        val compactBg = SapphireCoverGlassView(this, cornerRadiusPx = dpF(999f)).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        compactBackdropView = compactBg
        compact.addView(compactBg)

        val compactRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(8), dp(6), dp(14), dp(6))
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        val cCover = ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(34), dp(34))
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = GradientDrawable().apply {
                cornerRadius = dpF(9f)
                setColor(Color.parseColor("#182848"))
            }
        }
        compactCoverIv = cCover
        compactRow.addView(cCover)

        // Center spacer letting the sapphire + blurred cover shine through just like reference Photo 2!
        compactRow.addView(View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(1), 1f)
        })

        val cWave = WaveformBarsView(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(22))
        }
        compactWaveform = cWave
        compactRow.addView(cWave)
        compact.addView(compactRow)

        // ============================================================
        // B. EXPANDED DYNAMIC ISLAND CARD (Matches Photo 1 + Next Ep!)
        // ============================================================
        val expanded = FrameLayout(this).apply {
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(dp(336), FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL)
            elevation = dp(16).toFloat()
        }
        val expandedBg = SapphireCoverGlassView(this, cornerRadiusPx = dpF(32f)).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        expandedBackdropView = expandedBg
        expanded.addView(expandedBg)

        val expCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(14))
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        }

        // Row 1: Cover + Title/Ep + Video Toggle + Waveform (tap waveform collapses back to compact pill)
        val expHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val eCover = ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(46), dp(46)).apply {
                rightMargin = dp(12)
            }
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = GradientDrawable().apply {
                cornerRadius = dpF(11f)
                setColor(Color.parseColor("#182848"))
            }
        }
        expandedCoverIv = eCover
        expHeader.addView(eCover)

        val titleCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                rightMargin = dp(8)
            }
        }
        val eTitle = TextView(this).apply {
            text = titleText
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val eSub = TextView(this).apply {
            text = "Episode $episodeText · $studioText"
            setTextColor(Color.parseColor("#BFD8F8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        expandedSubtitleTv = eSub
        titleCol.addView(eTitle)
        titleCol.addView(eSub)
        expHeader.addView(titleCol)

        // Toggle Floating Video Window pill right inside Expanded Island!
        val popVideoBtn = TextView(this).apply {
            text = "Layar"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(9), dp(5), dp(9), dp(5))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                rightMargin = dp(8)
            }
            background = GradientDrawable().apply {
                cornerRadius = dpF(99f)
                setColor(Color.parseColor("#33FFFFFF"))
                setStroke(dp(1), Color.parseColor("#66FFFFFF"))
            }
            setOnClickListener { toggleFloatingVideoWindow() }
        }
        expHeader.addView(popVideoBtn)

        val eWave = WaveformBarsView(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(24), dp(22))
            setOnClickListener { setIslandExpanded(false) }
        }
        expandedWaveform = eWave
        expHeader.addView(eWave)
        expCol.addView(expHeader)

        // Row 2: Elapsed `1:06` + Scrubbable White Progress Bar + Remaining `-2:09`
        val progRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(13)
                bottomMargin = dp(10)
            }
        }
        val elTv = TextView(this).apply {
            text = "0:00"
            setTextColor(Color.parseColor("#D5E7FF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        elapsedTv = elTv
        progRow.addView(elTv)

        val pBar = CapsuleProgressView(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(16), 1f).apply {
                leftMargin = dp(10)
                rightMargin = dp(10)
            }
            onScrub = { frac ->
                val mp = mediaPlayer
                if (mp != null && isPlayerPrepared && mp.duration > 0) {
                    val target = (mp.duration * frac).toInt().coerceIn(0, mp.duration)
                    mp.seekTo(target)
                    lastPositionMs = target
                }
            }
        }
        progressBarView = pBar
        progRow.addView(pBar)

        val remTv = TextView(this).apply {
            text = "-0:00"
            setTextColor(Color.parseColor("#D5E7FF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        remainingTv = remTv
        progRow.addView(remTv)
        expCol.addView(progRow)

        // Row 3: Prev Ep `⏮` | Play/Pause `⏸/▶` | Next Ep `⏭` + Collapse/Close
        val ctrlRow = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        }

        // Collapse chevron on far left
        val collapseBtn = TextView(this).apply {
            text = "⌃"
            setTextColor(Color.parseColor("#B8D4F5"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(dp(32), dp(32), Gravity.START or Gravity.CENTER_VERTICAL)
            setOnClickListener { setIslandExpanded(false) }
        }
        ctrlRow.addView(collapseBtn)

        val centerTransport = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER
            )
        }

        val prevBtn = TextView(this).apply {
            text = "⏮"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(36)).apply {
                rightMargin = dp(18)
            }
            setOnClickListener { playAdjacentEpisode(-1) }
        }
        centerTransport.addView(prevBtn)

        val mainPlayBtn = TextView(this).apply {
            text = if (shouldPlayOnReady) "⏸" else "▶"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 23f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(36))
            setOnClickListener { togglePlayPause() }
        }
        islandPlayBtn = mainPlayBtn
        centerTransport.addView(mainPlayBtn)

        // NEXT EPISODE RIGHT IN THE DYNAMIC ISLAND!
        val nextBtn = TextView(this).apply {
            text = "⏭"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(36)).apply {
                leftMargin = dp(18)
            }
            setOnClickListener { playAdjacentEpisode(1) }
        }
        centerTransport.addView(nextBtn)
        ctrlRow.addView(centerTransport)

        // Close button on far right
        val closeIslandBtn = TextView(this).apply {
            text = "✕"
            setTextColor(Color.parseColor("#B8D4F5"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(dp(32), dp(32), Gravity.END or Gravity.CENTER_VERTICAL)
            setOnClickListener {
                wasClosedByUser = true
                stopSelf()
            }
        }
        ctrlRow.addView(closeIslandBtn)

        expCol.addView(ctrlRow)
        expanded.addView(expCol)

        compactIslandView = compact
        expandedIslandView = expanded
        host.addView(compact)
        host.addView(expanded)
        islandHost = host

        val iParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayLayoutType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            x = 0
            y = dp(30)
        }
        islandParams = iParams

        attachDragAndClick(
            targetView = compact,
            hostView = host,
            paramsProvider = { islandParams },
            onClick = {
                setIslandExpanded(true)
                if (!isFloatingVideoVisible) {
                    toggleFloatingVideoWindow()
                }
            }
        )
        attachDragAndClick(
            targetView = expanded,
            hostView = host,
            paramsProvider = { islandParams },
            onClick = { toggleFloatingVideoWindow() }
        )

        // ============================================================
        // C. OUTSIDE-APK DRAGGABLE & RESIZABLE 16:9 FLOATING VIDEO WINDOW
        //    (With -10s, Play/Pause, +10s, and Perbesar / Resize!)
        // ============================================================
        val videoContainer = FrameLayout(this).apply {
            visibility = View.GONE
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpF(18f)
                setColor(Color.BLACK)
                setStroke(dp(1), Color.parseColor("#88FFFFFF"))
            }
            clipToOutline = true
            elevation = dp(18).toFloat()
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

        val hud = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            setBackgroundColor(Color.parseColor("#52000000"))
        }

        // Top Bar: Ep Badge + Perbesar (Resize S/M/L) + Minimize + Open Full APK + Close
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
            setPadding(dp(8), dp(3), dp(8), dp(3))
            background = GradientDrawable().apply {
                cornerRadius = dpF(8f)
                setColor(Color.parseColor("#99000000"))
            }
        }
        videoEpBadge = epBadge
        topBar.addView(epBadge)

        topBar.addView(View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(1), 1f)
        })

        // Perbesar / Resize button (cycles Normal -> Besar -> Maksimal!)
        topBar.addView(makeMiniHudButton("🔍+") {
            cycleFloatingVideoSize()
        })

        // Hide video back into Dynamic Island
        topBar.addView(makeMiniHudButton("—") {
            toggleFloatingVideoWindow()
        })

        // Open Full APK
        topBar.addView(makeMiniHudButton("⤢") {
            openFullApp()
        })

        // Close all
        topBar.addView(makeMiniHudButton("✕") {
            wasClosedByUser = true
            stopSelf()
        })

        hud.addView(topBar)

        // Center Transport on Video: -10s | Play/Pause | +10s
        val centerControls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER
            )
        }

        val rew10Btn = TextView(this).apply {
            text = "-10s"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(40), dp(34)).apply {
                rightMargin = dp(12)
            }
            background = GradientDrawable().apply {
                cornerRadius = dpF(99f)
                setColor(Color.parseColor("#99000000"))
                setStroke(dp(1), Color.parseColor("#66FFFFFF"))
            }
            setOnClickListener { seekRelativeMs(-10000) }
        }
        centerControls.addView(rew10Btn)

        val centerPlay = TextView(this).apply {
            text = if (shouldPlayOnReady) "⏸" else "▶"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(42))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#AA000000"))
                setStroke(dp(1), Color.parseColor("#99FFFFFF"))
            }
            setOnClickListener { togglePlayPause() }
        }
        videoPlayBtn = centerPlay
        centerControls.addView(centerPlay)

        val fwd10Btn = TextView(this).apply {
            text = "+10s"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(40), dp(34)).apply {
                leftMargin = dp(12)
            }
            background = GradientDrawable().apply {
                cornerRadius = dpF(99f)
                setColor(Color.parseColor("#99000000"))
                setStroke(dp(1), Color.parseColor("#66FFFFFF"))
            }
            setOnClickListener { seekRelativeMs(10000) }
        }
        centerControls.addView(fwd10Btn)

        hud.addView(centerControls)

        floatingHudLayer = hud
        videoContainer.addView(hud)

        val initW = dp(presetWidthsDp[0])
        val initH = (initW * 9) / 16
        val vParams = WindowManager.LayoutParams(
            initW,
            initH,
            overlayLayoutType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = ((resources.displayMetrics.widthPixels - initW) / 2).coerceAtLeast(dp(10))
            y = dp(206)
        }
        videoParams = vParams

        attachDragAndClick(
            targetView = videoContainer,
            hostView = videoContainer,
            paramsProvider = { videoParams },
            onClick = {
                isHudVisible = !isHudVisible
                floatingHudLayer?.visibility = if (isHudVisible) View.VISIBLE else View.GONE
            }
        )

        floatingVideoRoot = videoContainer

        try {
            wm.addView(videoContainer, vParams)
            wm.addView(host, iParams)
        } catch (_: Throwable) {
            stopSelf()
        }
    }

    private fun setIslandExpanded(expand: Boolean) {
        isIslandExpanded = expand
        compactIslandView?.visibility = if (expand) View.GONE else View.VISIBLE
        expandedIslandView?.visibility = if (expand) View.VISIBLE else View.GONE
        val host = islandHost ?: return
        val lp = islandParams ?: return
        try {
            windowManager?.updateViewLayout(host, lp)
        } catch (_: Throwable) {
        }
    }

    private fun cycleFloatingVideoSize() {
        val card = floatingVideoRoot ?: return
        val lp = videoParams ?: return
        sizePresetIndex = (sizePresetIndex + 1) % presetWidthsDp.size
        val maxAllowed = (resources.displayMetrics.widthPixels - dp(20)).coerceAtLeast(dp(220))
        val nextW = dp(presetWidthsDp[sizePresetIndex]).coerceAtMost(maxAllowed)
        val nextH = (nextW * 9) / 16
        lp.width = nextW
        lp.height = nextH
        lp.x = lp.x.coerceIn(dp(8), (resources.displayMetrics.widthPixels - nextW - dp(8)).coerceAtLeast(dp(8)))
        try {
            windowManager?.updateViewLayout(card, lp)
        } catch (_: Throwable) {
        }
    }

    private fun seekRelativeMs(deltaMs: Int) {
        val mp = mediaPlayer ?: return
        if (!isPlayerPrepared) return
        try {
            val dur = mp.duration.coerceAtLeast(0)
            val next = (mp.currentPosition + deltaMs).coerceIn(0, dur)
            mp.seekTo(next)
            lastPositionMs = next
        } catch (_: Throwable) {
        }
    }

    private fun playAdjacentEpisode(offset: Int) {
        if (playlist.isEmpty()) {
            if (offset < 0) seekRelativeMs(-1000000)
            return
        }
        val baseIdx = if (currentPlaylistIdx >= 0) currentPlaylistIdx else {
            playlist.indexOfFirst { it.episode == episodeText }.coerceAtLeast(0)
        }
        val nextIdx = baseIdx + offset
        if (nextIdx !in playlist.indices) {
            if (offset < 0) seekRelativeMs(-1000000)
            return
        }
        currentPlaylistIdx = nextIdx
        val target = playlist[nextIdx]
        episodeText = target.episode
        lastEpisodeNumber = target.episode
        streamUrl = target.streamUrl
        offlinePath = target.offlinePath
        targetSeekMs = 0
        lastPositionMs = 0
        shouldPlayOnReady = true

        expandedSubtitleTv?.text = "Episode $episodeText · $studioText"
        videoEpBadge?.text = "Ep $episodeText"

        // Restart MediaPlayer with new episode stream
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Throwable) {
        }
        mediaPlayer = null
        isPlayerPrepared = false
        prepareMediaPlayer()
    }

    private fun makeMiniHudButton(symbol: String, onClick: () -> Unit): TextView {
        return TextView(this).apply {
            text = symbol
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(7), dp(0), dp(7), dp(0))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                dp(26)
            ).apply {
                leftMargin = dp(4)
            }
            background = GradientDrawable().apply {
                cornerRadius = dpF(99f)
                setColor(Color.parseColor("#AA000000"))
                setStroke(dp(1), Color.parseColor("#44FFFFFF"))
            }
            setOnClickListener { onClick() }
        }
    }

    private fun attachDragAndClick(
        targetView: View,
        hostView: View,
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
                    if (abs(dx) > dp(6) || abs(dy) > dp(6)) {
                        moved = true
                    }
                    if (moved) {
                        lp.x = startX + dx
                        lp.y = (startY + dy).coerceAtLeast(dp(12))
                        try {
                            windowManager?.updateViewLayout(hostView, lp)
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
                // Auto-advance to Next Episode right in Dynamic Island if available!
                if (playlist.isNotEmpty() && currentPlaylistIdx + 1 < playlist.size) {
                    playAdjacentEpisode(1)
                } else {
                    updatePlayUi(false)
                }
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
        islandHost?.let {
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
        islandHost = null
        compactIslandView = null
        expandedIslandView = null
        floatingVideoRoot = null
        isFloatingVideoVisible = false
        isIslandExpanded = false
    }

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacks(progressTicker)
        tearDownViewsAndPlayer()
        super.onDestroy()
    }

    /**
     * Renders the Sapphire-Blue Liquid Glass background with centered soft blurred cover artwork
     * and bright optical specular border — matching the exact uploaded reference photos!
     */
    private class SapphireCoverGlassView(
        context: Context,
        private val cornerRadiusPx: Float
    ) : View(context) {
        var blurredArt: Bitmap? = null
        private val clipPath = Path()
        private val rectF = RectF()
        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val tintPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val artPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { alpha = 155 }
        private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2.6f
        }

        override fun onDraw(canvas: Canvas) {
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return

            rectF.set(0f, 0f, w, h)
            clipPath.reset()
            clipPath.addRoundRect(rectF, cornerRadiusPx, cornerRadiusPx, Path.Direction.CW)

            canvas.save()
            canvas.clipPath(clipPath)

            // Rich deep sapphire-blue gradient backdrop
            bgPaint.shader = LinearGradient(
                0f, 0f, w, h,
                intArrayOf(
                    Color.parseColor("#F00C3E86"),
                    Color.parseColor("#F0135CC2"),
                    Color.parseColor("#F007234E")
                ),
                floatArrayOf(0f, 0.5f, 1f),
                Shader.TileMode.CLAMP
            )
            canvas.drawRect(rectF, bgPaint)

            // Center blurred cover artwork glow (matches the center portrait glow in Photos 1 & 2!)
            blurredArt?.let { bmp ->
                val artW = w * 0.48f
                val left = (w - artW) * 0.5f
                val dst = RectF(left, -h * 0.15f, left + artW, h * 1.15f)
                canvas.drawBitmap(bmp, null, dst, artPaint)
            }

            // Translucent sapphire frost veil
            tintPaint.shader = LinearGradient(
                0f, 0f, 0f, h,
                Color.parseColor("#441E78EA"),
                Color.parseColor("#77061838"),
                Shader.TileMode.CLAMP
            )
            canvas.drawRect(rectF, tintPaint)
            canvas.restore()

            // Crisp optical glass outer rim
            val inset = 1.4f
            rectF.set(inset, inset, w - inset, h - inset)
            borderPaint.shader = LinearGradient(
                0f, 0f, w, h,
                intArrayOf(
                    Color.parseColor("#AAFFFFFF"),
                    Color.parseColor("#4470C4FF"),
                    Color.parseColor("#8858B0FF")
                ),
                null,
                Shader.TileMode.CLAMP
            )
            canvas.drawRoundRect(rectF, cornerRadiusPx, cornerRadiusPx, borderPaint)
        }
    }

    /**
     * Animated 5-bar white rounded audio waveform (`|ı|ı|`) on the right of the Dynamic Island!
     */
    private class WaveformBarsView(context: Context) : View(context) {
        var isAnimating: Boolean = true
        private var phase: Double = 0.0
        private val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.FILL
        }
        private val rect = RectF()
        private val baseHeights = floatArrayOf(0.42f, 0.78f, 0.52f, 0.92f, 0.48f)

        fun tick() {
            if (isAnimating) {
                phase += 0.55
                invalidate()
            }
        }

        override fun onDraw(canvas: Canvas) {
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return

            val barCount = 5
            val barW = (w / 9f).coerceAtLeast(2.5f)
            val gap = (w - barW * barCount) / (barCount - 1).coerceAtLeast(1)

            for (i in 0 until barCount) {
                val frac = if (isAnimating) {
                    val wave = (sin(phase + i * 1.15) * 0.28 + 0.62).toFloat()
                    (baseHeights[i] * 0.45f + wave * 0.55f).coerceIn(0.22f, 1.0f)
                } else {
                    0.26f
                }
                val barH = h * frac
                val left = i * (barW + gap)
                val top = (h - barH) * 0.5f
                rect.set(left, top, left + barW, top + barH)
                canvas.drawRoundRect(rect, barW, barW, barPaint)
            }
        }
    }

    /**
     * Scrubbable rounded white progress capsule matching `1:06 ━━━───── -2:09` in Photo 1!
     */
    private class CapsuleProgressView(context: Context) : View(context) {
        var progress: Float = 0f
            set(value) {
                field = value.coerceIn(0f, 1f)
                invalidate()
            }
        var onScrub: ((Float) -> Unit)? = null

        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#45FFFFFF")
        }
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
        }
        private val rect = RectF()

        override fun onDraw(canvas: Canvas) {
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return
            val barH = (h * 0.34f).coerceAtLeast(6f)
            val top = (h - barH) * 0.5f
            rect.set(0f, top, w, top + barH)
            canvas.drawRoundRect(rect, barH, barH, trackPaint)

            val fillW = (w * progress).coerceIn(barH, w)
            if (progress > 0.005f) {
                rect.set(0f, top, fillW, top + barH)
                canvas.drawRoundRect(rect, barH, barH, fillPaint)
            }
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (width <= 0) return false
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                    parent?.requestDisallowInterceptTouchEvent(true)
                    val frac = (event.x / width.toFloat()).coerceIn(0f, 1f)
                    progress = frac
                    onScrub?.invoke(frac)
                    return true
                }
            }
            return super.onTouchEvent(event)
        }
    }
}
