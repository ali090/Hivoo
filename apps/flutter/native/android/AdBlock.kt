package com.me.hivvo

/**
 * Ad blocking for the full-screen web player (WebView).
 *
 * 1. Domain blocking: a small built-in list, extended by a downloaded hosts list
 *    (see BlocklistUpdater). A request is blocked if its host or any parent domain is listed.
 * 2. Page script ([SCRIPT]): runs in every frame; kills window.open pop-ups, hides common ad
 *    containers and skips video ads on YouTube.
 *
 * It is best effort: sites change, so some ads can still get through.
 */
object AdBlock {
    private val builtin = setOf(
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "googletagservices.com", "googletagmanager.com", "google-analytics.com", "2mdn.net",
        "adnxs.com", "adsrvr.org", "taboola.com", "outbrain.com", "criteo.com", "criteo.net",
        "pubmatic.com", "rubiconproject.com", "openx.net", "casalemedia.com", "scorecardresearch.com",
        "quantserve.com", "amazon-adsystem.com", "moatads.com", "adsafeprotected.com",
        "advertising.com", "popads.net", "popcash.net", "propellerads.com", "exoclick.com",
        "exosrv.com", "realsrv.com", "magsrv.com", "juicyads.com", "trafficjunky.com",
        "trafficfactory.com", "ero-advertising.com", "adsterra.com", "adcash.com", "clickadu.com",
        "hilltopads.com", "mgid.com", "revcontent.com", "zedo.com", "yieldmo.com", "smartadserver.com",
        "adform.net", "bidswitch.net", "33across.com", "sharethrough.com", "teads.tv",
        "tsyndicate.com", "a-ads.com", "ad-maven.com", "onclickads.net", "onclasrv.com",
        "hotjar.com", "mixpanel.com", "adskeeper.com", "adtng.com", "tubecorporate.com",
        "mc.yandex.ru", "an.yandex.ru", "adriver.ru", "ads.yahoo.com",
    )

    @Volatile
    private var extra: Set<String> = emptySet()

    private const val SOURCE = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
    private const val WEEK_MS = 7L * 24 * 60 * 60 * 1000
    private val started = java.util.concurrent.atomic.AtomicBoolean(false)

    /**
     * Loads the saved host list, then re-downloads it when older than a week
     * (StevenBlack/hosts, MIT). Runs once per process on a background thread.
     */
    fun refresh(context: android.content.Context) {
        if (!started.compareAndSet(false, true)) return
        val file = java.io.File(context.filesDir, "blocklist_hosts.txt")
        Thread {
            try {
                if (file.exists()) setExtra(parseList(file.readText()))
                val stale = !file.exists() || System.currentTimeMillis() - file.lastModified() > WEEK_MS
                if (!stale) return@Thread
                val conn = java.net.URL(SOURCE).openConnection() as java.net.HttpURLConnection
                conn.connectTimeout = 10_000
                conn.readTimeout = 20_000
                val text = conn.inputStream.bufferedReader().use { it.readText() }
                if (text.length !in 10_000..12_000_000) return@Thread
                val parsed = parseList(text)
                if (parsed.size < 1000) return@Thread
                file.writeText(text)
                setExtra(parsed)
            } catch (e: Exception) {
                // Offline or blocked: the built-in list keeps working.
            }
        }.start()
    }

    fun setExtra(hosts: Set<String>) {
        extra = hosts
    }

    fun isBlocked(host: String?): Boolean {
        if (host.isNullOrEmpty()) return false
        var h = host.lowercase()
        val downloaded = extra
        while (true) {
            if (h in builtin || h in downloaded) return true
            val dot = h.indexOf('.')
            if (dot < 0 || h.indexOf('.', dot + 1) < 0) return false // keep at least two labels
            h = h.substring(dot + 1)
        }
    }

    /** Parses a hosts-file style list ("0.0.0.0 ads.example.com") or a plain domain list. */
    fun parseList(text: String): Set<String> {
        val out = HashSet<String>(100_000)
        val domain = Regex("^[a-z0-9][a-z0-9._-]*\\.[a-z]{2,}$")
        for (raw in text.lineSequence()) {
            val line = raw.substringBefore('#').trim()
            if (line.isEmpty()) continue
            val parts = line.split(Regex("\\s+"))
            val candidate = when {
                parts.size >= 2 && (parts[0] == "0.0.0.0" || parts[0] == "127.0.0.1") -> parts[1]
                parts.size == 1 -> parts[0]
                else -> continue
            }.lowercase()
            if (candidate == "localhost" || candidate == "local" || candidate == "0.0.0.0") continue
            if (domain.matches(candidate)) out.add(candidate)
        }
        return out
    }

    /** Injected into every frame at document start (or on page finish on old WebViews). */
    val SCRIPT: String = """
(function () {
  try {
    if (window.__hivvoAb) return;
    window.__hivvoAb = true;

    // 1. Pop-ups: window.open does nothing.
    var noop = function () { return null; };
    try { Object.defineProperty(window, 'open', { value: noop, writable: false, configurable: false }); }
    catch (e) { window.open = noop; }

    // 2. Hide common ad containers.
    var css = [
      '.adsbygoogle', 'ins.adsbygoogle', '[id^="google_ads"]', '[id*="taboola"]', '[id*="outbrain"]',
      '[class*="ad-banner"]', '[class*="adbanner"]', '[class*="advert"]', '[id*="advert"]',
      'iframe[src*="doubleclick"]', 'iframe[src*="googlesyndication"]',
      '.ytp-ad-module', '.ytp-ad-overlay-container', '.video-ads', '#masthead-ad',
      'ytd-ad-slot-renderer', 'ytd-promoted-sparkles-web-renderer', 'ytm-promoted-sparkles-web-renderer',
      'ytm-promoted-video-renderer', 'ytd-display-ad-renderer', '#player-ads', '.ytp-ad-image-overlay'
    ].join(',') + '{display:none!important}';
    var style = document.createElement('style');
    style.textContent = css;
    // At document start there may be no <html> yet; appending to document itself would break the page.
    var attach = function () {
      var root = document.head || document.documentElement;
      if (!root) { return false; }
      root.appendChild(style);
      return true;
    };
    if (!attach()) {
      var mo = new MutationObserver(function () { if (attach()) { mo.disconnect(); } });
      mo.observe(document, { childList: true, subtree: true });
    }

    // 3. YouTube video ads: mute, jump to the end and press Skip.
    setInterval(function () {
      var player = document.querySelector('.html5-video-player.ad-showing');
      if (player) {
        var v = player.querySelector('video');
        if (v) {
          v.muted = true;
          if (isFinite(v.duration) && v.duration > 0) { v.currentTime = v.duration; }
        }
        var skip = document.querySelector(
          '.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button, .ytp-ad-skip-button-container button');
        if (skip) { skip.click(); }
      }
      var close = document.querySelector('.ytp-ad-overlay-close-button');
      if (close) { close.click(); }
    }, 400);
  } catch (e) {}
})();
"""
}
