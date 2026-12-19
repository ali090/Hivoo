import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/chat_session.dart';
import '../core/controller.dart';
import '../core/models.dart';
import '../core/strings.dart';
import 'format.dart';
import 'gif_picker.dart';
import 'link_preview_card.dart';
import 'theme.dart';
import 'widgets.dart';

final RegExp _mentionTail = RegExp(r'@([\p{L}\p{N}_]*)$', unicode: true);

const int _groupGapMs = 5 * 60 * 1000;
const double _avatarSlot = 34;

bool _sameDay(int a, int b) {
  final x = DateTime.fromMillisecondsSinceEpoch(a);
  final y = DateTime.fromMillisecondsSinceEpoch(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

String _dayLabel(BuildContext context, int ts) {
  final now = DateTime.now().millisecondsSinceEpoch;
  if (_sameDay(ts, now)) return context.s.t('today');
  if (_sameDay(ts, now - 86400000)) return context.s.t('yesterday');
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${d.day}/${d.month}/${d.year}';
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.controller, required this.channel});
  final AppController controller;
  final ChannelInfo channel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _searchText = TextEditingController();
  ChatMessage? _editing;
  ChatMessage? _reply;
  bool _showGifs = false;

  bool _away = false; // scrolled up away from the newest messages
  int _newCount = 0;
  int _lastLen = 0;

  // Jumping to a message (quote tap, pin, search, first unread).
  final Map<String, GlobalKey> _keys = {};
  String? _flashId;
  Timer? _flashTimer;
  List<ChatMessage> _lastVisible = const [];

  // "New messages" line.
  bool _unreadChecked = false;
  String? _firstUnreadId;

  // Delete with undo.
  final Set<String> _hidden = {};
  final Map<String, Timer> _deleteTimers = {};
  ChatSession? _session;

  // Multi-select (long press -> Select).
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

  // Pinned banner cycles through all pinned messages.
  int _pinIdx = 0;

  Timer? _draftTimer;

  // Search.
  bool _searching = false;
  bool _searchBusy = false;
  List<ChatMessage>? _results;

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _session = _c.chat;
    final shared = _c.takeSharedText();
    _text.text = shared ?? _c.draftFor(widget.channel.id);
    _text.addListener(() {
      setState(() {});
      if (_text.text.isNotEmpty && _editing == null) _c.chat?.typing();
      if (_editing == null) {
        _draftTimer?.cancel();
        _draftTimer = Timer(const Duration(milliseconds: 600), () => _c.saveDraft(widget.channel.id, _text.text));
      }
    });
    _scroll.addListener(() {
      final away = _scroll.hasClients && _scroll.offset > 160;
      if (away != _away || (!away && _newCount != 0)) {
        setState(() {
          _away = away;
          if (!away) _newCount = 0;
        });
      }
    });
  }

  @override
  void dispose() {
    // Deletions still waiting out their undo window go through now.
    final pending = _deleteTimers.entries.toList();
    for (final e in pending) {
      e.value.cancel();
      try {
        _session?.delete(e.key);
      } catch (_) {}
    }
    _flashTimer?.cancel();
    _draftTimer?.cancel();
    if (_editing == null) _c.saveDraft(widget.channel.id, _text.text);
    _text.dispose();
    _searchText.dispose();
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, () => GlobalKey());

  void _toBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  double? _offsetOf(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx == null) return null;
    final ro = ctx.findRenderObject();
    if (ro == null || !ro.attached) return null;
    return RenderAbstractViewport.of(ro).getOffsetToReveal(ro, 0.0).offset;
  }

  void _flash(String id) {
    _flashTimer?.cancel();
    setState(() => _flashId = id);
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flashId = null);
    });
  }

  /// Scrolls to a message that is already loaded, building the list towards it step by step
  /// (list items are only created when near the screen).
  Future<void> _jumpTo(String id, {bool flash = true}) async {
    final msgs = _lastVisible;
    final idx = msgs.indexWhere((m) => m.id == id);
    if (idx < 0) return;
    for (var attempt = 0; attempt < 8; attempt++) {
      if (!mounted || !_scroll.hasClients) return;
      final ctx = _keys[id]?.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: 0.35,
        );
        if (flash && mounted) _flash(id);
        return;
      }
      final target = msgs.length - 1 - idx; // distance from the newest message
      double? ref;
      var refDist = 0;
      for (var d = 1; d < msgs.length && ref == null; d++) {
        for (final j in [idx - d, idx + d]) {
          if (j < 0 || j >= msgs.length) continue;
          final off = _offsetOf(_keys[msgs[j].id]);
          if (off != null) {
            ref = off;
            refDist = msgs.length - 1 - j;
            break;
          }
        }
      }
      final est = ref != null ? ref + (target - refDist) * 72.0 : target * 72.0;
      _scroll.jumpTo(est.clamp(0.0, _scroll.position.maxScrollExtent).toDouble());
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// Counts messages from others that arrive while the list is scrolled up.
  void _trackNew(List<ChatMessage> messages, String? myId) {
    if (messages.length > _lastLen && _lastLen != 0 && _away) {
      _newCount += messages.sublist(_lastLen).where((m) => m.userId != myId).length;
    }
    _lastLen = messages.length;
  }

  void _submit(ChatSession session) {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    final edit = _editing;
    final ok = edit != null ? session.edit(edit.id, body) : session.sendMessage(body, replyTo: _reply?.id);
    if (ok) {
      setState(() {
        _editing = null;
        _reply = null;
      });
      _text.clear();
      if (edit == null) _toBottom();
    }
  }

  void _startReply(ChatMessage m) {
    setState(() {
      _reply = m;
      _editing = null;
    });
  }

  void _softDelete(ChatSession session, ChatMessage m) {
    final s = context.s;
    setState(() => _hidden.add(m.id));
    _deleteTimers[m.id]?.cancel();
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(s.t('messageDeleted')),
      action: SnackBarAction(
        label: s.t('undo'),
        onPressed: () {
          _deleteTimers.remove(m.id)?.cancel();
          if (mounted) setState(() => _hidden.remove(m.id));
        },
      ),
    ));
    _deleteTimers[m.id] = Timer(const Duration(seconds: 5), () {
      _deleteTimers.remove(m.id);
      if (!session.delete(m.id) && mounted) setState(() => _hidden.remove(m.id));
    });
  }

  void _actions(ChatSession session, ChatMessage m) {
    if (m.pending) return;
    final c = context.c;
    final s = context.s;
    final mine = m.userId == _c.session?.userId;
    final moderator = canModerate(_c.myRole) && !widget.channel.isDm;
    final canDelete = mine || moderator;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: c.dark ? c.surface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: c.border)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  for (final e in reactionEmojis)
                    InkWell(
                      onTap: () {
                        session.react(m.id, e);
                        Navigator.of(ctx).pop();
                      },
                      child: Padding(padding: const EdgeInsets.all(8), child: Text(e, style: const TextStyle(fontSize: 28))),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              _action(ctx, s.t('reply'), c.text, () => _startReply(m)),
              _action(ctx, s.t('copy'), c.text, () => Clipboard.setData(ClipboardData(text: m.content))),
              _action(ctx, s.t('select'), c.text, () => _toggleSelect(m.id)),
              if (moderator)
                _action(ctx, m.pinnedAt == null ? s.t('pin') : s.t('unpin'), c.text,
                    () => session.pin(m.id, m.pinnedAt == null)),
              if (mine)
                _action(ctx, s.t('edit'), c.text, () {
                  setState(() {
                    _editing = m;
                    _reply = null;
                    _text.text = m.content;
                  });
                }),
              if (canDelete) _action(ctx, s.t('delete'), c.danger, () => _softDelete(session, m)),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelect(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _copySelected() {
    final s = context.s;
    final text = _lastVisible.where((m) => _selected.contains(m.id)).map((m) => m.content).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    setState(_selected.clear);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('copiedDone')), duration: const Duration(seconds: 1)));
  }

  Future<void> _deleteSelected(ChatSession session) async {
    final s = context.s;
    final me = _c.session?.userId;
    final moderator = canModerate(_c.myRole) && !widget.channel.isDm;
    final deletable = _lastVisible
        .where((m) => _selected.contains(m.id) && !m.pending && (m.userId == me || moderator))
        .toList();
    if (deletable.isEmpty) {
      setState(_selected.clear);
      return;
    }
    final ok = await confirmDialog(
      context,
      title: s.t('deleteSelected'),
      body: s.t('selectedCount').replaceFirst('%s', '${deletable.length}'),
      action: s.t('delete'),
    );
    if (!ok) return;
    for (final m in deletable) {
      session.delete(m.id);
    }
    if (mounted) setState(_selected.clear);
  }

  Future<void> _createPoll(ChatSession session) async {
    final s = context.s;
    final c = context.c;
    final question = TextEditingController();
    final options = [TextEditingController(), TextEditingController()];
    var multi = false;
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: c.dark ? c.surface : Colors.white,
          title: Text(s.t('poll'), style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: question,
                    autofocus: true,
                    maxLength: 200,
                    style: TextStyle(color: c.text),
                    decoration: InputDecoration(labelText: s.t('pollQuestion'), counterText: ''),
                  ),
                  for (var i = 0; i < options.length; i++)
                    TextField(
                      controller: options[i],
                      maxLength: 80,
                      style: TextStyle(color: c.text),
                      decoration: InputDecoration(
                        labelText: s.t('pollOption').replaceFirst('%s', '${i + 1}'),
                        counterText: '',
                      ),
                    ),
                  if (options.length < 8)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => setLocal(() => options.add(TextEditingController())),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(s.t('pollAddOption')),
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: multi,
                    onChanged: (v) => setLocal(() => multi = v),
                    title: Text(s.t('pollMulti'), style: TextStyle(color: c.text, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(s.t('cancel'))),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(s.t('pollSend'))),
          ],
        ),
      ),
    );
    final q = question.text.trim();
    final opts = options.map((o) => o.text.trim()).where((o) => o.isNotEmpty).toList();
    question.dispose();
    for (final o in options) {
      o.dispose();
    }
    if (send != true) return;
    if (q.isEmpty || opts.length < 2) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.error('invalid_poll'))));
      }
      return;
    }
    session.sendPoll(q, opts, multi: multi);
    _toBottom();
  }

  Widget _action(BuildContext ctx, String label, Color color, VoidCallback onTap) => InkWell(
        onTap: () {
          Navigator.of(ctx).pop();
          onTap();
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
        ),
      );

  String _typingText(List<String> names) {
    final s = context.s;
    if (names.isEmpty) return '';
    if (names.length == 1) return s.t('typingOne').replaceFirst('%s', names[0]);
    if (names.length == 2) {
      return s.t('typingTwo').replaceFirst('%s', names[0]).replaceFirst('%s', names[1]);
    }
    return s.t('typingMany');
  }

  // ---- search ----

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      _results = null;
      _searchBusy = false;
      _searchText.clear();
    });
  }

  Future<void> _runSearch() async {
    final q = _searchText.text.trim();
    if (q.isEmpty) return;
    setState(() => _searchBusy = true);
    List<ChatMessage> found = const [];
    try {
      found = await _c.searchMessages(widget.channel.id, q);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.s.error('network'))));
      }
    }
    if (!mounted) return;
    setState(() {
      _results = found;
      _searchBusy = false;
    });
  }

  void _openResult(ChatMessage r) {
    if (_lastVisible.any((m) => m.id == r.id)) {
      setState(() {
        _searching = false;
        _results = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(r.id));
      return;
    }
    final c = context.c;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.dark ? c.surface : Colors.white,
        title: Text(r.username, style: TextStyle(color: c.accent, fontSize: 16)),
        content: SingleChildScrollView(child: Text(r.content, style: TextStyle(color: c.text))),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(context.s.t('close')))],
      ),
    );
  }

  Widget _searchResults(HivvoColors c, Strings s) {
    if (_searchBusy) return const Center(child: CircularProgressIndicator());
    final results = _results;
    if (results == null) return const SizedBox.shrink();
    return Container(
      color: c.dark ? const Color(0xF2040F0E) : const Color(0xF2F4F8F8),
      child: results.isEmpty
          ? Center(child: Text(s.t('noResults'), style: TextStyle(color: c.muted)))
          : ListView.separated(
              padding: const EdgeInsets.all(10),
              itemCount: results.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final r = results[i];
                final time = TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(r.createdAt)).format(context);
                return Glass(
                  onTap: () => _openResult(r),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(r.username, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700, fontSize: 13)),
                          const Spacer(),
                          Text('${_dayLabel(context, r.createdAt)} $time',
                              style: TextStyle(color: c.muted, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(r.content,
                          maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text, fontSize: 14)),
                    ],
                  ),
                );
              },
            ),
    );
  }

  // ---- list ----

  Widget _newDivider(HivvoColors c, Strings s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(child: Divider(color: c.accent.withOpacity(0.5), height: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(s.t('newMessagesLine'),
                  style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            Expanded(child: Divider(color: c.accent.withOpacity(0.5), height: 1)),
          ],
        ),
      );

  Widget _list(ChatSession session, List<ChatMessage> messages, String? myId, HivvoColors c, Strings s) {
    if (!session.loaded) return const ChatSkeleton();
    if (messages.isEmpty) {
      return Center(child: Text(s.t('noMessages'), style: TextStyle(color: c.muted)));
    }
    final me = _c.session;
    final lastMine = messages.lastIndexWhere((m) => m.userId == myId && !m.pending);
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final index = messages.length - 1 - i;
        final m = messages[index];
        final older = index > 0 ? messages[index - 1] : null;
        final newer = index < messages.length - 1 ? messages[index + 1] : null;
        final mine = m.userId == myId;

        final firstInGroup = older == null ||
            older.userId != m.userId ||
            m.createdAt - older.createdAt > _groupGapMs ||
            !_sameDay(older.createdAt, m.createdAt);
        final lastInGroup = newer == null ||
            newer.userId != m.userId ||
            newer.createdAt - m.createdAt > _groupGapMs ||
            !_sameDay(newer.createdAt, m.createdAt);
        final showDate = older == null || !_sameDay(older.createdAt, m.createdAt);

        Widget bubble = _Bubble(
          key: ValueKey(m.id),
          controller: _c,
          message: m,
          mine: mine,
          mentionsMe: me != null && m.mentions.contains(me.username),
          myId: myId ?? '',
          showName: firstInGroup && !mine,
          tail: lastInGroup,
          highlight: _flashId == m.id,
          onReact: (e) => session.react(m.id, e),
          onVote: (option) => session.vote(m.id, option),
          onTap: _selecting && !m.pending ? () => _toggleSelect(m.id) : null,
          onLongPress: () {
            if (_selecting) {
              if (!m.pending) _toggleSelect(m.id);
            } else {
              _actions(session, m);
            }
          },
          onReplyTap: (id) => _jumpTo(id),
        );

        if (!mine) {
          bubble = Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: _avatarSlot,
                child: lastInGroup ? RoundAvatar(m.username, size: 28) : null,
              ),
              const SizedBox(width: 4),
              Flexible(child: bubble),
            ],
          );
        }

        if (!m.pending) {
          bubble = Dismissible(
            key: ValueKey('swipe-${m.id}'),
            direction: _selecting ? DismissDirection.none : DismissDirection.horizontal,
            dismissThresholds: const {DismissDirection.startToEnd: 0.18, DismissDirection.endToStart: 0.18},
            confirmDismiss: (_) async {
              HapticFeedback.selectionClick();
              _startReply(m);
              return false;
            },
            background: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Icon(Icons.reply, color: c.accent),
              ),
            ),
            secondaryBackground: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Icon(Icons.reply, color: c.accent),
              ),
            ),
            child: bubble,
          );
        }

        final recent = DateTime.now().millisecondsSinceEpoch - m.createdAt < 2500;
        if (!mine && recent) bubble = _Appear(key: ValueKey('appear-${m.id}'), child: bubble);

        String seen = '';
        if (index == lastMine) {
          final names = session.reads.values
              .where((r) => r.userId != myId && r.upTo >= m.createdAt)
              .map((r) => r.username)
              .toList();
          if (names.isNotEmpty) {
            seen = '${s.t('seenBy')} ${names.take(3).join('، ')}${names.length > 3 ? ' +${names.length - 3}' : ''}';
          }
        }

        return KeyedSubtree(
          key: _keyFor(m.id),
          child: Column(
            children: [
              if (showDate)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: c.glassStrong, borderRadius: BorderRadius.circular(50)),
                    child: Text(_dayLabel(context, m.createdAt), style: TextStyle(color: c.muted, fontSize: 12)),
                  ),
                ),
              if (m.id == _firstUnreadId) _newDivider(c, s),
              Container(
                color: _selected.contains(m.id) ? c.accent.withOpacity(0.18) : Colors.transparent,
                padding: EdgeInsets.only(top: firstInGroup && !showDate ? 6 : 1.5, bottom: 1.5),
                child: bubble,
              ),
              if (seen.isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6, bottom: 2),
                    child: Text(seen, style: TextStyle(color: c.muted, fontSize: 11)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(ChatSession session, HivvoColors c, Strings s) {
    if (_searching) {
      return Container(
        color: c.glass,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            IconButton(onPressed: _toggleSearch, icon: Icon(Icons.close, color: c.text)),
            Expanded(
              child: TextField(
                controller: _searchText,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _runSearch(),
                style: TextStyle(color: c.text),
                cursorColor: c.accent,
                decoration: InputDecoration(
                  hintText: s.t('searchHint'),
                  hintStyle: TextStyle(color: c.muted),
                  border: InputBorder.none,
                ),
              ),
            ),
            IconButton(onPressed: _runSearch, icon: Icon(Icons.search, color: c.accent)),
          ],
        ),
      );
    }
    if (_selecting) {
      return Container(
        color: c.dark ? c.surface : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            IconButton(onPressed: () => setState(_selected.clear), icon: Icon(Icons.close, color: c.text)),
            Expanded(
              child: Text(s.t('selectedCount').replaceFirst('%s', '${_selected.length}'),
                  style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            IconButton(
                onPressed: _copySelected, icon: Icon(Icons.copy, color: c.text), tooltip: s.t('copySelected')),
            IconButton(
                onPressed: () => _deleteSelected(session),
                icon: Icon(Icons.delete_outline, color: c.danger),
                tooltip: s.t('deleteSelected')),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: c.dark ? c.surface.withOpacity(0.9) : Colors.white.withOpacity(0.92),
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: _c.back,
            icon: Icon(Icons.arrow_back, color: c.text),
            tooltip: s.t('back'),
          ),
          widget.channel.isDm
              ? RoundAvatar(widget.channel.name, size: 40)
              : RoundAvatar('#', size: 40, brand: true, emoji: _c.channelIcons[widget.channel.id]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.channel.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w800)),
                if (widget.channel.isDm)
                  Text(session.online > 1 ? s.t('onlineNow') : '',
                      style: TextStyle(color: c.accent, fontSize: 12))
                else
                  Text('${session.online} ${s.t('online')}', style: TextStyle(color: c.accent, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            onPressed: _toggleSearch,
            icon: Icon(Icons.search, color: c.text),
            tooltip: s.t('search'),
          ),
          if (!widget.channel.isDm)
            IconButton(
              onPressed: _c.openMembers,
              icon: Icon(Icons.group_outlined, color: c.text),
              tooltip: s.t('members'),
            ),
        ],
      ),
    );
  }

  Widget _pinBanner(ChatSession session, List<ChatMessage> messages, HivvoColors c, Strings s) {
    final pinned = messages.where((m) => m.pinnedAt != null).toList()
      ..sort((a, b) => b.pinnedAt!.compareTo(a.pinnedAt!)); // newest first
    if (pinned.isEmpty) return const SizedBox.shrink();
    final idx = _pinIdx % pinned.length;
    final m = pinned[idx];
    return InkWell(
      onTap: () {
        _jumpTo(m.id);
        setState(() => _pinIdx = idx + 1);
      },
      child: Container(
        width: double.infinity,
        color: c.glassStrong,
        padding: const EdgeInsetsDirectional.only(start: 12, end: 4, top: 4, bottom: 4),
        child: Row(
          children: [
            Icon(Icons.push_pin, size: 16, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${s.t('pinned')}${pinned.length > 1 ? ' ${idx + 1}/${pinned.length}' : ''} · ${m.username}',
                      style: TextStyle(color: c.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                  Text(
                    m.poll != null
                        ? '📊 ${m.content}'
                        : (gifUrlRegex.hasMatch(m.content.trim()) ? s.t('gifWord') : m.content.replaceAll('\n', ' ')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (pinned.length > 1)
              IconButton(
                onPressed: () => _showPinnedList(pinned),
                icon: Icon(Icons.list, size: 20, color: c.muted),
                tooltip: s.t('pinnedList'),
              ),
            if (canModerate(_c.myRole) && !widget.channel.isDm)
              IconButton(
                onPressed: () => session.pin(m.id, false),
                icon: Icon(Icons.close, size: 18, color: c.muted),
                tooltip: s.t('unpin'),
              ),
          ],
        ),
      ),
    );
  }

  void _showPinnedList(List<ChatMessage> pinned) {
    final c = context.c;
    final s = context.s;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.dark ? c.surface : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.t('pinnedList'), style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final m in pinned)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: RoundAvatar(m.username, size: 36),
                title: Text(m.username, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700, fontSize: 13)),
                subtitle: Text(m.poll != null ? '📊 ${m.content}' : m.content,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _jumpTo(m.id);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = _c.chat;
    final c = context.c;
    final s = context.s;
    if (session == null) return const SizedBox.shrink();

    return ChatBackdrop(
      kind: context.settings.chatBackground,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final messages = session.messages.where((m) => !_hidden.contains(m.id)).toList();
            _lastVisible = messages;
            final me = _c.session;
            _trackNew(messages, me?.userId);

            if (!_unreadChecked && session.loaded) {
              _unreadChecked = true;
              final prev = _c.openedPrevRead;
              if (prev > 0 && widget.channel.unread > 0) {
                final first = messages.where((m) => m.userId != me?.userId && m.createdAt > prev).firstOrNull;
                if (first != null) {
                  _firstUnreadId = first.id;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _jumpTo(first.id, flash: false);
                  });
                }
              }
            }

            final tail = _mentionTail.firstMatch(_text.text);
            final candidates = tail == null
                ? const <Member>[]
                : _c.members
                    .where((m) =>
                        m.userId != me?.userId &&
                        m.username.toLowerCase().startsWith(tail.group(1)!.toLowerCase()))
                    .take(8)
                    .toList();
            final typing = _typingText(session.typingUsers);

            return Column(
              children: [
                _header(session, c, s),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  child: session.status != SocketStatus.open
                      ? Container(
                          width: double.infinity,
                          color: c.glassStrong,
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            session.status == SocketStatus.connecting ? s.t('connecting') : s.t('disconnected'),
                            style: TextStyle(color: c.muted, fontSize: 12),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                if (session.error != null)
                  Container(
                    width: double.infinity,
                    color: c.glassStrong,
                    padding: const EdgeInsets.all(6),
                    child: Text(s.error(session.error!), style: TextStyle(color: c.danger, fontSize: 12)),
                  ),
                _pinBanner(session, messages, c, s),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: _list(session, messages, me?.userId, c, s)),
                      PositionedDirectional(
                        end: 14,
                        bottom: 10,
                        child: AnimatedScale(
                          scale: _away ? 1 : 0,
                          duration: const Duration(milliseconds: 160),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Material(
                                color: c.dark ? c.surface : Colors.white,
                                shape: CircleBorder(side: BorderSide(color: c.border)),
                                elevation: 3,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _toBottom,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Icon(Icons.keyboard_arrow_down, color: c.accent),
                                  ),
                                ),
                              ),
                              if (_newCount > 0)
                                PositionedDirectional(
                                  top: -6,
                                  end: -4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(50)),
                                    child: Text('$_newCount',
                                        style: TextStyle(
                                            color: c.onAccent, fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (_searching && (_searchBusy || _results != null))
                        Positioned.fill(child: _searchResults(c, s)),
                    ],
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 150),
                  child: typing.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                          child: Text(typing, style: TextStyle(color: c.accent, fontSize: 12)),
                        ),
                ),
                if (candidates.isNotEmpty)
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      children: [
                        for (final m in candidates)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text('@${m.username}', style: TextStyle(color: c.accent)),
                              backgroundColor: c.glass,
                              side: BorderSide(color: c.border),
                              onPressed: () {
                                final text = _text.text;
                                final next = '${text.substring(0, tail!.start)}@${m.username} ';
                                _text.value = TextEditingValue(
                                  text: next,
                                  selection: TextSelection.collapsed(offset: next.length),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_editing != null)
                  _barAbove(
                    c,
                    s.t('editing'),
                    _editing!.content,
                    () => setState(() {
                      _editing = null;
                      _text.clear();
                    }),
                  ),
                if (_reply != null)
                  _barAbove(
                    c,
                    '${s.t('replyingTo')} ${_reply!.username}',
                    _reply!.content,
                    () => setState(() => _reply = null),
                  ),
                if (_showGifs)
                  GifPicker(
                    controller: _c,
                    onPick: (url) {
                      session.sendMessage(url, replyTo: _reply?.id);
                      setState(() {
                        _showGifs = false;
                        _reply = null;
                      });
                      _toBottom();
                    },
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        onPressed: () => _createPoll(session),
                        icon: Icon(Icons.poll_outlined, color: c.muted),
                        tooltip: s.t('poll'),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _text,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: messageLimit,
                          style: TextStyle(color: c.text),
                          cursorColor: c.accent,
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: s.t('typeMessage'),
                            hintStyle: TextStyle(color: c.muted),
                            filled: true,
                            fillColor: c.dark ? c.surface.withOpacity(0.92) : Colors.white,
                            contentPadding: const EdgeInsetsDirectional.fromSTEB(18, 12, 6, 12),
                            suffixIcon: Padding(
                              padding: const EdgeInsets.all(8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => setState(() => _showGifs = !_showGifs),
                                child: Container(
                                  alignment: Alignment.center,
                                  width: 42,
                                  decoration: BoxDecoration(
                                    gradient: _showGifs ? c.brand : null,
                                    color: _showGifs ? null : c.glassStrong,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(s.t('gifLabel'),
                                      style: TextStyle(
                                          color: _showGifs ? c.onAccent : c.accent,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12)),
                                ),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide(color: c.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide(color: c.accent),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: _text.text.trim().isEmpty ? null : c.brand,
                          color: _text.text.trim().isEmpty ? c.glassStrong : null,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          onPressed: _text.text.trim().isEmpty ? null : () => _submit(session),
                          icon: Icon(Icons.send_rounded,
                              size: 22, color: _text.text.trim().isEmpty ? c.muted : c.onAccent),
                          tooltip: s.t('send'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _barAbove(HivvoColors c, String title, String body, VoidCallback onClose) => Container(
        color: c.glassStrong,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Container(width: 3, height: 34, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(body,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
                ],
              ),
            ),
            IconButton(onPressed: onClose, icon: Icon(Icons.close, color: c.muted)),
          ],
        ),
      );
}

/// Fades and slides a new message in.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: child),
        ),
        child: child,
      );
}

/// Small "pop" when a reaction chip first appears.
class _Pop extends StatelessWidget {
  const _Pop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.5, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutBack,
        builder: (context, v, child) => Transform.scale(scale: v, child: child),
        child: child,
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.controller,
    required this.message,
    required this.mine,
    required this.mentionsMe,
    required this.myId,
    required this.showName,
    required this.tail,
    required this.highlight,
    required this.onReact,
    required this.onVote,
    required this.onTap,
    required this.onLongPress,
    required this.onReplyTap,
  });

  final AppController controller;
  final ChatMessage message;
  final bool mine;
  final bool mentionsMe;
  final String myId;
  final bool showName;
  final bool tail;
  final bool highlight;
  final ValueChanged<String> onReact;
  final ValueChanged<int> onVote;
  final VoidCallback? onTap;
  final VoidCallback onLongPress;
  final ValueChanged<String> onReplyTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final st = context.settings;
    final base = st.bubbleColor == 0 ? c.accent : Color(st.bubbleColor);
    final end = st.bubbleColor == 0 ? c.accent2 : base.withOpacity(0.78);
    final onBase = Color.lerp(base, end, 0.5)!.computeLuminance() > 0.34 ? const Color(0xFF06182A) : Colors.white;
    final trimmed = message.content.trim();
    final isGif = gifUrlRegex.hasMatch(trimmed);
    final reply = message.replyTo;
    final bigEmoji = !isGif && reply == null && isEmojiOnly(trimmed);
    final textColor = bigEmoji ? c.text : (mine ? onBase : c.text);
    final r = Radius.circular(st.bubbleRadius);
    final small = Radius.circular(st.bubbleRadius > 8 ? 4 : 2);
    final radius = BorderRadiusDirectional.only(
      topStart: r,
      topEnd: r,
      bottomStart: mine || !tail ? r : small,
      bottomEnd: mine && tail ? small : r,
    );
    final time = TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(message.createdAt)).format(context);
    final reactions = message.reactions.entries.where((e) => e.value.isNotEmpty).toList();

    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onLongPress,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          constraints: const BoxConstraints(maxWidth: 290),
          padding: EdgeInsets.symmetric(horizontal: bigEmoji ? 6 : 12, vertical: bigEmoji ? 2 : 8),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: bigEmoji
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: mine ? [base, end] : [c.bubbleOther, c.bubbleOther],
                  ),
            border: bigEmoji
                ? null
                : Border.all(
                    color: (mentionsMe && !mine) ? c.accent : (mine ? Colors.transparent : c.border),
                    width: (mentionsMe && !mine) ? 1.5 : 1,
                  ),
            boxShadow: highlight
                ? [BoxShadow(color: c.accent.withOpacity(0.65), blurRadius: 18, spreadRadius: 2)]
                : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showName)
                Text(message.username,
                    style: TextStyle(color: c.accent, fontWeight: FontWeight.w800, fontSize: 13)),
              if (reply != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, top: 2),
                  child: GestureDetector(
                    onTap: reply.deleted ? null : () => onReplyTap(reply.id),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        color: Colors.black.withOpacity(mine ? 0.14 : 0.10),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(width: 3, color: mine ? onBase : c.accent),
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!reply.deleted)
                                        Text(reply.username,
                                            style: TextStyle(
                                                color: mine ? onBase : c.accent,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12)),
                                      Text(
                                        reply.deleted
                                            ? s.t('originalDeleted')
                                            : (gifUrlRegex.hasMatch(reply.content.trim())
                                                ? s.t('gifWord')
                                                : reply.content),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: textColor.withOpacity(0.8), fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (message.poll != null)
                _PollView(
                  question: message.content,
                  poll: message.poll!,
                  myId: myId,
                  mine: mine,
                  textColor: textColor,
                  accent: mine ? onBase : c.accent,
                  onVote: onVote,
                )
              else if (isGif)
                GestureDetector(
                  onTap: () => showImageViewer(context, trimmed),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220, minHeight: 80),
                      child: netImage(trimmed, fit: BoxFit.contain),
                    ),
                  ),
                )
              else if (bigEmoji)
                Text(trimmed, style: const TextStyle(fontSize: 46, height: 1.15))
              else ...[
                Text.rich(
                  TextSpan(
                    style: TextStyle(color: textColor),
                    children: formatSpans(
                      message.content,
                      mentionColor: mine ? onBase : c.accent,
                      underlineMention: mine,
                      codeBackground: Colors.black.withOpacity(mine ? 0.22 : 0.14),
                    ),
                  ),
                ),
                LinkPreviewCard(
                  key: ValueKey('preview-${message.id}-${message.content.hashCode}'),
                  controller: controller,
                  content: message.content,
                ),
              ],
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.pinnedAt != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 4),
                      child: Icon(Icons.push_pin, size: 11, color: c.accent),
                    ),
                  if (message.editedAt != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Text(s.t('edited'), style: TextStyle(color: c.muted, fontSize: 11)),
                    ),
                  Text(time, style: TextStyle(color: bigEmoji ? c.muted : textColor.withOpacity(0.6), fontSize: 11)),
                  if (mine)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 4),
                      child: Icon(message.pending ? Icons.access_time : Icons.done,
                          size: 13, color: bigEmoji ? c.muted : textColor.withOpacity(0.7)),
                    ),
                ],
              ),
              if (reactions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final e in reactions)
                        _Pop(
                          key: ValueKey('react-${message.id}-${e.key}'),
                          child: InkWell(
                            onTap: () => onReact(e.key),
                            borderRadius: BorderRadius.circular(50),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: e.value.contains(myId)
                                    ? c.accent.withOpacity(0.35)
                                    : Colors.black.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(50),
                                border: Border.all(color: e.value.contains(myId) ? c.accent : Colors.transparent),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(e.key, style: const TextStyle(fontSize: 13)),
                                  const SizedBox(width: 4),
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                                    child: Text('${e.value.length}',
                                        key: ValueKey(e.value.length),
                                        style: TextStyle(fontSize: 12, color: bigEmoji ? c.text : textColor)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A poll inside a message bubble: tap an option to vote (tap again to take the vote back).
class _PollView extends StatelessWidget {
  const _PollView({
    required this.question,
    required this.poll,
    required this.myId,
    required this.mine,
    required this.textColor,
    required this.accent,
    required this.onVote,
  });

  final String question;
  final Poll poll;
  final String myId;
  final bool mine;
  final Color textColor;
  final Color accent;
  final ValueChanged<int> onVote;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final total = poll.options.fold<int>(0, (sum, o) => sum + o.votes.length);
    final voters = poll.totalVoters;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 230),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.poll_outlined, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(s.t('poll'), style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          Text(question, style: TextStyle(color: textColor, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          for (var i = 0; i < poll.options.length; i++) ...[
            Builder(builder: (context) {
              final o = poll.options[i];
              final voted = o.votes.contains(myId);
              final fraction = total == 0 ? 0.0 : o.votes.length / total;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onVote(i),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: voted ? accent : textColor.withOpacity(0.25)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(
                              widthFactor: fraction,
                              child: Container(color: accent.withOpacity(0.28)),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          child: Row(
                            children: [
                              Icon(voted ? Icons.check_circle : Icons.radio_button_unchecked,
                                  size: 18, color: voted ? accent : textColor.withOpacity(0.6)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(o.text, style: TextStyle(color: textColor, fontSize: 14))),
                              const SizedBox(width: 8),
                              Text('${o.votes.length}',
                                  style: TextStyle(color: textColor, fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
          Text(s.t('pollVoters').replaceFirst('%s', '$voters') + (poll.multi ? ' · ${s.t('pollMulti')}' : ''),
              style: TextStyle(color: textColor.withOpacity(0.7), fontSize: 11)),
        ],
      ),
    );
  }
}
