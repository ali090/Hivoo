package com.me.hivvo.ui

import android.app.Activity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.LayoutDirection
import androidx.core.view.WindowCompat
import com.me.hivvo.data.Settings
import java.util.Locale

@Immutable
class HivvoColors(
    val dark: Boolean,
    val accent: Color,
    val onAccent: Color,
    val bg: Color,
    val glow1: Color,
    val glow2: Color,
    val glass: Color,
    val glassStrong: Color,
    val border: Color,
    val text: Color,
    val muted: Color,
    val bubbleOther: Color,
    val inputBg: Color,
    val danger: Color,
)

fun buildColors(dark: Boolean, accent: Color): HivvoColors {
    val onAccent = if (accent.luminance() > 0.38f) Color(0xFF05201E) else Color.White
    return if (dark) {
        HivvoColors(
            dark = true,
            accent = accent,
            onAccent = onAccent,
            bg = Color(0xFF04100F),
            glow1 = accent.copy(alpha = 0.28f),
            glow2 = Color(0xFF0A788C).copy(alpha = 0.22f),
            glass = Color.White.copy(alpha = 0.06f),
            glassStrong = Color.White.copy(alpha = 0.11f),
            border = Color.White.copy(alpha = 0.13f),
            text = Color(0xFFE8FBF9),
            muted = Color(0xFFE8FBF9).copy(alpha = 0.62f),
            bubbleOther = Color.White.copy(alpha = 0.09f),
            inputBg = Color.Black.copy(alpha = 0.28f),
            danger = Color(0xFFFF6B7A),
        )
    } else {
        HivvoColors(
            dark = false,
            accent = accent,
            onAccent = onAccent,
            bg = Color(0xFFEAFBF8),
            glow1 = accent.copy(alpha = 0.35f),
            glow2 = Color(0xFF78C8FF).copy(alpha = 0.28f),
            glass = Color.White.copy(alpha = 0.55f),
            glassStrong = Color.White.copy(alpha = 0.82f),
            border = Color(0xFF04100F).copy(alpha = 0.10f),
            text = Color(0xFF072523),
            muted = Color(0xFF072523).copy(alpha = 0.62f),
            bubbleOther = Color.White.copy(alpha = 0.88f),
            inputBg = Color.White.copy(alpha = 0.7f),
            danger = Color(0xFFD62839),
        )
    }
}

val LocalHivvo = staticCompositionLocalOf { buildColors(true, Color(Settings.DEFAULT_ACCENT)) }

/** Accent swatches offered in Settings (ARGB). */
val AccentPresets: List<Int> = listOf(
    0xFF19D3C5.toInt(), // turquoise (default)
    0xFFF2B01E.toInt(), // honey
    0xFF8B7CFF.toInt(), // violet
    0xFFFF5D8F.toInt(), // rose
    0xFF3DA9FF.toInt(), // sky
    0xFF8BD450.toInt(), // lime
)

@Composable
fun HivvoTheme(settings: Settings, content: @Composable () -> Unit) {
    val dark = when (settings.theme) {
        Settings.THEME_DARK -> true
        Settings.THEME_LIGHT -> false
        else -> isSystemInDarkTheme()
    }
    val arabic = when (settings.language) {
        Settings.LANG_AR -> true
        Settings.LANG_EN -> false
        else -> Locale.getDefault().language == "ar"
    }
    val strings = if (arabic) StringsAr else StringsEn
    val direction = if (arabic) LayoutDirection.Rtl else LayoutDirection.Ltr
    val colors = buildColors(dark, Color(settings.accent))

    val scheme = if (dark) {
        darkColorScheme(
            primary = colors.accent,
            onPrimary = colors.onAccent,
            background = colors.bg,
            onBackground = colors.text,
            surface = colors.bg,
            onSurface = colors.text,
            error = colors.danger,
        )
    } else {
        lightColorScheme(
            primary = colors.accent,
            onPrimary = colors.onAccent,
            background = colors.bg,
            onBackground = colors.text,
            surface = colors.bg,
            onSurface = colors.text,
            error = colors.danger,
        )
    }

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window
            if (window != null) {
                val controller = WindowCompat.getInsetsController(window, view)
                controller.isAppearanceLightStatusBars = !dark
                controller.isAppearanceLightNavigationBars = !dark
            }
        }
    }

    CompositionLocalProvider(
        LocalHivvo provides colors,
        LocalStrings provides strings,
        LocalLayoutDirection provides direction,
    ) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
