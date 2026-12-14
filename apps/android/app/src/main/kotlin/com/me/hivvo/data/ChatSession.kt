package com.me.hivvo.data

import io.ktor.client.HttpClient
import io.ktor.client.plugins.websocket.webSocket
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

enum class SocketStatus { Connecting, Open, Closed }

/**
 * Live connection to one channel's Durable Object. Keeps the message list in sync and
 * reconnects with exponential backoff when the socket drops. Nothing is cached on disk.
 */
class ChatSession(
    private val client: HttpClient,
    baseUrl: String,
    private val token: String,
    val channelId: String,
    private val scope: CoroutineScope,
    private val onKicked: () -> Unit = {},
) {
    private val _messages = MutableStateFlow<List<ChatMessage>>(emptyList())
    private val _online = MutableStateFlow(0)
    private val _status = MutableStateFlow(SocketStatus.Connecting)
    private val _error = MutableStateFlow<String?>(null)

    val messages: StateFlow<List<ChatMessage>> = _messages
    val online: StateFlow<Int> = _online
    val status: StateFlow<SocketStatus> = _status
    val error: StateFlow<String?> = _error

    private companion object {
        /** Close code the server uses when a member is removed from the community. */
        const val KICKED_CODE: Short = 4003
    }

    private val outbox = Channel<String>(Channel.BUFFERED)
    private var job: Job? = null

    private val wsUrl: String =
        baseUrl.replaceFirst("https://", "wss://").replaceFirst("http://", "ws://") +
            "/api/channels/$channelId/ws?token=$token"

    fun start() {
        if (job != null) return
        job = scope.launch {
            var attempt = 0
            var wasKicked = false
            while (isActive) {
                _status.value = SocketStatus.Connecting
                try {
                    client.webSocket(urlString = wsUrl) {
                        _status.value = SocketStatus.Open
                        attempt = 0
                        val sender = launch {
                            for (text in outbox) {
                                send(Frame.Text(text))
                            }
                        }
                        try {
                            for (frame in incoming) {
                                if (frame is Frame.Text) handle(frame.readText())
                            }
                            val reason = closeReason.await()
                            if (reason != null && reason.code == KICKED_CODE) wasKicked = true
                        } finally {
                            sender.cancel()
                        }
                    }
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    // Fall through to the retry delay below.
                }
                if (!isActive) break
                if (wasKicked) {
                    _status.value = SocketStatus.Closed
                    onKicked()
                    break
                }
                _status.value = SocketStatus.Closed
                val wait = minOf(1000L shl minOf(attempt, 4), 15_000L)
                attempt++
                delay(wait)
            }
        }
    }

    fun stop() {
        job?.cancel()
        job = null
        outbox.close()
    }

    fun clearError() {
        _error.value = null
    }

    fun sendMessage(content: String) = enqueue(buildJsonObject {
        put("type", "send")
        put("content", content)
    })

    fun edit(id: String, content: String) = enqueue(buildJsonObject {
        put("type", "edit")
        put("id", id)
        put("content", content)
    })

    fun delete(id: String) = enqueue(buildJsonObject {
        put("type", "delete")
        put("id", id)
    })

    fun react(id: String, emoji: String) = enqueue(buildJsonObject {
        put("type", "react")
        put("id", id)
        put("emoji", emoji)
    })

    private fun enqueue(event: JsonObject) {
        outbox.trySend(event.toString())
    }

    private fun handle(raw: String) {
        val obj: JsonObject = try {
            AppJson.parseToJsonElement(raw).jsonObject
        } catch (e: Exception) {
            return
        }
        val type = obj["type"]?.jsonPrimitive?.content ?: return
        try {
            when (type) {
                "history" -> {
                    val list = AppJson.decodeFromJsonElement(
                        ListSerializer(ChatMessage.serializer()),
                        obj.getValue("messages"),
                    )
                    _messages.value = list
                }
                "message" -> {
                    val message = decodeMessage(obj)
                    val current = _messages.value
                    if (current.none { it.id == message.id }) _messages.value = current + message
                }
                "edited" -> {
                    val message = decodeMessage(obj)
                    _messages.value = _messages.value.map { if (it.id == message.id) message else it }
                }
                "deleted" -> {
                    val id = obj.getValue("id").jsonPrimitive.content
                    _messages.value = _messages.value.filterNot { it.id == id }
                }
                "reactions" -> {
                    val id = obj.getValue("id").jsonPrimitive.content
                    val reactions = AppJson.decodeFromJsonElement(
                        MapSerializer(String.serializer(), ListSerializer(String.serializer())),
                        obj.getValue("reactions"),
                    )
                    _messages.value = _messages.value.map {
                        if (it.id == id) it.copy(reactions = reactions) else it
                    }
                }
                "presence" -> {
                    _online.value = (obj["online"] as? JsonPrimitive)?.intOrNull ?: 0
                }
                "error" -> {
                    _error.value = obj["error"]?.jsonPrimitive?.content ?: "generic"
                }
            }
        } catch (e: Exception) {
            // Ignore frames we cannot understand rather than dropping the connection.
        }
    }

    private fun decodeMessage(obj: JsonObject): ChatMessage =
        AppJson.decodeFromJsonElement(ChatMessage.serializer(), obj.getValue("message"))
}
