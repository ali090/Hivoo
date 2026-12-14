package com.me.hivvo.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.me.hivvo.AppController
import com.me.hivvo.data.ChannelInfo
import com.me.hivvo.data.ChatMessage
import com.me.hivvo.data.GIF_URL_REGEX
import com.me.hivvo.data.Limits
import com.me.hivvo.data.REACTION_EMOJIS
import com.me.hivvo.data.SocketStatus
import com.me.hivvo.data.canModerate
import kotlinx.coroutines.delay
import java.text.DateFormat
import java.util.Date

private val MENTION_REGEX = Regex("@([\\p{L}\\p{N}_]{3,20})")
private val MENTION_TAIL = Regex("@([\\p{L}\\p{N}_]*)$")

@Composable
fun ChatScreen(controller: AppController, channel: ChannelInfo) {
    BackHandler { controller.back() }

    val s = LocalStrings.current
    val c = LocalHivvo.current
    val session by controller.chat.collectAsState()
    val settings by controller.settings.collectAsState()
    val members by controller.members.collectAsState()
    val servers by controller.servers.collectAsState()
    val me = controller.me

    val active = session
    val messages by (active?.messages ?: kotlinx.coroutines.flow.MutableStateFlow(emptyList<ChatMessage>()))
        .collectAsState()
    val online by (active?.online ?: kotlinx.coroutines.flow.MutableStateFlow(0)).collectAsState()
    val status by (active?.status ?: kotlinx.coroutines.flow.MutableStateFlow(SocketStatus.Connecting))
        .collectAsState()
    val error by (active?.error ?: kotlinx.coroutines.flow.MutableStateFlow<String?>(null)).collectAsState()

    val myRole = servers.firstOrNull { it.id == channel.serverId }?.role
    val canModerateHere = canModerate(myRole)

    var text by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<ChatMessage?>(null) }
    var actionTarget by remember { mutableStateOf<ChatMessage?>(null) }
    var showGifs by remember { mutableStateOf(false) }
    val listState = rememberLazyListState()
    val clipboard = LocalClipboardManager.current

    LaunchedEffect(messages.size) {
        if (listState.firstVisibleItemIndex <= 2) listState.scrollToItem(0)
    }
    LaunchedEffect(error) {
        if (error != null) {
            delay(3500)
            active?.clearError()
        }
    }

    ChatBackdrop(settings.chatBackground) {
        Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
            // Top bar
            Row(
                Modifier.fillMaxWidth().background(c.glass).padding(horizontal = 4.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = { controller.back() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = s.back, tint = c.text)
                }
                Column(Modifier.weight(1f)) {
                    Text("# ${channel.name}", color = c.text, fontWeight = FontWeight.Bold, maxLines = 1)
                    Text("$online ${s.online}", color = c.muted, fontSize = 12.sp)
                }
                IconButton(onClick = { controller.openMembers() }) {
                    Icon(Icons.Filled.Person, contentDescription = s.members, tint = c.text)
                }
            }

            if (status != SocketStatus.Open) {
                Text(
                    text = if (status == SocketStatus.Connecting) s.connecting else s.disconnected,
                    color = c.muted,
                    fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth().background(c.glassStrong).padding(6.dp),
                )
            }
            val errorCode = error
            if (errorCode != null) {
                Text(
                    text = s.error(errorCode),
                    color = c.danger,
                    fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth().background(c.glassStrong).padding(6.dp),
                )
            }

            // Messages (newest at the bottom)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                if (messages.isEmpty() && status == SocketStatus.Open) {
                    Text(
                        s.noMessages,
                        color = c.muted,
                        modifier = Modifier.align(Alignment.Center).padding(24.dp),
                    )
                }
                LazyColumn(
                    state = listState,
                    reverseLayout = true,
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.fillMaxSize(),
                ) {
                    items(messages.asReversed(), key = { it.id }) { message ->
                        MessageBubble(
                            controller = controller,
                            message = message,
                            mine = message.userId == me?.userId,
                            mentionsMe = me != null && message.mentions.contains(me.username),
                            myId = me?.userId ?: "",
                            onReact = { emoji -> active?.react(message.id, emoji) },
                            onLongPress = { actionTarget = message },
                        )
                    }
                }
            }

            // Mention suggestions
            val tail = MENTION_TAIL.find(text)
            if (tail != null) {
                val query = tail.groupValues[1]
                val candidates = members
                    .filter { it.userId != me?.userId && it.username.startsWith(query, ignoreCase = true) }
                    .take(8)
                if (candidates.isNotEmpty()) {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        items(candidates, key = { it.userId }) { member ->
                            Glass(shape = RoundedCornerShape(50), onClick = {
                                text = text.substring(0, tail.range.first) + "@" + member.username + " "
                            }) {
                                Text(
                                    "@${member.username}",
                                    color = c.accent,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                                )
                            }
                        }
                    }
                }
            }

            // Editing banner
            val target = editing
            if (target != null) {
                Row(
                    Modifier.fillMaxWidth().background(c.glassStrong).padding(horizontal = 12.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(s.editing, color = c.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        Text(target.content, color = c.muted, fontSize = 12.sp, maxLines = 1)
                    }
                    IconButton(onClick = {
                        editing = null
                        text = ""
                    }) {
                        Icon(Icons.Filled.Close, contentDescription = s.cancel, tint = c.muted)
                    }
                }
            }

            if (showGifs) {
                GifPicker(controller) { url ->
                    active?.sendMessage(url)
                    showGifs = false
                }
            }

            // Composer
            Row(
                Modifier.fillMaxWidth().background(c.glass).padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.Bottom,
            ) {
                Text(
                    s.gifLabel,
                    color = if (showGifs) c.onAccent else c.accent,
                    fontWeight = FontWeight.Bold,
                    fontSize = 13.sp,
                    modifier = Modifier
                        .padding(end = 6.dp, bottom = 12.dp)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (showGifs) c.accent else c.glassStrong)
                        .clickable { showGifs = !showGifs }
                        .padding(horizontal = 8.dp, vertical = 6.dp),
                )
                OutlinedTextField(
                    value = text,
                    onValueChange = { if (it.length <= Limits.MESSAGE_LENGTH) text = it },
                    placeholder = { Text(s.typeMessage) },
                    maxLines = 5,
                    shape = RoundedCornerShape(22.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = c.text,
                        unfocusedTextColor = c.text,
                        focusedBorderColor = c.accent,
                        unfocusedBorderColor = c.border,
                        focusedPlaceholderColor = c.muted,
                        unfocusedPlaceholderColor = c.muted,
                        cursorColor = c.accent,
                        focusedContainerColor = c.inputBg,
                        unfocusedContainerColor = c.inputBg,
                    ),
                    modifier = Modifier.weight(1f),
                )
                IconButton(
                    enabled = text.isNotBlank(),
                    onClick = {
                        val body = text.trim()
                        val edit = editing
                        if (edit != null) active?.edit(edit.id, body) else active?.sendMessage(body)
                        editing = null
                        text = ""
                    },
                ) {
                    Icon(
                        Icons.AutoMirrored.Filled.Send,
                        contentDescription = s.send,
                        tint = if (text.isNotBlank()) c.accent else c.muted,
                    )
                }
            }
        }
    }

    val action = actionTarget
    if (action != null) {
        val isMine = action.userId == me?.userId
        Dialog(onDismissRequest = { actionTarget = null }) {
            Column(
                Modifier
                    .clip(RoundedCornerShape(22.dp))
                    .background(if (c.dark) Color(0xFF0A1C1A) else Color.White)
                    .border(1.dp, c.border, RoundedCornerShape(22.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    for (emoji in REACTION_EMOJIS) {
                        Text(
                            emoji,
                            fontSize = 28.sp,
                            modifier = Modifier
                                .clickable {
                                    active?.react(action.id, emoji)
                                    actionTarget = null
                                }
                                .padding(6.dp),
                        )
                    }
                }
                Spacer(Modifier.height(6.dp))
                ActionRow(s.copy, c.text) {
                    clipboard.setText(AnnotatedString(action.content))
                    actionTarget = null
                }
                if (isMine) {
                    ActionRow(s.edit, c.text) {
                        editing = action
                        text = action.content
                        actionTarget = null
                    }
                }
                if (isMine || canModerateHere) {
                    ActionRow(s.delete, c.danger) {
                        active?.delete(action.id)
                        actionTarget = null
                    }
                }
            }
        }
    }
}

@Composable
private fun ActionRow(label: String, color: Color, onClick: () -> Unit) {
    Text(
        label,
        color = color,
        fontWeight = FontWeight.Medium,
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 8.dp, vertical = 12.dp),
    )
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MessageBubble(
    controller: AppController,
    message: ChatMessage,
    mine: Boolean,
    mentionsMe: Boolean,
    myId: String,
    onReact: (String) -> Unit,
    onLongPress: () -> Unit,
) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val shape = RoundedCornerShape(
        topStart = 18.dp,
        topEnd = 18.dp,
        bottomStart = if (mine) 18.dp else 4.dp,
        bottomEnd = if (mine) 4.dp else 18.dp,
    )
    val textColor = if (mine) c.onAccent else c.text
    val background = if (mine) {
        Brush.linearGradient(listOf(c.accent, c.accent.copy(alpha = 0.78f)))
    } else {
        Brush.linearGradient(listOf(c.bubbleOther, c.bubbleOther))
    }

    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start,
    ) {
        Column(
            Modifier
                .widthIn(max = 300.dp)
                .clip(shape)
                .background(background)
                .border(if (mentionsMe && !mine) 1.5.dp else 1.dp, if (mentionsMe && !mine) c.accent else c.border, shape)
                .combinedClickable(onClick = {}, onLongClick = onLongPress)
                .padding(horizontal = 12.dp, vertical = 8.dp),
        ) {
            if (!mine) {
                Text(message.username, color = c.accent, fontWeight = FontWeight.Bold, fontSize = 13.sp)
            }
            if (GIF_URL_REGEX.matches(message.content)) {
                GifImage(controller, message.content)
            } else {
                Text(
                    text = styledContent(message.content, if (mine) c.onAccent else c.accent, mine),
                    color = textColor,
                )
                LinkPreviewCard(controller, message.content)
            }
            Row(
                Modifier.padding(top = 2.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (message.editedAt != null) {
                    Text(s.edited, color = textColor.copy(alpha = 0.6f), fontSize = 11.sp)
                }
                Text(
                    DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(message.createdAt)),
                    color = textColor.copy(alpha = 0.6f),
                    fontSize = 11.sp,
                )
            }
            val reactions = message.reactions.filter { it.value.isNotEmpty() }
            if (reactions.isNotEmpty()) {
                Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    for ((emoji, users) in reactions) {
                        val reacted = users.contains(myId)
                        val pill = RoundedCornerShape(50)
                        Text(
                            "$emoji ${users.size}",
                            fontSize = 12.sp,
                            color = if (mine) c.onAccent else c.text,
                            modifier = Modifier
                                .clip(pill)
                                .background(if (reacted) c.accent.copy(alpha = 0.35f) else Color.Black.copy(alpha = 0.12f))
                                .border(1.dp, if (reacted) c.accent else Color.Transparent, pill)
                                .clickable { onReact(emoji) }
                                .padding(horizontal = 8.dp, vertical = 3.dp),
                        )
                    }
                }
            }
        }
    }
}

private fun styledContent(text: String, mentionColor: Color, mine: Boolean): AnnotatedString =
    buildAnnotatedString {
        var last = 0
        for (match in MENTION_REGEX.findAll(text)) {
            append(text.substring(last, match.range.first))
            withStyle(
                SpanStyle(
                    color = mentionColor,
                    fontWeight = FontWeight.Bold,
                    textDecoration = if (mine) TextDecoration.Underline else TextDecoration.None,
                ),
            ) { append(match.value) }
            last = match.range.last + 1
        }
        append(text.substring(last))
    }
