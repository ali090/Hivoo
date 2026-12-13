package com.me.hivvo.ui

import android.annotation.SuppressLint
import android.net.Uri
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.MediaController
import android.widget.VideoView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.me.hivvo.AppController
import com.me.hivvo.data.LinkPreview
import java.io.ByteArrayInputStream

private val URL_REGEX = Regex("https?://[^\\s<>\"']+", RegexOption.IGNORE_CASE)
private val TRAILING = Regex("[).,!?؟،;:'\"]+$")

private fun firstUrl(content: String): String? =
    URL_REGEX.find(content)?.value?.replace(TRAILING, "")

/**
 * Preview card for the first link in a message: direct video plays in a native player (no ads),
 * embeds load in a WebView only after a tap (with an optional ad-host filter), everything else is
 * a title + thumbnail card that opens the browser. Sensitive previews stay hidden until revealed.
 */
@Composable
fun LinkPreviewCard(controller: AppController, content: String) {
    val url = remember(content) { firstUrl(content) } ?: return
    val preview by produceState<LinkPreview?>(null, url) { value = controller.loadPreview(url) }
    val p = preview ?: return
    if (p.title == null && p.image == null && p.videoUrl == null && p.embedUrl == null) return
    PreviewBody(controller, p)
}

@Composable
private fun PreviewBody(controller: AppController, p: LinkPreview) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val settings by controller.settings.collectAsState()
    var revealed by remember(p.url) { mutableStateOf(false) }
    var playing by remember(p.url) { mutableStateOf(false) }
    val uriHandler = LocalUriHandler.current

    val hidden = p.sensitive && settings.blurSensitive && !revealed
    val w = p.width
    val h = p.height
    val ratio = if (w != null && h != null && h > 0) (w.toFloat() / h).coerceIn(0.6f, 2.4f) else 16f / 9f
    val hasMedia = p.videoUrl != null || p.embedUrl != null || p.image != null
    val shape = RoundedCornerShape(12.dp)

    Column(
        Modifier
            .padding(top = 6.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(Color.Black.copy(alpha = 0.14f))
            .border(1.dp, c.border, shape),
    ) {
        if (hasMedia) {
            Box(
                Modifier.fillMaxWidth().aspectRatio(ratio).background(Color.Black),
                contentAlignment = Alignment.Center,
            ) {
                when {
                    hidden -> SensitiveCover(onReveal = { revealed = true })
                    p.videoUrl != null -> {
                        if (playing) NativeVideo(p.videoUrl) else PosterWithPlay(controller, p.image) { playing = true }
                    }
                    p.embedUrl != null -> {
                        if (playing) {
                            key(settings.blockAds) { EmbedWebView(p.embedUrl, settings.blockAds) }
                        } else {
                            PosterWithPlay(controller, p.image) { playing = true }
                        }
                    }
                    p.image != null -> RemoteImage(
                        controller, p.image,
                        Modifier.fillMaxSize().clickable { uriHandler.openUri(p.url) },
                    )
                }
            }
        }
        Column(
            Modifier
                .fillMaxWidth()
                .clickable { uriHandler.openUri(p.url) }
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            if (p.siteName != null) Text(p.siteName, color = c.muted, fontSize = 11.sp, maxLines = 1)
            if (hidden) {
                Text(s.sensitiveContent, color = c.text, fontWeight = FontWeight.Bold)
            } else {
                if (p.title != null) {
                    Text(p.title, color = c.text, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (p.description != null) {
                    Text(p.description, color = c.muted, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@Composable
private fun SensitiveCover(onReveal: () -> Unit) {
    val s = LocalStrings.current
    Column(
        Modifier.fillMaxSize().background(Color(0xFF111A19)),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text("🙈", fontSize = 30.sp)
        Text(s.sensitiveContent, color = Color.White, fontWeight = FontWeight.SemiBold)
        PrimaryButton(s.reveal, onReveal, Modifier.padding(top = 10.dp))
    }
}

@Composable
private fun PosterWithPlay(controller: AppController, image: String?, onPlay: () -> Unit) {
    Box(Modifier.fillMaxSize().clickable(onClick = onPlay), contentAlignment = Alignment.Center) {
        if (image != null) RemoteImage(controller, image, Modifier.fillMaxSize())
        Box(
            Modifier.size(54.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.6f)),
            contentAlignment = Alignment.Center,
        ) {
            Text("▶", color = Color.White, fontSize = 22.sp)
        }
    }
}

@Composable
private fun RemoteImage(controller: AppController, url: String, modifier: Modifier) {
    val image by produceState<ImageBitmap?>(null, url) { value = controller.loadImage(url) }
    val bitmap = image
    if (bitmap != null) {
        Image(bitmap = bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = modifier)
    } else {
        Box(modifier.background(Color(0xFF0E1615)))
    }
}

@Composable
private fun NativeVideo(url: String) {
    var view by remember { mutableStateOf<VideoView?>(null) }
    DisposableEffect(Unit) {
        onDispose { view?.stopPlayback() }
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
                view = v
            }
        },
    )
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun EmbedWebView(url: String, blockAds: Boolean) {
    var webView by remember { mutableStateOf<WebView?>(null) }
    DisposableEffect(Unit) {
        onDispose {
            webView?.stopLoading()
            webView?.destroy()
        }
    }
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { ctx ->
            WebView(ctx).also { w ->
                w.setBackgroundColor(android.graphics.Color.BLACK)
                w.setLayerType(android.view.View.LAYER_TYPE_HARDWARE, null)
                w.webChromeClient = android.webkit.WebChromeClient()
                // Some players refuse the "; wv" WebView marker in the user agent.
                w.settings.userAgentString = w.settings.userAgentString.replace("; wv", "")
                w.settings.javaScriptEnabled = true
                w.settings.domStorageEnabled = true
                w.settings.mediaPlaybackRequiresUserGesture = false
                w.settings.javaScriptCanOpenWindowsAutomatically = false
                w.settings.setSupportMultipleWindows(false)
                w.settings.allowFileAccess = false
                w.settings.allowContentAccess = false
                w.webViewClient = object : WebViewClient() {
                    override fun shouldInterceptRequest(
                        view: WebView?,
                        request: WebResourceRequest?,
                    ): WebResourceResponse? {
                        if (blockAds && AdBlock.isBlocked(request?.url?.host)) {
                            return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
                        }
                        return null
                    }

                    // The player lives in an iframe, so any top-level navigation is an ad redirect: block it.
                    override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean =
                        request?.isForMainFrame == true
                }
                // The player runs inside an iframe on a page with a real origin: YouTube and others
                // refuse to play when the embed is opened as a bare top-level page with no Referer.
                val safeUrl = url.replace("&", "&amp;").replace("\"", "&quot;")
                val page = "<html><head><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">" +
                    "<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}" +
                    "iframe{position:absolute;top:0;left:0;width:100%;height:100%;border:0}</style></head><body>" +
                    "<iframe src=\"$safeUrl\" " +
                    "allow=\"autoplay; fullscreen; encrypted-media; picture-in-picture\" allowfullscreen></iframe>" +
                    "</body></html>"
                w.loadDataWithBaseURL(com.me.hivvo.BuildConfig.API_BASE + "/", page, "text/html", "utf-8", null)
                webView = w
            }
        },
    )
}
