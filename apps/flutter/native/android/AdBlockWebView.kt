package com.me.hivvo

import android.annotation.SuppressLint
import android.content.Context
import android.net.Uri
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream

class AdBlockWebViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val map = args as? Map<*, *>
        val url = map?.get("url") as? String ?: "about:blank"
        val blockAds = map?.get("blockAds") as? Boolean ?: true
        return AdBlockWebView(context, url, blockAds)
    }
}

/** The original page in a WebView, with host blocking, pop-up/redirect blocking and the page script. */
@SuppressLint("SetJavaScriptEnabled")
class AdBlockWebView(context: Context, url: String, private val blockAds: Boolean) : PlatformView {
    private val root = FrameLayout(context)
    private val web = WebView(context)
    private val startHost: String? = Uri.parse(url).host

    init {
        web.setBackgroundColor(android.graphics.Color.BLACK)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.settings.mediaPlaybackRequiresUserGesture = false
        web.settings.javaScriptCanOpenWindowsAutomatically = false
        web.settings.setSupportMultipleWindows(false)
        web.settings.allowFileAccess = false
        web.settings.allowContentAccess = false
        // Some sites refuse the "; wv" WebView marker in the user agent.
        web.settings.userAgentString = web.settings.userAgentString.replace("; wv", "")

        val scriptAtStart = blockAds && WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
        if (scriptAtStart) WebViewCompat.addDocumentStartJavaScript(web, AdBlock.SCRIPT, setOf("*"))

        web.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                // Old WebViews without document-start scripts get it after load.
                if (blockAds && !scriptAtStart) view?.evaluateJavascript(AdBlock.SCRIPT, null)
            }

            override fun shouldInterceptRequest(view: WebView?, request: WebResourceRequest?): WebResourceResponse? {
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
        web.webChromeClient = object : WebChromeClient() {
            private var custom: View? = null
            private var callback: CustomViewCallback? = null

            override fun onShowCustomView(view: View?, cb: CustomViewCallback?) {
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
                web.visibility = View.GONE
            }

            override fun onHideCustomView() {
                custom?.let { root.removeView(it) }
                custom = null
                web.visibility = View.VISIBLE
                callback?.onCustomViewHidden()
                callback = null
            }
        }

        root.addView(
            web,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
        )
        web.loadUrl(url)
    }

    override fun getView(): View = root

    override fun dispose() {
        web.stopLoading()
        web.destroy()
    }

    private companion object {
        /** True when both hosts share the same last two labels (m.youtube.com ~ www.youtube.com). */
        fun sameSite(a: String?, b: String?): Boolean {
            if (a == null || b == null) return false
            fun root(h: String) = h.lowercase().split('.').takeLast(2).joinToString(".")
            val ra = root(a)
            val rb = root(b)
            if (ra == rb) return true
            val friends = setOf("youtu.be", "youtube.com", "google.com", "consent.youtube.com", "dai.ly", "dailymotion.com")
            return ra in friends && rb in friends
        }
    }
}
