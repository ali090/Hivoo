package com.me.hivvo

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.media.MediaPlayer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
import android.widget.VideoView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class NativeVideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val url = (args as? Map<*, *>)?.get("url") as? String ?: ""
        return NativeVideoView(context, url)
    }
}

/**
 * Direct video file with modern controls: big play/pause, seek bar with times, mute,
 * double-tap left/right to skip 10 s, tap to show or hide the controls, loading spinner.
 * No ads (it is just the file), loops.
 */
class NativeVideoView(private val context: Context, url: String) : PlatformView {
    private val root = FrameLayout(context)
    private val video = VideoView(context)
    private val handler = Handler(Looper.getMainLooper())

    private val controls = FrameLayout(context)
    private val playButton = TextView(context)
    private val seek = SeekBar(context)
    private val elapsed = TextView(context)
    private val total = TextView(context)
    private val muteButton = TextView(context)
    private val spinner = ProgressBar(context)
    private val toast = TextView(context)

    private var player: MediaPlayer? = null
    private var muted = false
    private var dragging = false
    private var failed = false

    private fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), context.resources.displayMetrics,
    ).toInt()

    private val ticker = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, 250)
        }
    }
    private val autoHide = Runnable { if (video.isPlaying && !dragging) controls.visibility = View.GONE }

    init {
        root.setBackgroundColor(Color.BLACK)
        root.addView(
            video,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            ),
        )
        buildControls()

        spinner.visibility = View.VISIBLE
        root.addView(spinner, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.CENTER))

        toast.setTextColor(Color.WHITE)
        toast.textSize = 22f
        toast.visibility = View.GONE
        toast.background = pill(Color.argb(150, 0, 0, 0), 18)
        toast.setPadding(dp(14), dp(8), dp(14), dp(8))
        root.addView(toast, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        video.setOnPreparedListener { mp ->
            player = mp
            mp.isLooping = true
            mp.setVolume(if (muted) 0f else 1f, if (muted) 0f else 1f)
            seek.max = video.duration.coerceAtLeast(1)
            total.text = format(video.duration)
            spinner.visibility = View.GONE
            video.start()
            mp.setOnInfoListener { _, what, _ ->
                when (what) {
                    MediaPlayer.MEDIA_INFO_BUFFERING_START -> spinner.visibility = View.VISIBLE
                    MediaPlayer.MEDIA_INFO_BUFFERING_END,
                    MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START -> spinner.visibility = View.GONE
                }
                false
            }
            showControls()
            handler.removeCallbacks(ticker)
            handler.post(ticker)
        }
        video.setOnErrorListener { _, _, _ ->
            failed = true
            spinner.visibility = View.GONE
            playButton.text = "⚠"
            controls.visibility = View.VISIBLE
            true
        }

        val detector = GestureDetector(
            context,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onDown(e: MotionEvent) = true

                override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                    if (controls.visibility == View.VISIBLE) controls.visibility = View.GONE else showControls()
                    return true
                }

                override fun onDoubleTap(e: MotionEvent): Boolean {
                    val forward = e.x > root.width / 2f
                    skip(if (forward) 10_000 else -10_000)
                    flash(if (forward) "+10" else "−10")
                    return true
                }
            },
        )
        root.setOnTouchListener { _, ev ->
            detector.onTouchEvent(ev)
            true
        }

        video.setVideoURI(Uri.parse(url))
    }

    private fun pill(color: Int, radiusDp: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radiusDp).toFloat()
    }

    private fun buildControls() {
        // Bottom scrim so the white controls stay readable on bright videos.
        val scrim = View(context)
        scrim.background = GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            intArrayOf(Color.TRANSPARENT, Color.argb(190, 0, 0, 0)),
        )
        controls.addView(
            scrim,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(150), Gravity.BOTTOM),
        )

        playButton.text = "⏸"
        playButton.setTextColor(Color.WHITE)
        playButton.textSize = 30f
        playButton.gravity = Gravity.CENTER
        playButton.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.argb(150, 0, 0, 0))
        }
        playButton.setOnClickListener { togglePlay() }
        controls.addView(playButton, FrameLayout.LayoutParams(dp(72), dp(72), Gravity.CENTER))

        val bar = LinearLayout(context)
        bar.orientation = LinearLayout.HORIZONTAL
        bar.gravity = Gravity.CENTER_VERTICAL
        bar.setPadding(dp(14), 0, dp(10), dp(28))

        for (t in listOf(elapsed, total)) {
            t.setTextColor(Color.WHITE)
            t.textSize = 13f
            t.text = "0:00"
        }
        seek.progressTintList = android.content.res.ColorStateList.valueOf(Color.parseColor("#19D3C5"))
        seek.thumbTintList = android.content.res.ColorStateList.valueOf(Color.parseColor("#19D3C5"))
        seek.progressBackgroundTintList = android.content.res.ColorStateList.valueOf(Color.argb(110, 255, 255, 255))
        seek.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar?, progress: Int, fromUser: Boolean) {
                if (fromUser) elapsed.text = format(progress)
            }

            override fun onStartTrackingTouch(bar: SeekBar?) {
                dragging = true
                handler.removeCallbacks(autoHide)
            }

            override fun onStopTrackingTouch(bar: SeekBar?) {
                dragging = false
                video.seekTo(seek.progress)
                showControls()
            }
        })

        muteButton.text = "🔊"
        muteButton.textSize = 20f
        muteButton.gravity = Gravity.CENTER
        muteButton.setOnClickListener {
            muted = !muted
            val v = if (muted) 0f else 1f
            player?.setVolume(v, v)
            muteButton.text = if (muted) "🔇" else "🔊"
            showControls()
        }

        bar.addView(elapsed)
        bar.addView(seek, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        bar.addView(total)
        bar.addView(muteButton, LinearLayout.LayoutParams(dp(44), dp(44)))
        controls.addView(
            bar,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM),
        )
        root.addView(controls, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private fun togglePlay() {
        if (failed) return
        if (video.isPlaying) video.pause() else video.start()
        refresh()
        showControls()
    }

    private fun skip(deltaMs: Int) {
        val target = (video.currentPosition + deltaMs).coerceIn(0, video.duration.coerceAtLeast(0))
        video.seekTo(target)
        refresh()
    }

    private fun flash(text: String) {
        toast.text = text
        toast.visibility = View.VISIBLE
        handler.removeCallbacks(hideToast)
        handler.postDelayed(hideToast, 600)
    }

    private val hideToast = Runnable { toast.visibility = View.GONE }

    private fun showControls() {
        controls.visibility = View.VISIBLE
        handler.removeCallbacks(autoHide)
        handler.postDelayed(autoHide, 3000)
    }

    private fun refresh() {
        if (failed) return
        playButton.text = if (video.isPlaying) "⏸" else "▶"
        if (!dragging) {
            val pos = video.currentPosition
            seek.progress = pos
            elapsed.text = format(pos)
        }
    }

    private fun format(ms: Int): String {
        val s = (ms / 1000).coerceAtLeast(0)
        return String.format("%d:%02d", s / 60, s % 60)
    }

    /** Hide the controls while the app is in a small picture-in-picture window. */
    fun setPip(inPip: Boolean) {
        if (inPip) {
            controls.visibility = View.GONE
        } else {
            showControls()
        }
    }

    override fun getView(): View = root

    override fun dispose() {
        handler.removeCallbacksAndMessages(null)
        video.stopPlayback()
    }
}
