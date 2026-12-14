package com.me.hivvo

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlin.math.abs
import kotlin.math.roundToInt

class NativeVideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val url = (args as? Map<*, *>)?.get("url") as? String ?: ""
        return NativeVideoView(context, url)
    }
}

/**
 * Video player for direct files (ExoPlayer): glass control panel, big play / skip buttons,
 * seek bar with buffering, speed, mute, fit/fill, double-tap to skip, hold for 2x, swipe the left
 * side for brightness and the right side for volume. Auto-hides its controls, loops short clips.
 */
class NativeVideoView(private val context: Context, private val mediaUrl: String) : PlatformView {
    private val url = mediaUrl

    private val root = FrameLayout(context)
    private val handler = Handler(Looper.getMainLooper())
    private val surface = SurfaceView(context)
    private val exo: ExoPlayer

    private val controls = FrameLayout(context)
    private val playIcon = IconView(context, IconView.Kind.PAUSE)
    private val elapsed = label()
    private val total = label()
    private val scrub = ScrubBar(context)
    private val speedChip = TextView(context)
    private val muteIcon = IconView(context, IconView.Kind.VOLUME)
    private val fitIcon = IconView(context, IconView.Kind.FIT)
    private val spinner = ProgressBar(context)
    private val hud = TextView(context)
    private val errorText = TextView(context)

    /** Lets the host screen hide its own buttons together with the controls. */
    var onControlsChanged: ((Boolean) -> Unit)? = null

    private var videoW = 0
    private var videoH = 0
    private var fill = false
    private var muted = false
    private var failed = false
    private var speed = 1f
    private var holding = false
    private var pip = false
    private var noAudio = false

    private val speeds = listOf(1f, 1.5f, 2f, 0.5f)

    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val activity: Activity? = context as? Activity
    private var volumeLevel = 0f
    private var brightnessLevel = 0.5f

    private fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), context.resources.displayMetrics,
    ).toInt()

    private fun label() = TextView(context).apply {
        setTextColor(Color.WHITE)
        textSize = 12.5f
        typeface = Typeface.DEFAULT_BOLD
        text = "0:00"
    }

    private val ticker = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, 250)
        }
    }
    private val autoHide = Runnable {
        if (exo.isPlaying && !scrub.dragging) setControls(false)
    }
    private val hideHud = Runnable { hud.visibility = View.GONE }

    init {
        val mediaItemUrl = url
        val factory = DefaultHttpDataSource.Factory()
            .setAllowCrossProtocolRedirects(true)
            .setDefaultRequestProperties(refererFor(mediaItemUrl))
        exo = ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(factory))
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                true,
            )
            .build()

        root.setBackgroundColor(Color.BLACK)
        root.addView(surface, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER))
        exo.setVideoSurfaceView(surface)
        root.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> layoutVideo() }

        buildControls()

        spinner.visibility = View.VISIBLE
        root.addView(spinner, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.CENTER))

        hud.setTextColor(Color.WHITE)
        hud.textSize = 16f
        hud.typeface = Typeface.DEFAULT_BOLD
        hud.visibility = View.GONE
        hud.background = rounded(Color.argb(170, 0, 0, 0), 22)
        hud.setPadding(dp(18), dp(10), dp(18), dp(10))
        root.addView(hud, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply { topMargin = dp(90) })

        errorText.setTextColor(Color.WHITE)
        errorText.textSize = 15f
        errorText.gravity = Gravity.CENTER
        errorText.visibility = View.GONE
        root.addView(errorText, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        exo.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                spinner.visibility = if (state == Player.STATE_BUFFERING) View.VISIBLE else View.GONE
                if (state == Player.STATE_READY) {
                    scrub.duration = exo.duration.coerceAtLeast(0)
                    total.text = format(exo.duration)
                    // Short clips loop (GIF-like); long videos play once.
                    exo.repeatMode = if (exo.duration in 1..90_000) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
                }
                if (state == Player.STATE_ENDED) setControls(true)
                refresh()
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                refresh()
                if (isPlaying) scheduleHide()
            }

            override fun onTracksChanged(tracks: Tracks) {
                val hasAudio = tracks.groups.any { it.type == C.TRACK_TYPE_AUDIO }
                val known = tracks.groups.isNotEmpty()
                if (known && !hasAudio) {
                    noAudio = true
                    muteIcon.alpha = 0.35f
                    flash("هذا الملف بدون صوت\n" + (android.net.Uri.parse(mediaUrl).lastPathSegment ?: ""), keep = false)
                }
            }

            override fun onVideoSizeChanged(size: VideoSize) {
                videoW = (size.width * size.pixelWidthHeightRatio).roundToInt()
                videoH = size.height
                layoutVideo()
            }

            override fun onPlayerError(error: PlaybackException) {
                failed = true
                spinner.visibility = View.GONE
                errorText.text = "⚠  تعذر تشغيل الفيديو"
                errorText.visibility = View.VISIBLE
            }
        })

        setupGestures()

        volumeLevel = audio.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() / audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val current = activity?.window?.attributes?.screenBrightness ?: -1f
        brightnessLevel = if (current in 0f..1f) current else 0.5f

        exo.setMediaItem(MediaItem.fromUri(url))
        exo.repeatMode = Player.REPEAT_MODE_ONE
        exo.prepare()
        exo.playWhenReady = true
        handler.post(ticker)
    }

    private fun refererFor(url: String): Map<String, String> {
        val host = try { android.net.Uri.parse(url).host?.lowercase() ?: "" } catch (e: Exception) { "" }
        return if (host.endsWith("redgifs.com")) mapOf("Referer" to "https://www.redgifs.com/") else emptyMap()
    }

    private fun rounded(color: Int, radiusDp: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radiusDp).toFloat()
    }

    private fun circle(color: Int) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL
        setColor(color)
    }

    private fun buildControls() {
        // Soft dark gradients at the top and bottom keep white controls readable on bright videos.
        controls.addView(
            View(context).apply {
                background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(Color.argb(150, 0, 0, 0), Color.TRANSPARENT))
            },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(130), Gravity.TOP),
        )
        controls.addView(
            View(context).apply {
                background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(Color.TRANSPARENT, Color.argb(190, 0, 0, 0)))
            },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(210), Gravity.BOTTOM),
        )

        // Centre: skip back / play / skip forward.
        val centre = LinearLayout(context)
        centre.orientation = LinearLayout.HORIZONTAL
        centre.gravity = Gravity.CENTER
        val back = IconView(context, IconView.Kind.BACK10)
        val fwd = IconView(context, IconView.Kind.FWD10)
        val playWrap = FrameLayout(context)
        playWrap.background = circle(Color.argb(130, 255, 255, 255).let { Color.argb(60, 255, 255, 255) })
        playWrap.addView(playIcon, FrameLayout.LayoutParams(dp(76), dp(76), Gravity.CENTER))
        centre.addView(back, LinearLayout.LayoutParams(dp(56), dp(56)).apply { marginEnd = dp(28) })
        centre.addView(playWrap, LinearLayout.LayoutParams(dp(76), dp(76)))
        centre.addView(fwd, LinearLayout.LayoutParams(dp(56), dp(56)).apply { marginStart = dp(28) })
        back.setOnClickListener { skip(-10_000); flash("−10 s"); keepVisible() }
        fwd.setOnClickListener { skip(10_000); flash("+10 s"); keepVisible() }
        playWrap.setOnClickListener { togglePlay() }
        controls.addView(centre, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        // Bottom glass panel: times + seek bar, then speed / mute / fit.
        val panel = LinearLayout(context)
        panel.orientation = LinearLayout.VERTICAL
        panel.background = rounded(Color.argb(120, 20, 20, 24), 22)
        panel.setPadding(dp(14), dp(6), dp(14), dp(6))

        val seekRow = LinearLayout(context)
        seekRow.gravity = Gravity.CENTER_VERTICAL
        seekRow.addView(elapsed)
        seekRow.addView(scrub, LinearLayout.LayoutParams(0, dp(34), 1f))
        seekRow.addView(total)
        panel.addView(seekRow)

        val actions = LinearLayout(context)
        actions.gravity = Gravity.CENTER_VERTICAL
        speedChip.text = "1×"
        speedChip.setTextColor(Color.WHITE)
        speedChip.textSize = 13f
        speedChip.typeface = Typeface.DEFAULT_BOLD
        speedChip.gravity = Gravity.CENTER
        speedChip.background = rounded(Color.argb(70, 255, 255, 255), 16)
        speedChip.setPadding(dp(14), dp(6), dp(14), dp(6))
        speedChip.setOnClickListener {
            val next = speeds[(speeds.indexOf(speed) + 1) % speeds.size]
            setSpeed(next)
            keepVisible()
        }
        actions.addView(speedChip)
        actions.addView(View(context), LinearLayout.LayoutParams(0, 1, 1f))
        muteIcon.setOnClickListener {
            muted = !muted
            exo.volume = if (muted) 0f else 1f
            muteIcon.kind = if (muted) IconView.Kind.MUTED else IconView.Kind.VOLUME
            keepVisible()
        }
        fitIcon.setOnClickListener {
            fill = !fill
            fitIcon.kind = if (fill) IconView.Kind.FILL else IconView.Kind.FIT
            layoutVideo()
            keepVisible()
        }
        actions.addView(muteIcon, LinearLayout.LayoutParams(dp(44), dp(40)))
        actions.addView(fitIcon, LinearLayout.LayoutParams(dp(44), dp(40)))
        panel.addView(actions)

        controls.addView(
            panel,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM)
                .apply { setMargins(dp(14), 0, dp(14), dp(30)) },
        )

        scrub.onScrubStart = { handler.removeCallbacks(autoHide) }
        scrub.onScrub = { pos -> elapsed.text = format(pos) }
        scrub.onScrubEnd = { pos ->
            exo.seekTo(pos)
            scheduleHide()
        }

        root.addView(controls, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private enum class Drag { NONE, BRIGHTNESS, VOLUME, IGNORE }

    private fun setupGestures() {
        var drag = Drag.NONE
        val detector = GestureDetector(
            context,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onDown(e: MotionEvent): Boolean {
                    drag = Drag.NONE
                    return true
                }

                override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                    setControls(controls.visibility != View.VISIBLE)
                    return true
                }

                override fun onDoubleTap(e: MotionEvent): Boolean {
                    val forward = e.x > root.width / 2f
                    skip(if (forward) 10_000 else -10_000)
                    flash(if (forward) "+10 s" else "−10 s")
                    return true
                }

                override fun onLongPress(e: MotionEvent) {
                    if (failed) return
                    holding = true
                    exo.playbackParameters = PlaybackParameters(2f)
                    flash("2×", keep = true)
                }

                override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean {
                    if (e1 == null || holding) return false
                    if (drag == Drag.NONE) {
                        drag = if (abs(dy) > abs(dx) * 1.4f && abs(dy) > 6f) {
                            if (e1.x < root.width / 2f) Drag.BRIGHTNESS else Drag.VOLUME
                        } else if (abs(dx) > abs(dy)) Drag.IGNORE else Drag.NONE
                    }
                    val change = dy / root.height.coerceAtLeast(1) * 1.3f
                    when (drag) {
                        Drag.BRIGHTNESS -> {
                            brightnessLevel = (brightnessLevel + change).coerceIn(0.02f, 1f)
                            activity?.window?.let { w ->
                                val lp = w.attributes
                                lp.screenBrightness = brightnessLevel
                                w.attributes = lp
                            }
                            flash("☀  ${(brightnessLevel * 100).roundToInt()}%")
                        }
                        Drag.VOLUME -> {
                            volumeLevel = (volumeLevel + change).coerceIn(0f, 1f)
                            val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            audio.setStreamVolume(AudioManager.STREAM_MUSIC, (volumeLevel * max).roundToInt(), 0)
                            flash("♪  ${(volumeLevel * 100).roundToInt()}%")
                        }
                        else -> {}
                    }
                    return drag == Drag.BRIGHTNESS || drag == Drag.VOLUME
                }
            },
        )
        detector.setIsLongpressEnabled(true)
        root.setOnTouchListener { _, ev ->
            detector.onTouchEvent(ev)
            if ((ev.actionMasked == MotionEvent.ACTION_UP || ev.actionMasked == MotionEvent.ACTION_CANCEL) && holding) {
                holding = false
                exo.playbackParameters = PlaybackParameters(speed)
                hud.visibility = View.GONE
            }
            true
        }
    }

    private fun setSpeed(value: Float) {
        speed = value
        exo.playbackParameters = PlaybackParameters(value)
        speedChip.text = if (value == value.toInt().toFloat()) "${value.toInt()}×" else "$value×"
    }

    private fun togglePlay() {
        if (failed) return
        if (exo.playbackState == Player.STATE_ENDED) exo.seekTo(0)
        if (exo.isPlaying) exo.pause() else exo.play()
        refresh()
        keepVisible()
    }

    private fun skip(deltaMs: Long) {
        val d = exo.duration
        val target = (exo.currentPosition + deltaMs).coerceAtLeast(0)
        exo.seekTo(if (d > 0) target.coerceAtMost(d) else target)
        refresh()
    }

    private fun flash(text: String, keep: Boolean = false) {
        hud.text = text
        hud.visibility = View.VISIBLE
        handler.removeCallbacks(hideHud)
        if (!keep) handler.postDelayed(hideHud, 700)
    }

    private fun setControls(visible: Boolean) {
        if (pip && visible) return
        controls.visibility = if (visible) View.VISIBLE else View.GONE
        onControlsChanged?.invoke(visible)
        if (visible) scheduleHide() else handler.removeCallbacks(autoHide)
    }

    private fun scheduleHide() {
        handler.removeCallbacks(autoHide)
        if (controls.visibility == View.VISIBLE) handler.postDelayed(autoHide, 3500)
    }

    private fun keepVisible() {
        setControls(true)
    }

    private fun refresh() {
        if (failed) return
        playIcon.kind = if (exo.isPlaying) IconView.Kind.PAUSE else IconView.Kind.PLAY
        scrub.duration = exo.duration.coerceAtLeast(0)
        scrub.buffered = exo.bufferedPosition
        if (!scrub.dragging) scrub.position = exo.currentPosition
        if (!scrub.dragging) elapsed.text = format(exo.currentPosition)
    }

    private fun layoutVideo() {
        if (videoW <= 0 || videoH <= 0 || root.width <= 0 || root.height <= 0) return
        val sx = root.width.toFloat() / videoW
        val sy = root.height.toFloat() / videoH
        val scale = if (fill) maxOf(sx, sy) else minOf(sx, sy)
        val w = (videoW * scale).roundToInt()
        val h = (videoH * scale).roundToInt()
        val lp = surface.layoutParams as FrameLayout.LayoutParams
        if (lp.width != w || lp.height != h) {
            lp.width = w
            lp.height = h
            lp.gravity = Gravity.CENTER
            surface.layoutParams = lp
        }
    }

    private fun format(ms: Long): String {
        val s = (ms / 1000).coerceAtLeast(0)
        val h = s / 3600
        return if (h > 0) String.format("%d:%02d:%02d", h, (s % 3600) / 60, s % 60) else String.format("%d:%02d", s / 60, s % 60)
    }

    /** Hide the controls while the app is in a small picture-in-picture window. */
    fun setPip(inPip: Boolean) {
        pip = inPip
        if (inPip) {
            controls.visibility = View.GONE
            hud.visibility = View.GONE
        } else {
            setControls(true)
        }
    }

    fun pause() {
        exo.pause()
    }

    override fun getView(): View = root

    override fun dispose() {
        handler.removeCallbacksAndMessages(null)
        exo.release()
    }
}
