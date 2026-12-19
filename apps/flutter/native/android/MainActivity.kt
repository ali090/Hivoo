package com.me.hivvo

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Thin native layer for the Flutter app: invite links, picture-in-picture, and the
 * ad-blocking WebView (registered as the "hivvo/webview" platform view).
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var initialInvite: String? = null
    private var initialShare: String? = null
    private var playerActive = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hivvo/native")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialInvite" -> {
                    result.success(initialInvite)
                    initialInvite = null
                }
                "initialShare" -> {
                    result.success(initialShare)
                    initialShare = null
                }
                "setPlayerActive" -> {
                    playerActive = call.arguments == true
                    result.success(null)
                }
                "enterPip" -> {
                    enterPip()
                    result.success(null)
                }
                "prefsAll" -> result.success(prefs().all.mapValues { it.value.toString() })
                "prefsPut" -> {
                    val key = call.argument<String>("key")
                    val value = call.argument<String>("value")
                    if (key != null) {
                        val editor = prefs().edit()
                        if (value == null) editor.remove(key) else editor.putString(key, value)
                        editor.apply()
                    }
                    result.success(null)
                }
                "openUrl" -> {
                    try {
                        val i = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(call.arguments as String))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                    } catch (e: Exception) {
                        // No app can open it: ignore.
                    }
                    result.success(null)
                }
                "openPlayer" -> {
                    val args = call.arguments as? Map<*, *>
                    val intent = Intent(this, PlayerActivity::class.java)
                        .putExtra("url", args?.get("url") as? String)
                        .putExtra("isFile", args?.get("isFile") as? Boolean ?: false)
                        .putExtra("blockAds", args?.get("blockAds") as? Boolean ?: true)
                    startActivity(intent)
                    result.success(null)
                }
                "startNotifier" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
                        android.content.pm.PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 77)
                    }
                    try {
                        NotifierService.start(applicationContext)
                    } catch (e: Exception) {
                        // Could not start right now (restricted); it retries at next launch.
                    }
                    result.success(null)
                }
                "stopNotifier" -> {
                    NotifierService.stop(applicationContext)
                    result.success(null)
                }
                "requestBatteryExemption" -> {
                    try {
                        val i = Intent(
                            android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            android.net.Uri.parse("package:$packageName"),
                        )
                        startActivity(i)
                    } catch (e: Exception) {
                        // Not available on this device.
                    }
                    result.success(null)
                }
                "refreshBlocklist" -> {
                    AdBlock.refresh(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        val registry = flutterEngine.platformViewsController.registry
        registry.registerViewFactory("hivvo/webview", AdBlockWebViewFactory())
        registry.registerViewFactory("hivvo/video", NativeVideoViewFactory())
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialInvite = inviteCode(intent)
        initialShare = sharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val code = inviteCode(intent)
        if (code != null) channel?.invokeMethod("invite", code)
        val shared = sharedText(intent)
        if (shared != null) channel?.invokeMethod("share", shared)
    }

    /** Text sent to Hivvo from another app's Share menu. */
    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("text/") != true) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)?.takeIf { it.isNotBlank() }
    }

    private fun prefs() = getSharedPreferences("hivvo", MODE_PRIVATE)

    private fun inviteCode(intent: Intent?): String? {
        val data = intent?.data ?: return null
        val segments = data.pathSegments
        return when (data.scheme) {
            "hivvo" -> segments.firstOrNull()
            else -> if (segments.firstOrNull() == "join") segments.getOrNull(1) else null
        }
    }

    override fun onResume() {
        super.onResume()
        HivvoState.foreground = true
    }

    override fun onPause() {
        HivvoState.foreground = false
        super.onPause()
    }

    /** Leaving the app while a video is on screen keeps it playing in a small window. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (playerActive) enterPip()
    }

    private fun enterPip() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            enterPictureInPictureMode(
                PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build(),
            )
        } catch (e: Exception) {
            // Not allowed on this device or by the user: ignore.
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pip", isInPictureInPictureMode)
    }
}
