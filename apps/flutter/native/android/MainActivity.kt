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
                "setPlayerActive" -> {
                    playerActive = call.arguments == true
                    result.success(null)
                }
                "enterPip" -> {
                    enterPip()
                    result.success(null)
                }
                "refreshBlocklist" -> {
                    AdBlock.refresh(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        flutterEngine.platformViewsController.registry
            .registerViewFactory("hivvo/webview", AdBlockWebViewFactory())
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialInvite = inviteCode(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val code = inviteCode(intent)
        if (code != null) channel?.invokeMethod("invite", code)
    }

    private fun inviteCode(intent: Intent?): String? {
        val data = intent?.data ?: return null
        val segments = data.pathSegments
        return when (data.scheme) {
            "hivvo" -> segments.firstOrNull()
            else -> if (segments.firstOrNull() == "join") segments.getOrNull(1) else null
        }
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
