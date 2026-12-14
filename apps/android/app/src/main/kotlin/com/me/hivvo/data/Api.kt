package com.me.hivvo.data

import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.websocket.WebSockets
import io.ktor.client.request.header
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.encodeURLParameter
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.content.TextContent
import io.ktor.http.isSuccess
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

val AppJson = Json {
    ignoreUnknownKeys = true
    isLenient = true
}

fun createHttpClient(): HttpClient = HttpClient(OkHttp) {
    expectSuccess = false
    install(WebSockets) {
        pingInterval = 20_000
    }
}

/**
 * Thin wrapper over the Hivvo REST API. Every call throws [ApiException] on failure.
 * [tokenProvider] is read on every call so a fresh login is picked up immediately.
 */
class HivvoApi(
    val client: HttpClient,
    val baseUrl: String,
    private val tokenProvider: () -> String?,
) {
    private suspend fun send(method: HttpMethod, path: String, body: JsonObject? = null): String {
        val response = try {
            client.request("$baseUrl$path") {
                this.method = method
                val token = tokenProvider()
                if (token != null) header(HttpHeaders.Authorization, "Bearer $token")
                if (body != null) {
                    setBody(TextContent(body.toString(), ContentType.Application.Json))
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw ApiException("network", 0)
        }

        val text = try {
            response.bodyAsText()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw ApiException("network", 0)
        }

        if (!response.status.isSuccess()) {
            val code = try {
                AppJson.decodeFromString(ErrorBody.serializer(), text).error
            } catch (e: Exception) {
                null
            }
            throw ApiException(code ?: "generic", response.status.value)
        }
        return text
    }

    private fun <T> decode(serializer: kotlinx.serialization.KSerializer<T>, text: String): T =
        try {
            AppJson.decodeFromString(serializer, text)
        } catch (e: Exception) {
            throw ApiException("generic", 0)
        }

    suspend fun register(email: String, username: String, password: String): AuthResult {
        val body = buildJsonObject {
            put("email", email)
            put("username", username)
            put("password", password)
        }
        return decode(AuthResult.serializer(), send(HttpMethod.Post, "/api/auth/register", body))
    }

    suspend fun login(email: String, password: String): AuthResult {
        val body = buildJsonObject {
            put("email", email)
            put("password", password)
        }
        return decode(AuthResult.serializer(), send(HttpMethod.Post, "/api/auth/login", body))
    }

    suspend fun logout() {
        send(HttpMethod.Post, "/api/auth/logout")
    }

    suspend fun me(): User =
        decode(MeResponse.serializer(), send(HttpMethod.Get, "/api/me")).user

    suspend fun servers(): List<ServerInfo> =
        decode(ServersResponse.serializer(), send(HttpMethod.Get, "/api/servers")).servers

    suspend fun createServer(name: String): ServerInfo {
        val body = buildJsonObject { put("name", name) }
        return decode(ServerResponse.serializer(), send(HttpMethod.Post, "/api/servers", body)).server
    }

    suspend fun joinServer(code: String): ServerInfo {
        val body = buildJsonObject { put("code", code) }
        return decode(ServerResponse.serializer(), send(HttpMethod.Post, "/api/servers/join", body)).server
    }

    suspend fun channels(serverId: String): List<ChannelInfo> =
        decode(ChannelsResponse.serializer(), send(HttpMethod.Get, "/api/servers/$serverId/channels")).channels

    suspend fun createChannel(serverId: String, name: String): ChannelInfo {
        val body = buildJsonObject { put("name", name) }
        return decode(
            ChannelResponse.serializer(),
            send(HttpMethod.Post, "/api/servers/$serverId/channels", body),
        ).channel
    }

    suspend fun members(serverId: String): List<Member> =
        decode(MembersResponse.serializer(), send(HttpMethod.Get, "/api/servers/$serverId/members")).members

    suspend fun setRole(serverId: String, userId: String, role: String) {
        val body = buildJsonObject { put("role", role) }
        send(HttpMethod.Patch, "/api/servers/$serverId/members/$userId", body)
    }

    suspend fun kickMember(serverId: String, userId: String) {
        send(HttpMethod.Delete, "/api/servers/$serverId/members/$userId")
    }

    suspend fun gifs(query: String, offset: Int): GifsResponse =
        decode(
            GifsResponse.serializer(),
            send(HttpMethod.Get, "/api/gifs?q=${query.encodeURLParameter()}&offset=$offset"),
        )

    suspend fun preview(url: String): LinkPreview? =
        decode(PreviewResponse.serializer(), send(HttpMethod.Get, "/api/preview?url=${url.encodeURLParameter()}")).preview
}
