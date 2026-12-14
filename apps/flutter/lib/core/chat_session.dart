import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'config.dart';
import 'models.dart';

enum SocketStatus { connecting, open, closed }

/// Live connection to one channel's Durable Object. Keeps the message list in sync and
/// reconnects with exponential backoff. Nothing is cached on disk.
class ChatSession extends ChangeNotifier {
  ChatSession({required this.channelId, required String token, required this.onKicked})
      : _token = token;

  final String channelId;
  final String _token;
  final VoidCallback onKicked;

  List<ChatMessage> messages = const [];
  int online = 0;
  SocketStatus status = SocketStatus.connecting;
  String? error;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _retry;
  Timer? _errorTimer;
  int _attempt = 0;
  bool _disposed = false;

  void start() => _connect();

  Future<void> _connect() async {
    if (_disposed) return;
    status = SocketStatus.connecting;
    notifyListeners();
    final channel = WebSocketChannel.connect(
      Uri.parse('$wsBase/api/channels/$channelId/ws?token=${Uri.encodeQueryComponent(_token)}'),
    );
    _channel = channel;
    try {
      await channel.ready;
    } catch (_) {
      _scheduleRetry();
      return;
    }
    if (_disposed || _channel != channel) return;
    status = SocketStatus.open;
    _attempt = 0;
    notifyListeners();
    _sub = channel.stream.listen(
      _handle,
      onDone: () => _closed(channel),
      onError: (_) => _closed(channel),
      cancelOnError: true,
    );
  }

  void _closed(WebSocketChannel channel) {
    if (_disposed || _channel != channel) return;
    // 4003: the server removed us from the community. Do not reconnect.
    if (channel.closeCode == 4003) {
      status = SocketStatus.closed;
      notifyListeners();
      onKicked();
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_disposed) return;
    status = SocketStatus.closed;
    notifyListeners();
    _sub?.cancel();
    _sub = null;
    _attempt++;
    final seconds = math.min(1 << math.min(_attempt, 4), 15);
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds), _connect);
  }

  void _handle(dynamic raw) {
    Map<String, dynamic> obj;
    try {
      obj = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    try {
      switch (obj['type']) {
        case 'history':
          messages = (obj['messages'] as List)
              .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
              .toList();
          break;
        case 'message':
          final m = ChatMessage.fromJson(obj['message'] as Map<String, dynamic>);
          if (!messages.any((x) => x.id == m.id)) messages = [...messages, m];
          break;
        case 'edited':
          final m = ChatMessage.fromJson(obj['message'] as Map<String, dynamic>);
          messages = [for (final x in messages) x.id == m.id ? m : x];
          break;
        case 'deleted':
          final id = obj['id'] as String;
          messages = messages.where((x) => x.id != id).toList();
          break;
        case 'reactions':
          final id = obj['id'] as String;
          final raw = (obj['reactions'] as Map?) ?? const {};
          final reactions = {
            for (final e in raw.entries)
              e.key.toString(): ((e.value as List?) ?? const []).map((u) => u.toString()).toList(),
          };
          messages = [for (final x in messages) x.id == id ? x.withReactions(reactions) : x];
          break;
        case 'presence':
          online = (obj['online'] as num?)?.toInt() ?? 0;
          break;
        case 'error':
          error = (obj['error'] as String?) ?? 'generic';
          _errorTimer?.cancel();
          _errorTimer = Timer(const Duration(milliseconds: 3500), () {
            error = null;
            if (!_disposed) notifyListeners();
          });
          break;
      }
    } catch (_) {
      // Ignore frames we cannot understand rather than dropping the connection.
    }
    notifyListeners();
  }

  bool _send(Map<String, dynamic> event) {
    final channel = _channel;
    if (channel == null || status != SocketStatus.open) return false;
    channel.sink.add(jsonEncode(event));
    return true;
  }

  bool sendMessage(String content) => _send({'type': 'send', 'content': content});
  bool edit(String id, String content) => _send({'type': 'edit', 'id': id, 'content': content});
  bool delete(String id) => _send({'type': 'delete', 'id': id});
  bool react(String id, String emoji) => _send({'type': 'react', 'id': id, 'emoji': emoji});

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _errorTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
