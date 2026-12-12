package com.me.hivvo.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.clickable
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.me.hivvo.AppController

@Composable
fun AuthScreen(controller: AppController) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    var registerMode by remember { mutableStateOf(false) }
    var email by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    AppBackdrop {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .systemBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            HivvoLogo(size = 120.dp)
            Spacer(Modifier.height(8.dp))
            Text("Hivvo", color = c.text, style = screenTitleStyle())
            Text(s.tagline, color = c.muted, textAlign = TextAlign.Center)
            Spacer(Modifier.height(24.dp))

            Glass(modifier = Modifier.fillMaxWidth(), strong = false) {
                Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    GlassField(
                        value = email,
                        onValueChange = { email = it },
                        label = s.email,
                        keyboardType = KeyboardType.Email,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (registerMode) {
                        GlassField(
                            value = username,
                            onValueChange = { username = it },
                            label = s.username,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    GlassField(
                        value = password,
                        onValueChange = { password = it },
                        label = s.password,
                        password = true,
                        modifier = Modifier.fillMaxWidth(),
                    )

                    val message = error
                    if (message != null) {
                        Text(s.error(message), color = c.danger)
                    }

                    if (busy) {
                        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = c.accent)
                        }
                    } else {
                        PrimaryButton(
                            text = if (registerMode) s.register else s.login,
                            modifier = Modifier.fillMaxWidth(),
                            enabled = email.isNotBlank() && password.isNotEmpty() &&
                                (!registerMode || username.isNotBlank()),
                            onClick = {
                                busy = true
                                error = null
                                val fail: (String) -> Unit = {
                                    busy = false
                                    error = it
                                }
                                if (registerMode) controller.register(email, username, password, fail)
                                else controller.login(email, password, fail)
                            },
                        )
                    }
                }
            }

            Spacer(Modifier.height(16.dp))
            Text(
                text = if (registerMode) s.haveAccount else s.noAccount,
                color = c.accent,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clickable {
                        registerMode = !registerMode
                        error = null
                    }
                    .padding(8.dp),
            )
        }
    }
}
