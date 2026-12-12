package com.me.hivvo.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.me.hivvo.AppController
import com.me.hivvo.data.Member
import com.me.hivvo.data.Role

@Composable
fun MembersScreen(controller: AppController) {
    BackHandler { controller.back() }
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val members by controller.members.collectAsState()
    val servers by controller.servers.collectAsState()
    val selectedId by controller.selectedServerId.collectAsState()
    val myRole = servers.firstOrNull { it.id == selectedId }?.role
    val me = controller.me

    fun roleLabel(role: String) = when (role) {
        Role.OWNER -> s.roleOwner
        Role.MODERATOR -> s.roleModerator
        else -> s.roleMember
    }

    AppBackdrop {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { controller.back() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = s.back, tint = c.text)
                }
                Text("${s.members} (${members.size})", color = c.text, style = screenTitleStyle())
            }
            LazyColumn(
                contentPadding = PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(members, key = { it.userId }) { member ->
                    MemberRow(
                        member = member,
                        isMe = member.userId == me?.userId,
                        roleText = roleLabel(member.role),
                        canManage = myRole == Role.OWNER && member.role != Role.OWNER,
                        onPromote = { controller.setRole(member.userId, Role.MODERATOR) },
                        onDemote = { controller.setRole(member.userId, Role.MEMBER) },
                    )
                }
            }
        }
    }
}

@Composable
private fun MemberRow(
    member: Member,
    isMe: Boolean,
    roleText: String,
    canManage: Boolean,
    onPromote: () -> Unit,
    onDemote: () -> Unit,
) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    Glass(Modifier.fillMaxWidth()) {
        Row(
            Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            HexAvatar(member.username, size = 42.dp)
            Column(Modifier.weight(1f)) {
                Text(
                    if (isMe) "${member.username} (${s.you})" else member.username,
                    color = c.text,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                )
                Text(roleText, color = if (member.role == Role.MEMBER) c.muted else c.accent, fontSize = 12.sp)
            }
            if (canManage) {
                val promote = member.role == Role.MEMBER
                Text(
                    if (promote) s.makeModerator else s.makeMember,
                    color = c.accent,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(50))
                        .background(c.glassStrong)
                        .clickable(onClick = if (promote) onPromote else onDemote)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
        }
    }
}
