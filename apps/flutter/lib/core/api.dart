import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';

/// Thin wrapper over the Hivvo REST API. Every call throws [ApiException] on failure.
class HivvoApi {
  HivvoApi(this._tokenProvider);

  final String? Function() _tokenProvider;
  final http.Client _client = http.Client();

  Future<dynamic> _send(String method, String path, {Map<String, dynamic>? body}) async {
    final token = _tokenProvider();
    final headers = <String, String>{
      if (token != null) 'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    http.Response response;
    try {
      final request = http.Request(method, Uri.parse('$apiBase$path'));
      request.headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      response = await http.Response.fromStream(await _client.send(request).timeout(const Duration(seconds: 25)));
    } catch (_) {
      throw const ApiException('network', 0);
    }

    dynamic decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      decoded = null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final code = decoded is Map ? decoded['error'] as String? : null;
      throw ApiException(code ?? 'generic', response.statusCode);
    }
    return decoded;
  }

  Map<String, dynamic> _map(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    throw const ApiException('generic', 0);
  }

  List<dynamic> _list(dynamic v) {
    if (v is List) return v;
    throw const ApiException('generic', 0);
  }

  Session _session(dynamic json) {
    final m = _map(json);
    final user = _map(m['user']);
    return Session(m['token'] as String, user['id'] as String, user['username'] as String);
  }

  Future<Session> register(String email, String username, String password) async =>
      _session(await _send('POST', '/api/auth/register',
          body: {'email': email, 'username': username, 'password': password}));

  Future<Session> login(String email, String password) async =>
      _session(await _send('POST', '/api/auth/login', body: {'email': email, 'password': password}));

  Future<void> logout() async {
    await _send('POST', '/api/auth/logout');
  }

  Future<List<ServerInfo>> servers() async {
    final m = _map(await _send('GET', '/api/servers'));
    return _list(m['servers']).map((e) => ServerInfo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ServerInfo> createServer(String name) async {
    final m = _map(await _send('POST', '/api/servers', body: {'name': name}));
    return ServerInfo.fromJson(_map(m['server']));
  }

  Future<ServerInfo> joinServer(String code) async {
    final m = _map(await _send('POST', '/api/servers/join', body: {'code': code}));
    return ServerInfo.fromJson(_map(m['server']));
  }

  /// [reads] maps channel id -> last-read timestamp so the server can count unread messages.
  Future<List<ChannelInfo>> channels(String serverId, {Map<String, int> reads = const {}}) async {
    final q = reads.isEmpty
        ? ''
        : '?reads=${Uri.encodeQueryComponent(reads.entries.map((e) => '${e.key}:${e.value}').join(','))}';
    final m = _map(await _send('GET', '/api/servers/$serverId/channels$q'));
    return _list(m['channels']).map((e) => ChannelInfo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ChannelInfo> createChannel(String serverId, String name) async {
    final m = _map(await _send('POST', '/api/servers/$serverId/channels', body: {'name': name}));
    return ChannelInfo.fromJson(_map(m['channel']));
  }

  Future<List<Member>> members(String serverId) async {
    final m = _map(await _send('GET', '/api/servers/$serverId/members'));
    return _list(m['members']).map((e) => Member.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> setRole(String serverId, String userId, String role) async {
    await _send('PATCH', '/api/servers/$serverId/members/$userId', body: {'role': role});
  }

  Future<void> kickMember(String serverId, String userId) async {
    await _send('DELETE', '/api/servers/$serverId/members/$userId');
  }

  Future<String> renameMe(String username) async {
    final m = _map(await _send('PATCH', '/api/me', body: {'username': username}));
    return _map(m['user'])['username'] as String;
  }

  Future<List<ChatMessage>> searchMessages(String channelId, String query) async {
    final m = _map(await _send('GET', '/api/channels/$channelId/search?q=${Uri.encodeQueryComponent(query)}'));
    return _list(m['messages']).map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<DmInfo>> dms({Map<String, int> reads = const {}}) async {
    final q = reads.isEmpty
        ? ''
        : '?reads=${Uri.encodeQueryComponent(reads.entries.map((e) => '${e.key}:${e.value}').join(','))}';
    final m = _map(await _send('GET', '/api/dms$q'));
    return _list(m['dms']).map((e) => DmInfo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<DmInfo> openDm(String userId) async {
    final m = _map(await _send('POST', '/api/dms', body: {'userId': userId}));
    return DmInfo.fromJson(_map(m['dm']));
  }

  Future<InviteInfo> createInvite(String serverId, {int? hours, int? maxUses}) async {
    final m = _map(await _send('POST', '/api/servers/$serverId/invites', body: {'hours': hours, 'maxUses': maxUses}));
    return InviteInfo.fromJson(_map(m['invite']));
  }

  Future<List<InviteInfo>> invites(String serverId) async {
    final m = _map(await _send('GET', '/api/servers/$serverId/invites'));
    return _list(m['invites']).map((e) => InviteInfo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> revokeInvite(String serverId, String code) async {
    await _send('DELETE', '/api/servers/$serverId/invites/$code');
  }

  Future<String> resetInviteCode(String serverId) async {
    final m = _map(await _send('POST', '/api/servers/$serverId/invite-code/reset'));
    return m['inviteCode'] as String;
  }

  Future<GifPage> gifs(String query, int offset) async {
    final q = Uri.encodeQueryComponent(query);
    final m = _map(await _send('GET', '/api/gifs?q=$q&offset=$offset'));
    final list = _list(m['gifs']).map((e) => GifResult.fromJson(e as Map<String, dynamic>)).toList();
    return GifPage(list, (m['next'] as num?)?.toInt());
  }

  Future<LinkPreview?> preview(String url) async {
    final m = _map(await _send('GET', '/api/preview?url=${Uri.encodeQueryComponent(url)}'));
    final p = m['preview'];
    return p is Map<String, dynamic> ? LinkPreview.fromJson(p) : null;
  }
}
