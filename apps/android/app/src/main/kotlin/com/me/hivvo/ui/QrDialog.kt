package com.me.hivvo.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

/** Shows a QR code for the invite [link]. Always black on white so every scanner reads it. */
@Composable
fun QrDialog(link: String, onDismiss: () -> Unit) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val clipboard = LocalClipboardManager.current
    val matrix = remember(link) {
        try {
            QRCodeWriter().encode(
                link,
                BarcodeFormat.QR_CODE,
                0,
                0,
                mapOf(EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M, EncodeHintType.MARGIN to 0),
            )
        } catch (e: Exception) {
            null
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = if (c.dark) c.bg else Color.White,
        title = { Text(s.qrTitle, color = c.text) },
        text = {
            Column(
                Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (matrix != null) {
                    Canvas(
                        Modifier
                            .size(220.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.White)
                            .padding(12.dp),
                    ) {
                        val n = matrix.width
                        val cell = size.width / n
                        for (y in 0 until n) {
                            for (x in 0 until n) {
                                if (matrix[x, y]) {
                                    drawRect(
                                        Color.Black,
                                        topLeft = Offset(x * cell, y * cell),
                                        size = Size(cell + 0.5f, cell + 0.5f),
                                    )
                                }
                            }
                        }
                    }
                }
                Text(s.qrHint, color = c.muted)
                Text(link, color = c.accent)
            }
        },
        confirmButton = {
            TextButton(onClick = { clipboard.setText(AnnotatedString(link)) }) {
                Text(s.copyLink, color = c.accent)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(s.cancel, color = c.muted) }
        },
    )
}
