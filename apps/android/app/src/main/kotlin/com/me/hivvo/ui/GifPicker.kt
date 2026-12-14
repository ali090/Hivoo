package com.me.hivvo.ui

import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.os.Build
import android.widget.ImageView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.me.hivvo.AppController
import com.me.hivvo.data.ApiException
import com.me.hivvo.data.GifResult
import kotlinx.coroutines.delay
import java.nio.ByteBuffer

/** Search + grid of GIFs (still frames). Tapping one calls [onPick] with the GIF URL. */
@Composable
fun GifPicker(controller: AppController, onPick: (String) -> Unit) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    var query by remember { mutableStateOf("") }
    var gifs by remember { mutableStateOf<List<GifResult>>(emptyList()) }
    var next by remember { mutableStateOf<Int?>(null) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var pageRequest by remember { mutableStateOf<Int?>(null) }

    // Debounced search; an empty query shows trending.
    LaunchedEffect(query) {
        delay(350)
        loading = true
        error = null
        try {
            val result = controller.gifs(query.trim(), 0)
            gifs = result.gifs
            next = result.next
        } catch (e: ApiException) {
            gifs = emptyList()
            next = null
            error = e.code
        }
        loading = false
    }

    Column(
        Modifier
            .fillMaxWidth()
            .height(300.dp)
            .background(c.glass)
            .padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        GlassField(
            value = query,
            onValueChange = { query = it },
            label = s.searchGifs,
            modifier = Modifier.fillMaxWidth(),
        )
        val message = error
        if (message != null) {
            Text(s.error(message), color = c.danger)
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(3),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.weight(1f),
            ) {
                items(gifs, key = { it.id }) { gif -> GifCell(controller, gif) { onPick(gif.url) } }
                val more = next
                if (more != null) {
                    item {
                        Text(
                            if (loading) s.loading else s.loadMore,
                            color = c.accent,
                            modifier = Modifier
                                .clickable(enabled = !loading) {
                                    loading = true
                                    pageRequest = more
                                }
                                .padding(12.dp),
                        )
                    }
                }
            }
        }
    }

    // Load more pages when requested.
    val requested = pageRequest
    LaunchedEffect(requested) {
        val offset = requested ?: return@LaunchedEffect
        try {
            val result = controller.gifs(query.trim(), offset)
            gifs = gifs + result.gifs.filter { n -> gifs.none { it.id == n.id } }
            next = result.next
        } catch (e: ApiException) {
            error = e.code
        }
        loading = false
        pageRequest = null
    }
}

@Composable
private fun GifCell(controller: AppController, gif: GifResult, onClick: () -> Unit) {
    val c = LocalHivvo.current
    val image by produceState<ImageBitmap?>(null, gif.still) { value = controller.loadImage(gif.still) }
    val ratio = if (gif.width > 0 && gif.height > 0) gif.width.toFloat() / gif.height else 1f
    Box(
        Modifier
            .aspectRatio(ratio.coerceIn(0.6f, 1.8f))
            .clip(RoundedCornerShape(8.dp))
            .background(c.glassStrong)
            .clickable(onClick = onClick),
    ) {
        val bitmap = image
        if (bitmap != null) {
            Image(bitmap, contentDescription = gif.title, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
        }
    }
}

/** An animated GIF inside a chat bubble (static frame below Android 9). */
@Composable
fun GifImage(controller: AppController, url: String) {
    val c = LocalHivvo.current
    val bytes by produceState<ByteArray?>(null, url) { value = controller.loadBytes(url) }
    val data = bytes
    val ratio = remember(data) {
        if (data == null) {
            1.5f
        } else {
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
            if (bounds.outWidth > 0 && bounds.outHeight > 0) {
                (bounds.outWidth.toFloat() / bounds.outHeight).coerceIn(0.5f, 2.5f)
            } else {
                1.5f
            }
        }
    }
    Box(
        Modifier
            .width(220.dp)
            .aspectRatio(ratio)
            .clip(RoundedCornerShape(12.dp))
            .background(c.glassStrong),
    ) {
        if (data != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val drawable = remember(data) {
                    try {
                        ImageDecoder.decodeDrawable(ImageDecoder.createSource(ByteBuffer.wrap(data)))
                    } catch (e: Exception) {
                        null
                    }
                }
                if (drawable != null) {
                    AndroidView(
                        factory = { context ->
                            ImageView(context).apply { scaleType = ImageView.ScaleType.FIT_CENTER }
                        },
                        update = { view ->
                            view.setImageDrawable(drawable)
                            (drawable as? AnimatedImageDrawable)?.apply {
                                repeatCount = AnimatedImageDrawable.REPEAT_INFINITE
                                start()
                            }
                        },
                        modifier = Modifier.matchParentSize(),
                    )
                }
            } else {
                val bitmap = remember(data) {
                    android.graphics.BitmapFactory.decodeByteArray(data, 0, data.size)?.asImageBitmap()
                }
                if (bitmap != null) Image(bitmap, contentDescription = "GIF", modifier = Modifier.matchParentSize())
            }
        }
    }
}
