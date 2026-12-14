import 'dart:async';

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

  final StreamController<String> _errors = StreamController<String>.broadcast();
  /// Error codes to show as a snackbar.
  Stream<String> get errors => _errors.stream;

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
    Native.onPip = (value) {
      inPip = value;
      notifyListeners();
    };
    Native.init();
    if (initialInvite != null) _pendingInvite = _cleanCode(initialInvite);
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
    screen = AppScreen.home;
    auth = AuthState.loggedOut;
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
      final target = (current != null && list.any((s) => s.id == current))
          ? current
          : (list.isEmpty ? null : list.first.id);
      selectedServerId = target;
      if (target != null) {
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
      await _loadChannels(id);
    } on ApiException catch (e) {
      await _fail(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadChannels(String serverId) async {
    final list = await api.channels(serverId);
    if (selectedServerId == serverId) channels = list;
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
    if (serverId == null) return;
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
    final s = ChatSession(channelId: channel.id, token: token, onKicked: _onKicked);
    s.start();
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
    chat?.dispose();
    chat = null;
  }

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
    settings = s;
    notifyListeners();
    await _prefs.saveSettings(s);
  }

  @override
  void dispose() {
    _closeChat();
    _errors.close();
    super.dispose();
  }
}
