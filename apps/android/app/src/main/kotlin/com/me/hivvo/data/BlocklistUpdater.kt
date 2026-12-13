package com.me.hivvo.data

import android.content.Context
import com.me.hivvo.ui.AdBlock
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.statement.bodyAsText
import io.ktor.http.isSuccess
import kotlinx.coroutines.CancellationException
import java.io.File

/**
 * Keeps the ad-host list fresh: loads the saved copy at startup, then re-downloads it
 * when it is older than a week. Source: StevenBlack/hosts (MIT), unified adware + malware list.
 */
class BlocklistUpdater(private val context: Context, private val client: HttpClient) {
    private val file: File get() = File(context.filesDir, "blocklist_hosts.txt")

    suspend fun run() {
        try {
            val saved = file
            if (saved.exists()) AdBlock.setExtra(AdBlock.parseList(saved.readText()))

            val stale = !saved.exists() || System.currentTimeMillis() - saved.lastModified() > WEEK_MS
            if (!stale) return
            val response = client.get(SOURCE)
            if (!response.status.isSuccess()) return
            val text = response.bodyAsText()
            if (text.length !in 10_000..12_000_000) return
            val parsed = AdBlock.parseList(text)
            if (parsed.size < 1000) return
            saved.writeText(text)
            AdBlock.setExtra(parsed)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // Offline or blocked: the built-in list keeps working.
        }
    }

    private companion object {
        const val SOURCE = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
        const val WEEK_MS = 7L * 24 * 60 * 60 * 1000
    }
}
