package com.me.hivvo.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.me.hivvo.AppController
import com.me.hivvo.data.Settings

@Composable
fun SettingsScreen(controller: AppController) {
    BackHandler { controller.back() }
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val settings by controller.settings.collectAsState()
    var hue by remember { mutableFloatStateOf(170f) }

    AppBackdrop {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = { controller.back() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = s.back, tint = c.text)
                }
                Text(s.settings, color = c.text, style = screenTitleStyle())
            }

            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Section(s.themeLabel) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OptionChip(s.themeSystem, settings.theme == Settings.THEME_SYSTEM) {
                            controller.setTheme(Settings.THEME_SYSTEM)
                        }
                        OptionChip(s.themeDark, settings.theme == Settings.THEME_DARK) {
                            controller.setTheme(Settings.THEME_DARK)
                        }
                        OptionChip(s.themeLight, settings.theme == Settings.THEME_LIGHT) {
                            controller.setTheme(Settings.THEME_LIGHT)
                        }
                    }
                }

                Section(s.languageLabel) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OptionChip(s.languageSystem, settings.language == Settings.LANG_SYSTEM) {
                            controller.setLanguage(Settings.LANG_SYSTEM)
                        }
                        OptionChip("العربية", settings.language == Settings.LANG_AR) {
                            controller.setLanguage(Settings.LANG_AR)
                        }
                        OptionChip("English", settings.language == Settings.LANG_EN) {
                            controller.setLanguage(Settings.LANG_EN)
                        }
                    }
                }

                Section(s.accentLabel) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (argb in AccentPresets) {
                            val selected = settings.accent == argb
                            Box(
                                Modifier
                                    .size(44.dp)
                                    .clip(HexShape)
                                    .background(Color(argb))
                                    .border(if (selected) 3.dp else 0.dp, if (selected) c.text else Color.Transparent, HexShape)
                                    .clickable { controller.setAccent(argb) },
                                contentAlignment = Alignment.Center,
                            ) {
                                if (selected) Text("✓", color = Color.White, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    Text(s.customColor, color = c.muted)
                    val previewColor = Color.hsv(hue, 0.75f, 0.95f)
                    Slider(
                        value = hue,
                        onValueChange = { hue = it },
                        valueRange = 0f..360f,
                        onValueChangeFinished = { controller.setAccent(Color.hsv(hue, 0.75f, 0.95f).toArgb()) },
                        colors = SliderDefaults.colors(thumbColor = previewColor, activeTrackColor = previewColor),
                    )
                }

                Section(s.linkPreviewsLabel) {
                    ToggleRow(s.blurSensitiveLabel, s.blurSensitiveHint, settings.blurSensitive) {
                        controller.setBlurSensitive(it)
                    }
                    ToggleRow(s.blockAdsLabel, s.blockAdsHint, settings.blockAds) {
                        controller.setBlockAds(it)
                    }
                }

                Section(s.chatBackgroundLabel) {
                    val options = listOf(
                        Settings.BG_GLOW to s.bgGlow,
                        Settings.BG_PLAIN to s.bgPlain,
                        Settings.BG_HIVE to s.bgHive,
                        Settings.BG_AURORA to s.bgAurora,
                        Settings.BG_SUNSET to s.bgSunset,
                        Settings.BG_FOREST to s.bgForest,
                    )
                    for (rowItems in options.chunked(3)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            for ((kind, label) in rowItems) {
                                OptionChip(label, settings.chatBackground == kind) {
                                    controller.setChatBackground(kind)
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    // Live preview
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(150.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .border(1.dp, c.border, RoundedCornerShape(18.dp)),
                    ) {
                        ChatBackdrop(settings.chatBackground) {
                            Column(
                                Modifier.fillMaxSize().padding(12.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Box(
                                    Modifier
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(c.bubbleOther)
                                        .padding(horizontal = 12.dp, vertical = 8.dp),
                                ) { Text("Hivvo 🐝", color = c.text) }
                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                                    Box(
                                        Modifier
                                            .clip(RoundedCornerShape(16.dp))
                                            .background(Brush.linearGradient(listOf(c.accent, c.accent.copy(alpha = 0.78f))))
                                            .padding(horizontal = 12.dp, vertical = 8.dp),
                                    ) { Text("👍", color = c.onAccent) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    val c = LocalHivvo.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, color = c.text, fontWeight = FontWeight.Bold)
        content()
    }
}

@Composable
private fun OptionChip(label: String, selected: Boolean, onClick: () -> Unit) {
    val c = LocalHivvo.current
    val shape = RoundedCornerShape(50)
    if (selected) {
        Box(
            Modifier
                .clip(shape)
                .background(c.accent)
                .clickable(onClick = onClick)
                .padding(horizontal = 16.dp, vertical = 9.dp),
        ) { Text(label, color = c.onAccent, fontWeight = FontWeight.SemiBold, maxLines = 1) }
    } else {
        Glass(shape = shape, onClick = onClick) {
            Text(label, color = c.text, maxLines = 1, modifier = Modifier.padding(horizontal = 16.dp, vertical = 9.dp))
        }
    }
}

@Composable
private fun ToggleRow(title: String, hint: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    val c = LocalHivvo.current
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = c.text, fontWeight = FontWeight.Medium)
            Text(hint, color = c.muted)
        }
        Switch(
            checked = checked,
            onCheckedChange = onChange,
            colors = SwitchDefaults.colors(checkedTrackColor = c.accent, checkedThumbColor = c.onAccent),
        )
    }
}
