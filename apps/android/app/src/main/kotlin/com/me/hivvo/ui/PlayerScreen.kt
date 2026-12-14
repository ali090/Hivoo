package com.me.hivvo.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.os.Build
import com.me.hivvo.MainActivity
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.net.Uri
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.VideoView
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.me.hivvo.AppController
import java.io.ByteArrayInputStream

/**
 * Full-screen watching. A direct video file plays in a native player; anything else opens the
 * original page in a WebView (so YouTube, Dailymotion, ... behave like in a normal browser),
 * with the in-player full-screen button supported and an optional ad-host filter.
 */
@Composable
fun PlayerScreen(controller: AppController, url: String, isFile: Boolean) {
    BackHandler { controller.back() }
    val settings by controller.settings.collectAsState()
    val view = LocalView.current
    val activity = view.context as? Activity

    // Immersive mode while watching; restore bars and orientation on exit.
    DisposableEffect(Unit) {
        val window = activity?.window
        val bars = window?.let { WindowCompat.getInsetsController(it, view) }
        bars?.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        bars?.hide(WindowInsetsCompat.Type.systemBars())
        onDispose {
            bars?.show(WindowInsetsCompat.Type.systemBars())
            activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (isFile) FullVideo(url) else FullWebPage(url, settings.blockAds)

        val inPip by controller.inPip.collectAsState()
        if (!inPip) Row(Modifier.align(Alignment.TopStart).padding(10.dp)) {
            RoundButton("✕") { controller.back() }
            Box(Modifier.size(8.dp))
            RoundButton("⟳") {
                val landscape = view.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
                activity?.requestedOrientation = if (landscape) {
                    ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                } else {
                    ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Box(Modifier.size(8.dp))
                RoundButton("⧉") { (activity as? MainActivity)?.enterPip() }
            }
        }
    }
}

@Composable
private fun RoundButton(label: String, onClick: () -> Unit) {
    Box(
        Modifier
            .size(40.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.55f))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, color = Color.White, fontSize = 18.sp)
    }
}

@Composable
private fun FullVideo(url: String) {
    var video by remember { mutableStateOf<VideoView?>(null) }
    DisposableEffect(Unit) {
        onDispose { video?.stopPlayback() }
    }
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { ctx ->
            VideoView(ctx).also { v ->
                val controls = MediaController(ctx)
                controls.setAnchorView(v)
                v.setMediaController(controls)
                v.setVideoURI(Uri.parse(url))
                v.setOnPreparedListener { player ->
                    player.isLooping = true
                    v.start()
                }
                video = v
            }
        },
    )
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun FullWebPage(url: String, blockAds: Boolean) {
    var web by remember { mutableStateOf<WebView?>(null) }
    val startHost = remember(url) { Uri.parse(url).host }
    DisposableEffect(Unit) {
        onDispose {
            web?.stopLoading()
            web?.destroy()
        }
    }
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { ctx ->
            val root = FrameLayout(ctx)
            val w = WebView(ctx)
            w.setBackgroundColor(android.graphics.Color.BLACK)
            w.settings.javaScriptEnabled = true
            w.settings.domStorageEnabled = true
            w.settings.mediaPlaybackRequiresUserGesture = false
            w.settings.javaScriptCanOpenWindowsAutomatically = false
            w.settings.setSupportMultipleWindows(false)
            w.settings.allowFileAccess = false
            w.settings.allowContentAccess = false
            // Some sites refuse the "; wv" WebView marker in the user agent.
            w.settings.userAgentString = w.settings.userAgentString.replace("; wv", "")

            // Page script in every frame (pop-ups, ad containers, YouTube ads).
            val scriptAtStart = blockAds && WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
            if (scriptAtStart) WebViewCompat.addDocumentStartJavaScript(w, AdBlock.SCRIPT, setOf("*"))

            w.webViewClient = object : WebViewClient() {
                override fun onPageFinished(view: WebView?, url: String?) {
                    // Old WebViews without document-start scripts get it after load.
                    if (blockAds && !scriptAtStart) view?.evaluateJavascript(AdBlock.SCRIPT, null)
                }

                override fun shouldInterceptRequest(
                    view: WebView?,
                    request: WebResourceRequest?,
                ): WebResourceResponse? {
                    if (blockAds && AdBlock.isBlocked(request?.url?.host)) {
                        return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
                    }
                    return null
                }

                // Stay on the same site; anything else is an ad redirect.
                override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                    if (request == null || !request.isForMainFrame) return false
                    return !sameSite(request.url.host, startHost)
                }
            }

            // Lets the player's own full-screen button work.
            w.webChromeClient = object : WebChromeClient() {
                private var custom: View? = null
                private var callback: WebChromeClient.CustomViewCallback? = null

                override fun onShowCustomView(view: View?, cb: WebChromeClient.CustomViewCallback?) {
                    if (view == null) {
                        cb?.onCustomViewHidden()
                        return
                    }
                    custom = view
                    callback = cb
                    view.setBackgroundColor(android.graphics.Color.BLACK)
                    root.addView(
                        view,
                        FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
                    )
                    w.visibility = View.GONE
                }

                override fun onHideCustomView() {
                    custom?.let { root.removeView(it) }
                    custom = null
                    w.visibility = View.VISIBLE
                    callback?.onCustomViewHidden()
                    callback = null
                }
            }

            root.addView(
                w,
                FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
            )
            w.loadUrl(url)
            web = w
            root
        },
    )
}
