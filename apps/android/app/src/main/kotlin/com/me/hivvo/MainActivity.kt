package com.me.hivvo

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.me.hivvo.ui.AppBackdrop
import com.me.hivvo.ui.AuthScreen
import com.me.hivvo.ui.ChatScreen
import com.me.hivvo.ui.HivvoLogo
import com.me.hivvo.ui.HivvoTheme
import com.me.hivvo.ui.HomeScreen
import com.me.hivvo.ui.MembersScreen
import com.me.hivvo.ui.PlayerScreen
import com.me.hivvo.ui.SettingsScreen
import androidx.compose.ui.unit.dp
import org.koin.android.ext.android.inject

class MainActivity : ComponentActivity() {
    private val controller: AppController by inject()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        handleIntent(intent)
        setContent {
            val settings by controller.settings.collectAsState()
            HivvoTheme(settings) {
                val auth by controller.auth.collectAsState()
                val screen by controller.screen.collectAsState()
                when (auth) {
                    AuthState.Loading -> AppBackdrop {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            HivvoLogo(size = 120.dp)
                        }
                    }
                    AuthState.LoggedOut -> AuthScreen(controller)
                    is AuthState.LoggedIn -> when (val current = screen) {
                        Screen.Home -> HomeScreen(controller)
                        is Screen.Chat -> ChatScreen(controller, current.channel)
                        Screen.Members -> MembersScreen(controller)
                        Screen.SettingsScreen -> SettingsScreen(controller)
                        is Screen.Player -> PlayerScreen(controller, current.url, current.isFile)
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val data = intent?.data ?: return
        val code = when (data.scheme) {
            "hivvo" -> data.pathSegments.firstOrNull()
            else -> if (data.pathSegments.firstOrNull() == "join") data.pathSegments.getOrNull(1) else null
        }
        if (code != null) controller.handleInvite(code)
        // Consume it so rotation or re-creation does not join twice.
        intent.data = null
    }

    /** Leaving the app while a video is on screen keeps it playing in a small window. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (controller.screen.value is Screen.Player) enterPip()
    }

    fun enterPip() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            enterPictureInPictureMode(
                PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build(),
            )
        } catch (e: Exception) {
            // PiP not allowed on this device or by the user: ignore.
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        controller.setInPip(isInPictureInPictureMode)
    }
}
