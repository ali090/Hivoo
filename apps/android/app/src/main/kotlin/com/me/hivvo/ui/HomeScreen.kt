package com.me.hivvo.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.me.hivvo.AppController
import com.me.hivvo.data.ChannelInfo
import com.me.hivvo.data.ServerInfo
import com.me.hivvo.data.canModerate
import kotlinx.coroutines.launch

@Composable
fun HomeScreen(controller: AppController) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    val servers by controller.servers.collectAsState()
    val selectedId by controller.selectedServerId.collectAsState()
    val channels by controller.channels.collectAsState()
    val loading by controller.loading.collectAsState()
    val drawerState = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val clipboard = LocalClipboardManager.current

    var showCreateServer by remember { mutableStateOf(false) }
    var showQr by remember { mutableStateOf(false) }
    var showJoin by remember { mutableStateOf(false) }
    var showCreateChannel by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        controller.errors.collect { snackbar.showSnackbar(s.error(it)) }
    }

    val selected: ServerInfo? = servers.firstOrNull { it.id == selectedId }
    val me = controller.me

    ModalNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            ModalDrawerSheet(drawerContainerColor = if (c.dark) Color(0xFF071816) else Color(0xFFF2FFFC)) {
                Column(Modifier.systemBarsPadding().padding(16.dp)) {
                    Glass(Modifier.fillMaxWidth(), strong = true) {
                        Row(
                            Modifier.padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            HexAvatar(me?.username ?: "?", size = 52.dp)
                            Column {
                                Text(me?.username ?: "", color = c.text, fontWeight = FontWeight.Bold)
                                Text("Hivvo", color = c.muted)
                            }
                        }
                    }
                    Spacer(Modifier.height(16.dp))
                    DrawerItem(Icons.Filled.Add, s.createCommunity) {
                        scope.launch { drawerState.close() }
                        showCreateServer = true
                    }
                    DrawerItem(Icons.Filled.Person, s.joinCommunity) {
                        scope.launch { drawerState.close() }
                        showJoin = true
                    }
                    DrawerItem(Icons.Filled.Settings, s.settings) {
                        scope.launch { drawerState.close() }
                        controller.openSettings()
                    }
                    Spacer(Modifier.height(8.dp))
                    DrawerItem(Icons.AutoMirrored.Filled.ExitToApp, s.logout, tint = c.danger) {
                        scope.launch { drawerState.close() }
                        controller.logout()
                    }
                }
            }
        },
    ) {
        AppBackdrop {
            Box(Modifier.fillMaxSize().systemBarsPadding()) {
                Column(Modifier.fillMaxSize()) {
                    // Top bar
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        IconButton(onClick = { scope.launch { drawerState.open() } }) {
                            Icon(Icons.Filled.Menu, contentDescription = s.menu, tint = c.text)
                        }
                        HivvoLogo(size = 32.dp)
                        Spacer(Modifier.width(8.dp))
                        Text("Hivvo", color = c.text, style = screenTitleStyle())
                    }

                    // Community tabs
                    if (servers.isNotEmpty()) {
                        LazyRow(
                            contentPadding = PaddingValues(horizontal = 12.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            items(servers, key = { it.id }) { server ->
                                CommunityChip(
                                    name = server.name,
                                    selected = server.id == selectedId,
                                    onClick = { controller.selectServer(server.id) },
                                )
                            }
                            item {
                                CommunityChip(
                                    name = "+",
                                    selected = false,
                                    onClick = { scope.launch { drawerState.open() } },
                                )
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                    }

                    when {
                        servers.isEmpty() && loading -> CenterBox { CircularProgressIndicator(color = c.accent) }
                        servers.isEmpty() -> EmptyCommunities(
                            onCreate = { showCreateServer = true },
                            onJoin = { showJoin = true },
                        )
                        else -> {
                            if (selected != null) {
                                InviteStrip(
                                    selected.inviteCode,
                                    onCopy = { clipboard.setText(AnnotatedString(selected.inviteCode)) },
                                    onQr = { showQr = true },
                                )
                            }
                            if (loading && channels.isEmpty()) {
                                CenterBox { CircularProgressIndicator(color = c.accent) }
                            } else if (channels.isEmpty()) {
                                CenterBox { Text(s.noChannels, color = c.muted) }
                            } else {
                                LazyColumn(
                                    contentPadding = PaddingValues(start = 12.dp, end = 12.dp, top = 4.dp, bottom = 88.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    items(channels, key = { it.id }) { channel ->
                                        ChannelRow(channel) { controller.openChannel(channel) }
                                    }
                                }
                            }
                        }
                    }
                }

                if (selected != null && canModerate(selected.role)) {
                    FloatingActionButton(
                        onClick = { showCreateChannel = true },
                        containerColor = c.accent,
                        contentColor = c.onAccent,
                        modifier = Modifier.align(Alignment.BottomEnd).padding(20.dp),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = s.createChannel)
                    }
                }

                SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(16.dp))
            }
        }
    }

    val qrServer = selected
    if (showQr && qrServer != null) {
        QrDialog(
            link = controller.inviteLink(qrServer.inviteCode),
            onDismiss = { showQr = false },
        )
    }

    if (showCreateServer) {
        InputDialog(
            title = s.createCommunity,
            label = s.communityName,
            confirm = s.create,
            onDismiss = { showCreateServer = false },
            submit = { text, done -> controller.createServer(text, done) },
        )
    }
    if (showJoin) {
        InputDialog(
            title = s.joinCommunity,
            label = s.inviteCode,
            hint = s.inviteCodeHint,
            confirm = s.join,
            maxLength = 8,
            onDismiss = { showJoin = false },
            submit = { text, done -> controller.joinServer(text, done) },
        )
    }
    if (showCreateChannel) {
        InputDialog(
            title = s.createChannel,
            label = s.channelName,
            confirm = s.create,
            onDismiss = { showCreateChannel = false },
            submit = { text, done -> controller.createChannel(text, done) },
        )
    }
}

@Composable
private fun CenterBox(content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) { content() }
}

@Composable
private fun CommunityChip(name: String, selected: Boolean, onClick: () -> Unit) {
    val c = LocalHivvo.current
    val shape = RoundedCornerShape(50)
    if (selected) {
        Box(
            Modifier
                .clickable(onClick = onClick)
                .background(c.accent, shape)
                .padding(horizontal = 16.dp, vertical = 9.dp),
        ) {
            Text(name, color = c.onAccent, fontWeight = FontWeight.SemiBold, maxLines = 1)
        }
    } else {
        Glass(shape = shape, onClick = onClick) {
            Text(
                name,
                color = c.text,
                maxLines = 1,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 9.dp),
            )
        }
    }
}

@Composable
private fun ChannelRow(channel: ChannelInfo, onClick: () -> Unit) {
    val c = LocalHivvo.current
    Glass(Modifier.fillMaxWidth(), onClick = onClick) {
        Row(
            Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            HexAvatar("#", size = 40.dp)
            Text(
                channel.name,
                color = c.text,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun InviteStrip(code: String, onCopy: () -> Unit, onQr: () -> Unit) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    Glass(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp)) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text("${s.yourInviteCode}: $code", color = c.muted)
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    "QR",
                    color = c.accent,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable(onClick = onQr).padding(6.dp),
                )
                Text(
                    s.copy,
                    color = c.accent,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable(onClick = onCopy).padding(6.dp),
                )
            }
        }
    }
}

@Composable
private fun EmptyCommunities(onCreate: () -> Unit, onJoin: () -> Unit) {
    val s = LocalStrings.current
    val c = LocalHivvo.current
    CenterBox {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            HivvoLogo(size = 110.dp)
            Text(s.noCommunitiesTitle, color = c.text, style = screenTitleStyle())
            Text(s.noCommunitiesBody, color = c.muted)
            PrimaryButton(s.createCommunity, onCreate, Modifier.fillMaxWidth())
            Glass(Modifier.fillMaxWidth(), onClick = onJoin) {
                Box(Modifier.fillMaxWidth().padding(14.dp), contentAlignment = Alignment.Center) {
                    Text(s.joinCommunity, color = c.text, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
private fun DrawerItem(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    tint: Color = LocalHivvo.current.text,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = tint)
        Text(label, color = tint)
    }
}
