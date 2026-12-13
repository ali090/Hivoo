package com.me.hivvo

import android.os.Bundle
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
}
