package com.me.hivvo

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.Rational
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import io.flutter.plugin.platform.PlatformView

/**
 * Full-screen player as its own native screen (no Flutter platform view, which renders
 * video and WebViews wrongly on some phones). Shows either a direct video file (VideoView)
 * or the original page in the ad-blocking WebView, with close / rotate / picture-in-picture buttons.
 */
class PlayerActivity : Activity() {
    private var content: PlatformView? = null
    private var buttons: LinearLayout? = null

    private fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics,
    ).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val url = intent.getStringExtra("url")
        if (url == null) {
            finish()
            return
        }
        val isFile = intent.getBooleanExtra("isFile", false)
        val blockAds = intent.getBooleanExtra("blockAds", true)

        val root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        setContentView(root)

        val view: PlatformView = if (isFile) NativeVideoView(this, url) else AdBlockWebView(this, url, blockAds)
        content = view
        root.addView(
            view.view,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
        )

        val row = LinearLayout(this)
        row.orientation = LinearLayout.HORIZONTAL
        row.addView(button(IconView.Kind.CLOSE) { finish() })
        row.addView(button(IconView.Kind.ROTATE) { rotate() })
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) row.addView(button(IconView.Kind.PIP) { enterPip() })
        buttons = row
        (view as? NativeVideoView)?.onControlsChanged = { visible -> row.visibility = if (visible) View.VISIBLE else View.GONE }
        root.addView(
            row,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.START,
            ).apply { setMargins(dp(10), dp(36), 0, 0) },
        )
        hideBars()
    }

    private fun button(kind: IconView.Kind, onClick: () -> Unit): View {
        val v = IconView(this, kind)
        v.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.argb(120, 0, 0, 0))
        }
        v.setOnClickListener { onClick() }
        val lp = LinearLayout.LayoutParams(dp(42), dp(42))
        lp.marginEnd = dp(8)
        v.layoutParams = lp
        return v
    }

    private fun rotate() {
        val landscape = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        requestedOrientation = if (landscape) {
            ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        } else {
            ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
        }
    }

    private fun enterPip() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            enterPictureInPictureMode(PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build())
        } catch (e: Exception) {
            // Not allowed on this device or by the user: ignore.
        }
    }

    @Suppress("DEPRECATION")
    private fun hideBars() {
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            )
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideBars()
    }

    /** Leaving the app while watching keeps the video playing in a small window. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        enterPip()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        buttons?.visibility = if (isInPictureInPictureMode) View.GONE else View.VISIBLE
        (content as? NativeVideoView)?.setPip(isInPictureInPictureMode)
    }

    override fun onStop() {
        super.onStop()
        // Pause when the screen is left (but keep playing in the picture-in-picture window).
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N || !isInPictureInPictureMode) {
            (content as? NativeVideoView)?.pause()
        }
    }

    override fun onDestroy() {
        content?.dispose()
        content = null
        super.onDestroy()
    }
}
