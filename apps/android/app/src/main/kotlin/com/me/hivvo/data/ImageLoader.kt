package com.me.hivvo.data

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.request.get
import io.ktor.http.contentLength
import io.ktor.http.isSuccess
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Tiny in-memory image loader for link-preview thumbnails (no disk cache, no extra libraries). */
class ImageLoader(private val client: HttpClient) {
    private val cache = LruCache<String, ImageBitmap>(24)

    suspend fun load(url: String): ImageBitmap? {
        cache.get(url)?.let { return it }
        return withContext(Dispatchers.IO) {
            try {
                val response = client.get(url)
                if (!response.status.isSuccess()) return@withContext null
                if ((response.contentLength() ?: 0L) > MAX_BYTES) return@withContext null
                val bytes = response.body<ByteArray>()
                if (bytes.size > MAX_BYTES) return@withContext null

                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                var sample = 1
                while (bounds.outWidth / sample > 1000) sample *= 2
                val options = BitmapFactory.Options().apply { inSampleSize = sample }
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                    ?: return@withContext null
                val image = bitmap.asImageBitmap()
                cache.put(url, image)
                image
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                null
            }
        }
    }

    private val bytesCache = LruCache<String, ByteArray>(6)

    /** Raw bytes (for animated GIFs); small in-memory cache, capped at 8 MB per file. */
    suspend fun loadBytes(url: String): ByteArray? {
        bytesCache.get(url)?.let { return it }
        return withContext(Dispatchers.IO) {
            try {
                val response = client.get(url)
                if (!response.status.isSuccess()) return@withContext null
                if ((response.contentLength() ?: 0L) > 8_000_000L) return@withContext null
                val bytes = response.body<ByteArray>()
                if (bytes.size > 8_000_000) return@withContext null
                bytesCache.put(url, bytes)
                bytes
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                null
            }
        }
    }

    private companion object {
        const val MAX_BYTES = 6_000_000L
    }
}
