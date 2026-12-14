package com.me.hivvo

import com.me.hivvo.data.ApiException
import com.me.hivvo.data.ChannelInfo
import com.me.hivvo.data.ChatSession
import androidx.compose.ui.graphics.ImageBitmap
import com.me.hivvo.data.BlocklistUpdater
import com.me.hivvo.data.GifsResponse
import com.me.hivvo.data.HivvoApi
import com.me.hivvo.data.ImageLoader
import com.me.hivvo.data.LinkPreview
import com.me.hivvo.data.Member
import com.me.hivvo.data.Prefs
import com.me.hivvo.data.ServerInfo
import com.me.hivvo.data.Session
import com.me.hivvo.data.Settings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch

sealed interface AuthState {
    data object Loading : AuthState
    data object LoggedOut : AuthState
    data class LoggedIn(val session: Session) : AuthState
}

sealed interface Screen {
    data object Home : Screen
    data class Chat(val channel: ChannelInfo) : Screen
    data object Members : Screen
    data object SettingsScreen : Screen
    /** Full-screen watching: [isFile] = direct video file, otherwise a web page in a WebView. */
    data class Player(val url: String, val isFile: Boolean) : Screen
}

/**
 * App-wide state holder (a Koin singleton). It survives rotation, owns navigation and
 * the live chat connection, and talks to [HivvoApi]. No data is cached on disk.
 */
class AppController(
    private val api: HivvoApi,
    private val prefs: Prefs,
    private val sessionHolder: SessionHolder,
    private val images: ImageLoader,
    private val blocklist: BlocklistUpdater,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _auth = MutableStateFlow<AuthState>(AuthState.Loading)
    val auth: StateFlow<AuthState> = _auth

    private val _settings = MutableStateFlow(Settings())
    val settings: StateFlow<Settings> = _settings

    private val _servers = MutableStateFlow<List<ServerInfo>>(emptyList())
    val servers: StateFlow<List<ServerInfo>> = _servers

    private val _selectedServerId = MutableStateFlow<String?>(null)
    val selectedServerId: StateFlow<String?> = _selectedServerId

    private val _channels = MutableStateFlow<List<ChannelInfo>>(emptyList())
    val channels: StateFlow<List<ChannelInfo>> = _channels

    private val _members = MutableStateFlow<List<Member>>(emptyList())
    val members: StateFlow<List<Member>> = _members

    private val _pip = MutableStateFlow(false)
    /** True while the activity is shown in picture-in-picture (overlay buttons are hidden). */
    val inPip: StateFlow<Boolean> = _pip
    fun setInPip(value: Boolean) { _pip.value = value }

    private var pendingInvite: String? = null

    private val _loading = MutableStateFlow(false)
    val loading: StateFlow<Boolean> = _loading

    private val _screen = MutableStateFlow<Screen>(Screen.Home)
    val screen: StateFlow<Screen> = _screen

    private val _chat = MutableStateFlow<ChatSession?>(null)
    val chat: StateFlow<ChatSession?> = _chat

    private val _errors = MutableSharedFlow<String>(extraBufferCapacity = 8)
    /** Error codes to show as a snackbar. */
    val errors: SharedFlow<String> = _errors

    val selectedServer: ServerInfo?
        get() = _servers.value.firstOrNull { it.id == _selectedServerId.value }

    val me: Session?
        get() = (_auth.value as? AuthState.LoggedIn)?.session

    init {
        prefs.settings.onEach { _settings.value = it }.launchIn(scope)
        scope.launch(Dispatchers.IO) { blocklist.run() }
        scope.launch {
            val saved = prefs.loadSession()
            if (saved == null) {
                _auth.value = AuthState.LoggedOut
            } else {
                sessionHolder.token = saved.token
                _auth.value = AuthState.LoggedIn(saved)
                refreshServers()
                consumePendingInvite()
            }
        }
    }

    // ---- auth ----

    fun login(email: String, password: String, onError: (String) -> Unit) {
        scope.launch {
            try {
                val result = api.login(email.trim(), password)
                completeAuth(Session(result.token, result.user.id, result.user.username))
            } catch (e: ApiException) {
                onError(e.code)
            }
        }
    }

    fun register(email: String, username: String, password: String, onError: (String) -> Unit) {
        scope.launch {
            try {
                val result = api.register(email.trim(), username.trim(), password)
                completeAuth(Session(result.token, result.user.id, result.user.username))
            } catch (e: ApiException) {
                onError(e.code)
            }
        }
    }

    private suspend fun completeAuth(session: Session) {
        sessionHolder.token = session.token
        prefs.saveSession(session)
        _auth.value = AuthState.LoggedIn(session)
        _screen.value = Screen.Home
        refreshServers()
        consumePendingInvite()
    }

    fun logout() {
        scope.launch {
            try {
                api.logout()
            } catch (e: ApiException) {
                // Local sign-out still happens even if the server call fails.
            }
            localSignOut()
        }
    }

    private suspend fun localSignOut() {
        closeChat()
        sessionHolder.token = null
        prefs.clearSession()
        _servers.value = emptyList()
        _channels.value = emptyList()
        _members.value = emptyList()
        _selectedServerId.value = null
        _screen.value = Screen.Home
        _auth.value = AuthState.LoggedOut
    }

    private suspend fun handleFailure(e: ApiException) {
        if (e.status == 401) localSignOut() else _errors.tryEmit(e.code)
    }

    // ---- communities ----

    fun refreshServers() {
        scope.launch {
            _loading.value = true
            try {
                val list = api.servers()
                _servers.value = list
                val current = _selectedServerId.value
                val target = if (current != null && list.any { it.id == current }) current else list.firstOrNull()?.id
                if (target != _selectedServerId.value) _selectedServerId.value = target
                if (target != null) loadChannels(target) else _channels.value = emptyList()
            } catch (e: ApiException) {
                handleFailure(e)
            } finally {
                _loading.value = false
            }
        }
    }

    fun selectServer(id: String) {
        if (_selectedServerId.value == id) return
        _selectedServerId.value = id
        _channels.value = emptyList()
        scope.launch {
            _loading.value = true
            try {
                loadChannels(id)
            } catch (e: ApiException) {
                handleFailure(e)
            } finally {
                _loading.value = false
            }
        }
    }

    private suspend fun loadChannels(serverId: String) {
        val list = api.channels(serverId)
        if (_selectedServerId.value == serverId) _channels.value = list
    }

    fun createServer(name: String, onDone: (String?) -> Unit) {
        scope.launch {
            try {
                val server = api.createServer(name.trim())
                _servers.value = _servers.value + server
                _selectedServerId.value = server.id
                loadChannels(server.id)
                onDone(null)
            } catch (e: ApiException) {
                if (e.status == 401) localSignOut()
                onDone(e.code)
            }
        }
    }

    fun joinServer(code: String, onDone: (String?) -> Unit) {
        scope.launch {
            try {
                val server = api.joinServer(code.trim().lowercase())
                _servers.value = _servers.value.filterNot { it.id == server.id } + server
                _selectedServerId.value = server.id
                loadChannels(server.id)
                onDone(null)
            } catch (e: ApiException) {
                if (e.status == 401) localSignOut()
                onDone(e.code)
            }
        }
    }

    fun createChannel(name: String, onDone: (String?) -> Unit) {
        val serverId = _selectedServerId.value ?: return onDone("generic")
        scope.launch {
            try {
                val channel = api.createChannel(serverId, name.trim().lowercase())
                if (_selectedServerId.value == serverId) _channels.value = _channels.value + channel
                onDone(null)
            } catch (e: ApiException) {
                if (e.status == 401) localSignOut()
                onDone(e.code)
            }
        }
    }

    // ---- invite links ----

    /** Link that opens the app (or the site) and joins [code]. */
    fun inviteLink(code: String): String = "${api.baseUrl}/join/$code"

    /** Called with the code from a `/join/CODE` or `hivvo://join/CODE` link. */
    fun handleInvite(code: String) {
        val clean = code.trim().lowercase()
        if (!Regex("^[0-9a-f]{8}$").matches(clean)) return
        pendingInvite = clean
        if (_auth.value is AuthState.LoggedIn) consumePendingInvite()
    }

    private fun consumePendingInvite() {
        val code = pendingInvite ?: return
        pendingInvite = null
        closeChat()
        _screen.value = Screen.Home
        joinServer(code) { error -> if (error != null) _errors.tryEmit(error) }
    }

    // ---- members ----

    fun loadMembers() {
        val serverId = _selectedServerId.value ?: return
        scope.launch {
            try {
                val list = api.members(serverId)
                if (_selectedServerId.value == serverId) _members.value = list
            } catch (e: ApiException) {
                handleFailure(e)
            }
        }
    }

    fun kickMember(userId: String) {
        val serverId = _selectedServerId.value ?: return
        scope.launch {
            try {
                api.kickMember(serverId, userId)
                _members.value = _members.value.filterNot { it.userId == userId }
            } catch (e: ApiException) {
                handleFailure(e)
            }
        }
    }

    fun setRole(userId: String, role: String) {
        val serverId = _selectedServerId.value ?: return
        scope.launch {
            try {
                api.setRole(serverId, userId, role)
                _members.value = _members.value.map { if (it.userId == userId) it.copy(role = role) else it }
            } catch (e: ApiException) {
                handleFailure(e)
            }
        }
    }

    // ---- navigation + chat ----

    fun openChannel(channel: ChannelInfo) {
        val token = sessionHolder.token ?: return
        closeChat()
        val session = ChatSession(api.client, api.baseUrl, token, channel.id, scope) { onKicked() }
        session.start()
        _chat.value = session
        _screen.value = Screen.Chat(channel)
        loadMembers()
    }

    /** The server removed us from the community: leave the chat and refresh the list. */
    private fun onKicked() {
        closeChat()
        _screen.value = Screen.Home
        _errors.tryEmit("kicked")
        refreshServers()
    }

    private fun closeChat() {
        _chat.value?.stop()
        _chat.value = null
    }

    fun openMembers() {
        loadMembers()
        _screen.value = Screen.Members
    }

    fun openPlayer(url: String, isFile: Boolean) {
        _screen.value = Screen.Player(url, isFile)
    }

    fun openSettings() {
        _screen.value = Screen.SettingsScreen
    }

    /** Back button behaviour: Members returns to the chat if one is open, everything else to Home. */
    fun back() {
        when (_screen.value) {
            is Screen.Members, is Screen.Player -> {
                val open = _chat.value
                val channel = _channels.value.firstOrNull { it.id == open?.channelId }
                _screen.value = if (channel != null) Screen.Chat(channel) else Screen.Home
            }
            else -> {
                closeChat()
                _screen.value = Screen.Home
            }
        }
    }

    // ---- link previews (cached in memory only) ----

    private val previews = HashMap<String, LinkPreview?>()

    suspend fun loadPreview(url: String): LinkPreview? {
        if (previews.containsKey(url)) return previews[url]
        val result = try {
            api.preview(url)
        } catch (e: ApiException) {
            if (e.status == 401) localSignOut()
            return null
        }
        previews[url] = result
        return result
    }

    suspend fun loadImage(url: String): ImageBitmap? = images.load(url)

    suspend fun loadBytes(url: String): ByteArray? = images.loadBytes(url)

    // ---- GIFs ----

    suspend fun gifs(query: String, offset: Int): GifsResponse = api.gifs(query, offset)

    // ---- settings ----

    fun setTheme(value: String) { scope.launch { prefs.setTheme(value) } }
    fun setLanguage(value: String) { scope.launch { prefs.setLanguage(value) } }
    fun setAccent(value: Int) { scope.launch { prefs.setAccent(value) } }
    fun setChatBackground(value: String) { scope.launch { prefs.setChatBackground(value) } }
    fun setBlurSensitive(value: Boolean) { scope.launch { prefs.setBlurSensitive(value) } }
    fun setBlockAds(value: Boolean) { scope.launch { prefs.setBlockAds(value) } }
}

/** Holds the bearer token in memory so [HivvoApi] can read it on every request. */
class SessionHolder {
    @Volatile
    var token: String? = null
}
