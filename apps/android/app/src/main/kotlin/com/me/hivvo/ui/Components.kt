package com.me.hivvo.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.me.hivvo.R
import com.me.hivvo.data.Settings
import kotlin.math.sqrt

/** Pointy-top hexagon: the honeycomb motif from the Hivvo icon. */
val HexShape: Shape = GenericShape { size, _ ->
    val w = size.width
    val h = size.height
    moveTo(w * 0.5f, 0f)
    lineTo(w, h * 0.25f)
    lineTo(w, h * 0.75f)
    lineTo(w * 0.5f, h)
    lineTo(0f, h * 0.75f)
    lineTo(0f, h * 0.25f)
    close()
}

/** Whole-app background: base colour plus two soft glows. */
@Composable
fun AppBackdrop(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val c = LocalHivvo.current
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(c.bg)
            .drawBehind {
                drawRect(
                    Brush.radialGradient(
                        colors = listOf(c.glow1, Color.Transparent),
                        center = Offset(size.width * 0.12f, size.height * 0.06f),
                        radius = size.maxDimension * 0.7f,
                    ),
                )
                drawRect(
                    Brush.radialGradient(
                        colors = listOf(c.glow2, Color.Transparent),
                        center = Offset(size.width * 0.95f, size.height * 0.95f),
                        radius = size.maxDimension * 0.7f,
                    ),
                )
            },
        content = content,
    )
}

/** The user-selectable chat background. */
@Composable
fun ChatBackdrop(kind: String, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val c = LocalHivvo.current
    val a = c.accent
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(c.bg)
            .drawBehind {
                when (kind) {
                    Settings.BG_PLAIN -> Unit
                    Settings.BG_HIVE -> {
                        val r = 30.dp.toPx()
                        val w = sqrt(3f) * r
                        val rowStep = 1.5f * r
                        val color = a.copy(alpha = if (c.dark) 0.12f else 0.20f)
                        val stroke = Stroke(width = 1.dp.toPx())
                        var row = 0
                        var y = 0f
                        while (y < size.height + r) {
                            var x = if (row % 2 == 0) 0f else w / 2f
                            while (x < size.width + w) {
                                val path = Path()
                                for (i in 0 until 6) {
                                    val angle = Math.toRadians((60.0 * i) - 30.0)
                                    val px = x + (r * Math.cos(angle)).toFloat()
                                    val py = y + (r * Math.sin(angle)).toFloat()
                                    if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
                                }
                                path.close()
                                drawPath(path, color, style = stroke)
                                x += w
                            }
                            y += rowStep
                            row++
                        }
                    }
                    Settings.BG_AURORA -> drawRect(
                        Brush.linearGradient(
                            listOf(
                                Color(0xFF1B6FFF).copy(alpha = 0.35f),
                                a.copy(alpha = 0.30f),
                                Color(0xFF8B5CFF).copy(alpha = 0.30f),
                            ),
                            start = Offset(0f, 0f),
                            end = Offset(size.width, size.height),
                        ),
                    )
                    Settings.BG_SUNSET -> drawRect(
                        Brush.verticalGradient(
                            listOf(
                                Color(0xFF7A3CFF).copy(alpha = 0.32f),
                                Color(0xFFFF5D8F).copy(alpha = 0.30f),
                                Color(0xFFFFA23A).copy(alpha = 0.34f),
                            ),
                        ),
                    )
                    Settings.BG_FOREST -> drawRect(
                        Brush.verticalGradient(
                            listOf(
                                Color(0xFF0E5A3A).copy(alpha = 0.40f),
                                Color(0xFF2FA866).copy(alpha = 0.26f),
                                Color(0xFF9BD65A).copy(alpha = 0.22f),
                            ),
                        ),
                    )
                    else -> {
                        drawRect(
                            Brush.radialGradient(
                                colors = listOf(c.glow1, Color.Transparent),
                                center = Offset(size.width * 0.15f, size.height * 0.1f),
                                radius = size.maxDimension * 0.7f,
                            ),
                        )
                        drawRect(
                            Brush.radialGradient(
                                colors = listOf(c.glow2, Color.Transparent),
                                center = Offset(size.width * 0.9f, size.height * 0.9f),
                                radius = size.maxDimension * 0.7f,
                            ),
                        )
                    }
                }
            },
        content = content,
    )
}

/** Translucent "glass" panel with a hairline border. */
@Composable
fun Glass(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(18.dp),
    strong: Boolean = false,
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val c = LocalHivvo.current
    var m = modifier
        .clip(shape)
        .background(if (strong) c.glassStrong else c.glass)
        .border(1.dp, c.border, shape)
    if (onClick != null) m = m.clickable(onClick = onClick)
    Box(modifier = m, content = content)
}

@Composable
fun HexAvatar(text: String, size: Dp = 44.dp, modifier: Modifier = Modifier) {
    val c = LocalHivvo.current
    Box(
        modifier = modifier
            .size(size)
            .clip(HexShape)
            .background(Brush.linearGradient(listOf(c.accent, c.accent.copy(alpha = 0.55f)))),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text.take(1).uppercase(),
            color = c.onAccent,
            fontWeight = FontWeight.Bold,
            fontSize = (size.value * 0.4f).sp,
        )
    }
}

@Composable
fun HivvoLogo(size: Dp, modifier: Modifier = Modifier) {
    Image(
        painter = painterResource(R.drawable.hivvo_logo),
        contentDescription = "Hivvo",
        modifier = modifier.size(size),
    )
}

@Composable
fun PrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val c = LocalHivvo.current
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier = modifier
            .clip(shape)
            .background(
                Brush.linearGradient(
                    listOf(c.accent, c.accent.copy(alpha = 0.75f)),
                ),
                alpha = if (enabled) 1f else 0.4f,
            )
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = c.onAccent, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun GlassField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    password: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
    singleLine: Boolean = true,
) {
    val c = LocalHivvo.current
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = singleLine,
        visualTransformation = if (password) PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = if (password) KeyboardType.Password else keyboardType),
        shape = RoundedCornerShape(14.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = c.text,
            unfocusedTextColor = c.text,
            focusedBorderColor = c.accent,
            unfocusedBorderColor = c.border,
            focusedLabelColor = c.accent,
            unfocusedLabelColor = c.muted,
            cursorColor = c.accent,
            focusedContainerColor = c.inputBg,
            unfocusedContainerColor = c.inputBg,
        ),
        modifier = modifier,
    )
}

@Composable
fun screenTitleStyle() = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold)
