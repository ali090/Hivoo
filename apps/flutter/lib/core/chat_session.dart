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
  ChatSession({
    required this.channelId,
    required String token,
    required this.userId,
    required this.username,
    required this.onKicked,
  }) : _token = token;

  final String channelId;
  final String userId;
  final String username;
  final String _token;
  final VoidCallback onKicked;

  List<ChatMessage> messages = const [];
  int online = 0;

  /// userId -> how far each member has read (drives the "seen by" line).
  final Map<String, ReadMark> reads = {};
  int _lastReadSent = 0;
  Timer? _readTimer;

  /// False until the first history frame arrives (used to show a skeleton instead of "no messages").
  bool loaded = false;
  SocketStatus status = SocketStatus.connecting;
  String? error;

  /// username -> timer that forgets them after a few seconds without a new typing event.
  final Map<String, Timer> _typing = {};
  List<String> get typingUsers => _typing.keys.toList();
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  int _localSeq = 0;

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
          _typing.clear();
          reads.clear();
          for (final r in (obj['reads'] as List? ?? const [])) {
            final mark = ReadMark.fromJson((r as Map).cast<String, dynamic>());
            reads[mark.userId] = mark;
          }
          loaded = true;
          _scheduleRead();
          break;
        case 'message':
          final m = ChatMessage.fromJson(obj['message'] as Map<String, dynamic>);
          if (!messages.any((x) => x.id == m.id)) {
            // Our own message coming back replaces the "sending" copy shown immediately.
            final list = [...messages];
            if (m.userId == userId) {
              final i = list.indexWhere((x) => x.pending && x.content == m.content);
              if (i >= 0) list.removeAt(i);
            }
            messages = [...list, m];
          }
          _typing.remove(m.username)?.cancel();
          if (m.userId != userId) _scheduleRead();
          break;
        case 'read':
          final rm = ReadMark.fromJson(obj);
          if (rm.userId != userId) reads[rm.userId] = rm;
          break;
        case 'typing':
          final name = (obj['username'] as String?) ?? '';
          if (name.isNotEmpty && obj['userId'] != userId) {
            _typing[name]?.cancel();
            _typing[name] = Timer(const Duration(seconds: 4), () {
              _typing.remove(name);
              if (!_disposed) notifyListeners();
            });
          }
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

  bool sendMessage(String content, {String? replyTo}) {
    final ok = _send({'type': 'send', 'content': content, if (replyTo != null) 'replyTo': replyTo});
    if (ok) {
      final ref = replyTo == null ? null : messages.where((x) => x.id == replyTo).firstOrNull;
      messages = [
        ...messages,
        ChatMessage(
          id: 'local-${_localSeq++}',
          userId: userId,
          username: username,
          content: content,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          pending: true,
          replyTo: ref == null ? null : ReplyRef(ref.id, ref.username, ref.content, false),
        ),
      ];
      notifyListeners();
    }
    return ok;
  }

  /// Tells the others we are typing (at most once every 3 seconds).
  void typing() {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inMilliseconds < 3000) return;
    _lastTypingSent = now;
    _send({'type': 'typing'});
  }

  /// Reports the newest message we have on screen as read (debounced).
  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 600), () {
      final real = messages.where((m) => !m.pending);
      if (real.isEmpty) return;
      final newest = real.last.createdAt;
      if (newest <= _lastReadSent) return;
      if (_send({'type': 'read', 'upTo': newest})) _lastReadSent = newest;
    });
  }

  bool sendPoll(String question, List<String> options, {bool multi = false}) =>
      _send({'type': 'poll', 'question': question, 'options': options, 'multi': multi});

  bool vote(String id, int option) => _send({'type': 'vote', 'id': id, 'option': option});

  bool pin(String id, bool pinned) => _send({'type': 'pin', 'id': id, 'pinned': pinned});

  bool edit(String id, String content) => _send({'type': 'edit', 'id': id, 'content': content});
  bool delete(String id) => _send({'type': 'delete', 'id': id});
  bool react(String id, String emoji) => _send({'type': 'react', 'id': id, 'emoji': emoji});

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _readTimer?.cancel();
    _errorTimer?.cancel();
    for (final t in _typing.values) {
      t.cancel();
    }
    _sub?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
