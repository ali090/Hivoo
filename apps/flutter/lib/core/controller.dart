import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'config.dart';
import 'chat_session.dart';
import 'models.dart';
import 'native.dart';
import 'prefs.dart';

enum AuthState { loading, loggedOut, loggedIn }

enum AppScreen { home, chat, members, settings, player }

/// App-wide state holder: auth, communities, navigation, the live chat session.
class AppController extends ChangeNotifier {
  AppController(this._prefs) {
    settings = _prefs.loadSettings();
    _reads = _prefs.loadReads();
    _loadChannelPrefs();
    api = HivvoApi(() => session?.token);
  }

  final Prefs _prefs;
  late final HivvoApi api;
  late Settings settings;

  AuthState auth = AuthState.loading;
  Session? session;

  List<ServerInfo> servers = const [];
  String? selectedServerId;
  List<ChannelInfo> channels = const [];
  List<DmInfo> dms = const [];
  List<Member> members = const [];
  bool loading = false;

  AppScreen screen = AppScreen.home;
  ChannelInfo? openChannelInfo;
  ChatSession? chat;

  String? playerUrl;
  String? playerEmbed;
  bool playerIsFile = false;
  bool inPip = false;

  String? _pendingInvite;

  /// Text shared from another app, waiting for the user to pick a channel.
  String? sharedText;

  /// Last-read time of the channel just opened, before it was marked read (for the "new messages" line).
  int openedPrevRead = 0;

  // ---- per-device channel customisation: muted, emoji icon, order ----
  Set<String> muted = {};
  Map<String, String> channelIcons = {};
  Map<String, List<String>> channelOrder = {};

  /// channel id -> timestamp of the last message we have seen there.
  late Map<String, int> _reads;
  Timer? _poll;

  final StreamController<String> _errors = StreamController<String>.broadcast();
  /// Error codes to show as a snackbar.
  Stream<String> get errors => _errors.stream;

  /// Pseudo community id for the "direct messages" tab on the home screen.
  static const dmTab = '__dm__';
  bool get inDmTab => selectedServerId == dmTab;

  int get dmUnread => dms.fold(0, (sum, d) => sum + d.unread);

  ServerInfo? get selectedServer {
    for (final s in servers) {
      if (s.id == selectedServerId) return s;
    }
    return null;
  }

  String? get myRole => selectedServer?.role;

  void _emitError(String code) => _errors.add(code);

  // ---- startup ----

  Future<void> init({String? initialInvite}) async {
    Native.onInvite = handleInvite;
    Native.onShare = (text) {
      sharedText = text;
      notifyListeners();
    };
    Native.onPip = (value) {
      inPip = value;
      notifyListeners();
    };
    Native.init();
    if (initialInvite != null) _pendingInvite = _cleanCode(initialInvite);
    final sharedAtStart = await Native.initialShare();
    if (sharedAtStart != null) sharedText = sharedAtStart;
    final fromNative = await Native.initialInvite();
    if (fromNative != null) _pendingInvite = _cleanCode(fromNative);

    final saved = _prefs.loadSession();
    if (saved == null) {
      auth = AuthState.loggedOut;
      notifyListeners();
    } else {
      session = saved;
      auth = AuthState.loggedIn;
      notifyListeners();
      await refreshServers();
      await _consumePendingInvite();
    }
    Native.refreshBlocklist();
    // Keep "last message / unread" on the channel list fresh while it is on screen.
    _poll = Timer.periodic(const Duration(seconds: 12), (_) {
      if (auth != AuthState.loggedIn) return;
      if (screen == AppScreen.home) {
        if (selectedServerId != null && !inDmTab) refreshChannels();
        if (inDmTab || dms.isNotEmpty) refreshDms();
      } else if (screen == AppScreen.members) {
        loadMembers();
      }
    });
    _syncNotifier();
  }

  void _loadChannelPrefs() {
    final raw = _prefs.raw('chanPrefs');
    if (raw == null) return;
    try {
      final o = jsonDecode(raw) as Map<String, dynamic>;
      muted = {for (final e in (o['mute'] as List? ?? const [])) e.toString()};
      channelIcons = {
        for (final e in ((o['icon'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString(),
      };
      channelOrder = {
        for (final e in ((o['order'] as Map?) ?? const {}).entries)
          e.key.toString(): ((e.value as List?) ?? const []).map((x) => x.toString()).toList(),
      };
    } catch (_) {}
  }

  void _saveChannelPrefs() => _prefs.putRaw(
      'chanPrefs', jsonEncode({'mute': muted.toList(), 'icon': channelIcons, 'order': channelOrder}));

  /// Channels in the order the user arranged them (new ones go last).
  List<ChannelInfo> get orderedChannels {
    final id = selectedServerId;
    final saved = id == null ? null : channelOrder[id];
    if (saved == null || saved.isEmpty) return channels;
    final rank = {for (var i = 0; i < saved.length; i++) saved[i]: i};
    final index = {for (var i = 0; i < channels.length; i++) channels[i].id: i};
    final list = [...channels];
    list.sort((a, b) {
      final r = (rank[a.id] ?? 1 << 20).compareTo(rank[b.id] ?? 1 << 20);
      return r != 0 ? r : index[a.id]!.compareTo(index[b.id]!);
    });
    return list;
  }

  void reorderChannel(int oldIndex, int newIndex) {
    final id = selectedServerId;
    if (id == null) return;
    final ids = orderedChannels.map((c) => c.id).toList();
    if (newIndex > oldIndex) newIndex -= 1;
    ids.insert(newIndex, ids.removeAt(oldIndex));
    channelOrder[id] = ids;
    _saveChannelPrefs();
    notifyListeners();
  }

  void toggleMute(String channelId) {
    if (!muted.remove(channelId)) muted.add(channelId);
    _saveChannelPrefs();
    notifyListeners();
  }

  void setChannelIcon(String channelId, String? emoji) {
    if (emoji == null) {
      channelIcons.remove(channelId);
    } else {
      channelIcons[channelId] = emoji;
    }
    _saveChannelPrefs();
    notifyListeners();
  }

  /// Hands the shared text to the chat that opens next (and clears it).
  String? takeSharedText() {
    final t = sharedText;
    sharedText = null;
    return t;
  }

  void clearSharedText() {
    sharedText = null;
    notifyListeners();
  }

  /// Changes the user's name. Returns an error code, or null on success.
  Future<String?> renameMe(String name) async {
    final current = session;
    if (current == null) return 'generic';
    try {
      final updated = await api.renameMe(name.trim());
      session = Session(current.token, current.userId, updated);
      await _prefs.saveSession(session!);
      members = [
        for (final m in members)
          m.userId == current.userId ? Member(m.userId, updated, m.role, m.joinedAt, m.lastSeen) : m,
      ];
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return e.code;
    }
  }

  // ---- background notifications (Android) ----

  void _syncNotifier() {
    if (auth == AuthState.loggedIn && settings.notify) {
      Native.startNotifier();
    } else {
      Native.stopNotifier();
    }
  }

  // ---- drafts: unsent text per channel, kept on this device ----

  String draftFor(String channelId) {
    final raw = _prefs.raw('drafts');
    if (raw == null) return '';
    try {
      return ((jsonDecode(raw) as Map)[channelId] as String?) ?? '';
    } catch (_) {
      return '';
    }
  }

  void saveDraft(String channelId, String text) {
    Map<String, dynamic> map = {};
    final raw = _prefs.raw('drafts');
    if (raw != null) {
      try {
        map = (jsonDecode(raw) as Map).cast<String, dynamic>();
      } catch (_) {}
    }
    if (text.trim().isEmpty) {
      if (map.remove(channelId) == null) return;
    } else {
      map[channelId] = text;
    }
    _prefs.putRaw('drafts', jsonEncode(map));
  }

  Future<List<ChatMessage>> searchMessages(String channelId, String query) =>
      api.searchMessages(channelId, query);

  /// Reloads the channel list quietly (no spinner).
  Future<void> refreshChannels() async {
    final id = selectedServerId;
    if (id == null) return;
    try {
      await _loadChannels(id);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
    }
  }

  void _markRead(String channelId, int ts) {
    if (ts <= (_reads[channelId] ?? -1)) return;
    _reads[channelId] = ts;
    _prefs.saveReads(_reads);
  }

  // ---- auth ----

  Future<String?> login(String email, String password) async {
    try {
      await _complete(await api.login(email.trim(), password));
      return null;
    } on ApiException catch (e) {
      return e.code;
    }
  }

  Future<String?> register(String email, String username, String password) async {
    try {
      await _complete(await api.register(email.trim(), username.trim(), password));
      return null;
    } on ApiException catch (e) {
      return e.code;
    }
  }

  Future<void> _complete(Session s) async {
    session = s;
    await _prefs.saveSession(s);
    auth = AuthState.loggedIn;
    screen = AppScreen.home;
    notifyListeners();
    _syncNotifier();
    await refreshServers();
    await _consumePendingInvite();
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } on ApiException {
      // Local sign-out still happens.
    }
    await _localSignOut();
  }

  Future<void> _localSignOut() async {
    _closeChat();
    session = null;
    await _prefs.clearSession();
    servers = const [];
    channels = const [];
    members = const [];
    selectedServerId = null;
    dms = const [];
    screen = AppScreen.home;
    auth = AuthState.loggedOut;
    Native.stopNotifier();
    notifyListeners();
  }

  Future<void> _fail(ApiException e) async {
    if (e.status == 401) {
      await _localSignOut();
    } else {
      _emitError(e.code);
    }
  }

  // ---- communities ----

  Future<void> refreshServers() async {
    loading = true;
    notifyListeners();
    try {
      final list = await api.servers();
      servers = list;
      final current = selectedServerId;
      final target = (current != null && (current == dmTab || list.any((s) => s.id == current)))
          ? current
          : (list.isEmpty ? null : list.first.id);
      selectedServerId = target;
      if (target == dmTab) {
        await _loadDms();
      } else if (target != null) {
        await _loadChannels(target);
      } else {
        channels = const [];
      }
    } on ApiException catch (e) {
      await _fail(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> selectServer(String id) async {
    if (selectedServerId == id) return;
    selectedServerId = id;
    channels = const [];
    loading = true;
    notifyListeners();
    try {
      if (id == dmTab) {
        await _loadDms();
      } else {
        await _loadChannels(id);
      }
    } on ApiException catch (e) {
      await _fail(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadChannels(String serverId) async {
    final list = await api.channels(serverId, reads: _reads);
    // A channel we have never seen starts as "read" so old history does not show as unread.
    var changed = false;
    for (final ch in list) {
      if (!_reads.containsKey(ch.id)) {
        _reads[ch.id] = ch.last?.createdAt ?? 0;
        changed = true;
      }
    }
    if (changed) _prefs.saveReads(_reads);
    if (selectedServerId == serverId) channels = list;
  }

  Future<void> _loadDms() async {
    final list = await api.dms(reads: _reads);
    var changed = false;
    for (final d in list) {
      if (!_reads.containsKey(d.id)) {
        _reads[d.id] = d.last?.createdAt ?? 0;
        changed = true;
      }
    }
    if (changed) _prefs.saveReads(_reads);
    dms = list;
  }

  Future<void> refreshDms() async {
    try {
      await _loadDms();
      notifyListeners();
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
    }
  }

  /// Starts (or reopens) a private conversation with [userId]. Returns an error code or null.
  Future<String?> openDm(String userId) async {
    try {
      final dm = await api.openDm(userId);
      if (!dms.any((d) => d.id == dm.id)) dms = [...dms, dm];
      openChannel(dm.asChannel());
      return null;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return e.code;
    }
  }

  // ---- invites with limits ----

  Future<InviteInfo?> createInvite({int? hours, int? maxUses}) async {
    final id = selectedServerId;
    if (id == null || inDmTab) return null;
    try {
      return await api.createInvite(id, hours: hours, maxUses: maxUses);
    } on ApiException catch (e) {
      await _fail(e);
      return null;
    }
  }

  Future<List<InviteInfo>> listInvites() async {
    final id = selectedServerId;
    if (id == null || inDmTab) return const [];
    try {
      return await api.invites(id);
    } on ApiException catch (e) {
      await _fail(e);
      return const [];
    }
  }

  Future<void> revokeInvite(String code) async {
    final id = selectedServerId;
    if (id == null) return;
    try {
      await api.revokeInvite(id, code);
    } on ApiException catch (e) {
      await _fail(e);
    }
  }

  Future<void> resetInviteCode() async {
    final id = selectedServerId;
    if (id == null) return;
    try {
      final code = await api.resetInviteCode(id);
      servers = [
        for (final s in servers) s.id == id ? ServerInfo(s.id, s.name, s.role, code) : s,
      ];
      notifyListeners();
    } on ApiException catch (e) {
      await _fail(e);
    }
  }

  /// Returns null on success or an error code.
  Future<String?> createServer(String name) async {
    try {
      final server = await api.createServer(name.trim());
      servers = [...servers, server];
      selectedServerId = server.id;
      await _loadChannels(server.id);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return e.code;
    }
  }

  Future<String?> joinServer(String code) async {
    try {
      final server = await api.joinServer(code.trim().toLowerCase());
      servers = [...servers.where((s) => s.id != server.id), server];
      selectedServerId = server.id;
      await _loadChannels(server.id);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return e.code;
    }
  }

  Future<String?> createChannel(String name) async {
    final serverId = selectedServerId;
    if (serverId == null) return 'generic';
    try {
      final channel = await api.createChannel(serverId, name.trim().toLowerCase());
      if (selectedServerId == serverId) channels = [...channels, channel];
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return e.code;
    }
  }

  // ---- invite links ----

  String inviteLink(String code) => '$apiBaseForLinks/join/$code';
  String get apiBaseForLinks => apiBase;

  String? _cleanCode(String code) {
    final clean = code.trim().toLowerCase();
    return RegExp(r'^[0-9a-f]{8}$').hasMatch(clean) ? clean : null;
  }

  /// Called with the code from a `/join/CODE` or `hivvo://join/CODE` link.
  void handleInvite(String code) {
    final clean = _cleanCode(code);
    if (clean == null) return;
    _pendingInvite = clean;
    if (auth == AuthState.loggedIn) _consumePendingInvite();
  }

  Future<void> _consumePendingInvite() async {
    final code = _pendingInvite;
    if (code == null) return;
    _pendingInvite = null;
    _closeChat();
    screen = AppScreen.home;
    notifyListeners();
    final error = await joinServer(code);
    if (error != null) _emitError(error);
  }

  // ---- members ----

  Future<void> loadMembers() async {
    final serverId = selectedServerId;
    if (serverId == null || serverId == dmTab) return;
    try {
      final list = await api.members(serverId);
      if (selectedServerId == serverId) {
        members = list;
        notifyListeners();
      }
    } on ApiException catch (e) {
      await _fail(e);
    }
  }

  Future<void> setRole(String userId, String role) async {
    final serverId = selectedServerId;
    if (serverId == null) return;
    try {
      await api.setRole(serverId, userId, role);
      members = [for (final m in members) m.userId == userId ? m.withRole(role) : m];
      notifyListeners();
    } on ApiException catch (e) {
      await _fail(e);
    }
  }

  Future<void> kickMember(String userId) async {
    final serverId = selectedServerId;
    if (serverId == null) return;
    try {
      await api.kickMember(serverId, userId);
      members = members.where((m) => m.userId != userId).toList();
      notifyListeners();
    } on ApiException catch (e) {
      await _fail(e);
    }
  }

  // ---- navigation + chat ----

  void openChannel(ChannelInfo channel) {
    final token = session?.token;
    if (token == null) return;
    _closeChat();
    final me = session!;
    final s = ChatSession(
      channelId: channel.id,
      token: token,
      userId: me.userId,
      username: me.username,
      onKicked: _onKicked,
    );
    s.start();
    openedPrevRead = _reads[channel.id] ?? 0;
    _markRead(channel.id, channel.last?.createdAt ?? 0);
    channels = [for (final ch in channels) ch.id == channel.id ? ch.withUnread(0) : ch];
    dms = [
      for (final d in dms) d.id == channel.id ? DmInfo(d.id, d.userId, d.username, last: d.last) : d,
    ];
    chat = s;
    openChannelInfo = channel;
    screen = AppScreen.chat;
    notifyListeners();
    loadMembers();
  }

  /// The server removed us from the community: leave the chat and refresh.
  void _onKicked() {
    _closeChat();
    screen = AppScreen.home;
    _emitError('kicked');
    notifyListeners();
    refreshServers();
  }

  void _closeChat() {
    final current = chat;
    if (current != null) {
      // Everything shown while the chat was open counts as read.
      final real = current.messages.where((m) => !m.pending);
      if (real.isNotEmpty) _markRead(current.channelId, real.last.createdAt);
    }
    current?.dispose();
    chat = null;
  }

  /// Called by the chat screen as messages arrive, so leaving the chat marks them read.
  void markChannelRead(String channelId, int ts) => _markRead(channelId, ts);

  void openMembers() {
    loadMembers();
    screen = AppScreen.members;
    notifyListeners();
  }

  void openSettings() {
    screen = AppScreen.settings;
    notifyListeners();
  }

  /// [url] is the video file or the original page; [embed] the embeddable player (web only).
  void openPlayer(String url, bool isFile, {String? embed}) {
    if (Native.supported) {
      // Android plays in its own native screen.
      Native.openPlayer(url, isFile, settings.blockAds);
      return;
    }
    playerUrl = url;
    playerEmbed = embed;
    playerIsFile = isFile;
    screen = AppScreen.player;
    notifyListeners();
  }

  /// Back button: Members/Player return to the chat if one is open, everything else to Home.
  /// Returns false when already at Home (let the system handle it).
  bool back() {
    switch (screen) {
      case AppScreen.members:
      case AppScreen.player:
        screen = chat != null ? AppScreen.chat : AppScreen.home;
        break;
      case AppScreen.chat:
      case AppScreen.settings:
        _closeChat();
        screen = AppScreen.home;
        refreshChannels();
        break;
      case AppScreen.home:
        return false;
    }
    notifyListeners();
    return true;
  }

  // ---- link previews (cached in memory only) ----

  final Map<String, LinkPreview?> _previews = {};

  Future<LinkPreview?> loadPreview(String url) async {
    if (_previews.containsKey(url)) return _previews[url];
    try {
      final p = await api.preview(url);
      _previews[url] = p;
      return p;
    } on ApiException catch (e) {
      if (e.status == 401) await _localSignOut();
      return null;
    }
  }

  Future<GifPage> gifs(String query, int offset) => api.gifs(query, offset);

  // ---- settings ----

  Future<void> updateSettings(Settings s) async {
    final notifyChanged = s.notify != settings.notify;
    settings = s;
    notifyListeners();
    await _prefs.saveSettings(s);
    if (notifyChanged) _syncNotifier();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _closeChat();
    _errors.close();
    super.dispose();
  }
}
