package com.me.hivvo.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/**
 * Single-field dialog. [submit] receives the text and a callback that must be invoked with
 * null on success or an error code on failure.
 */
@Composable
fun InputDialog(
    title: String,
    label: String,
    confirm: String,
    onDismiss: () -> Unit,
    submit: (String, (String?) -> Unit) -> Unit,
    hint: String? = null,
    maxLength: Int = 40,
) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    var text by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        containerColor = if (c.dark) c.bg else Color.White,
        title = { Text(title, color = c.text) },
        text = {
            Column {
                GlassField(
                    value = text,
                    onValueChange = { if (it.length <= maxLength) text = it },
                    label = label,
                    modifier = Modifier.fillMaxWidth(),
                )
                if (hint != null) {
                    Spacer(Modifier.height(6.dp))
                    Text(hint, color = c.muted)
                }
                val message = error
                if (message != null) {
                    Spacer(Modifier.height(6.dp))
                    Text(s.error(message), color = c.danger)
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = text.isNotBlank() && !busy,
                onClick = {
                    busy = true
                    error = null
                    submit(text) { result ->
                        busy = false
                        if (result == null) onDismiss() else error = result
                    }
                },
            ) { Text(confirm, color = c.accent) }
        },
        dismissButton = {
            TextButton(enabled = !busy, onClick = onDismiss) { Text(s.cancel, color = c.muted) }
        },
    )
}
