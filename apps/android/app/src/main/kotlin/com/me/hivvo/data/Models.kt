package com.me.hivvo.data

import kotlinx.serialization.Serializable

object Role {
    const val OWNER = "owner"
    const val MODERATOR = "moderator"
    const val MEMBER = "member"
}

object Limits {
    const val MESSAGE_LENGTH = 4000
    const val PASSWORD_MIN = 8
    const val NAME_MAX = 40
}

/** Same reactions the web client offers. */
val REACTION_EMOJIS = listOf("👍", "❤️", "😂", "😮", "😢", "🔥")

@Serializable
data class User(val id: String, val username: String)

@Serializable
data class AuthResult(val token: String, val user: User)

@Serializable
data class ServerInfo(
    val id: String,
    val name: String,
    val role: String,
    val inviteCode: String,
)

@Serializable
data class ChannelInfo(val id: String, val serverId: String, val name: String)

@Serializable
data class Member(val userId: String, val username: String, val role: String)

@Serializable
data class ChatMessage(
    val id: String,
    val userId: String,
    val username: String,
    val content: String,
    val imageUrl: String? = null,
    val createdAt: Long = 0L,
    val editedAt: Long? = null,
    val mentions: List<String> = emptyList(),
    /** emoji -> ids of the users who reacted with it */
    val reactions: Map<String, List<String>> = emptyMap(),
)

@Serializable
data class MeResponse(val user: User)

@Serializable
data class ServersResponse(val servers: List<ServerInfo>)

@Serializable
data class ServerResponse(val server: ServerInfo)

@Serializable
data class ChannelsResponse(val channels: List<ChannelInfo>)

@Serializable
data class ChannelResponse(val channel: ChannelInfo)

@Serializable
data class MembersResponse(val members: List<Member>)

@Serializable
data class LinkPreview(
    val url: String,
    val title: String? = null,
    val description: String? = null,
    val image: String? = null,
    val siteName: String? = null,
    val videoUrl: String? = null,
    val embedUrl: String? = null,
    val width: Int? = null,
    val height: Int? = null,
    val sensitive: Boolean = false,
)

@Serializable
data class PreviewResponse(val preview: LinkPreview? = null)

@Serializable
data class GifResult(
    val id: String,
    val title: String = "",
    val url: String,
    val still: String,
    val width: Int = 0,
    val height: Int = 0,
)

@Serializable
data class GifsResponse(val gifs: List<GifResult> = emptyList(), val next: Int? = null)

/** Mirrors GIF_URL_PATTERN in packages/shared: a message that is only a Giphy media URL. */
val GIF_URL_REGEX = Regex("^https://media\\d*\\.giphy\\.com/\\S+\\.(gif|webp)(\\?\\S*)?$", RegexOption.IGNORE_CASE)

@Serializable
data class ErrorBody(val error: String? = null)

/** Thrown for every failed API call. [code] is the server's error code, or "network". */
class ApiException(val code: String, val status: Int) : Exception(code)

fun canModerate(role: String?): Boolean = role == Role.OWNER || role == Role.MODERATOR
