package com.me.hivvo.ui

/**
 * Small built-in blocklist of well-known ad / tracker hosts, applied to embedded players
 * (WebView) when "Block ads in players" is on. It is not a full filter list, so some ads
 * can still get through; direct videos are played natively and never load any ads.
 */
object AdBlock {
    private val hosts = setOf(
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
        "naturalistsloppy.com", "mc.yandex.ru", "an.yandex.ru", "adriver.ru", "ads.yahoo.com",
    )

    fun isBlocked(host: String?): Boolean {
        if (host.isNullOrEmpty()) return false
        val h = host.lowercase()
        return hosts.any { h == it || h.endsWith(".$it") }
    }
}
