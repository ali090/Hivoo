import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chat_session.dart';
import '../core/controller.dart';
import '../core/models.dart';
import '../core/strings.dart';
import 'gif_picker.dart';
import 'link_preview_card.dart';
import 'theme.dart';
import 'widgets.dart';

final RegExp _mention = RegExp(r'@([\p{L}\p{N}_]{3,20})', unicode: true);
final RegExp _mentionTail = RegExp(r'@([\p{L}\p{N}_]*)$', unicode: true);

const int _groupGapMs = 5 * 60 * 1000;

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
  ChatMessage? _editing;
  ChatMessage? _reply;
  bool _showGifs = false;

  bool _away = false; // scrolled up away from the newest messages
  int _newCount = 0;
  int _lastLen = 0;

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      setState(() {});
      if (_text.text.isNotEmpty && _editing == null) _c.chat?.typing();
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
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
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

  void _actions(ChatSession session, ChatMessage m) {
    if (m.pending) return;
    final c = context.c;
    final s = context.s;
    final mine = m.userId == _c.session?.userId;
    final canDelete = mine || canModerate(_c.myRole);
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: c.dark ? const Color(0xFF0A1C1A) : Colors.white,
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
              if (mine)
                _action(ctx, s.t('edit'), c.text, () {
                  setState(() {
                    _editing = m;
                    _reply = null;
                    _text.text = m.content;
                  });
                }),
              if (canDelete) _action(ctx, s.t('delete'), c.danger, () => session.delete(m.id)),
            ],
          ),
        ),
      ),
    );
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

  Widget _list(ChatSession session, List<ChatMessage> messages, String? myId, HivvoColors c, Strings s) {
    if (!session.loaded) return const ChatSkeleton();
    if (messages.isEmpty) {
      return Center(child: Text(s.t('noMessages'), style: TextStyle(color: c.muted)));
    }
    final me = _c.session;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final m = messages[messages.length - 1 - i];
        final older = i + 1 < messages.length ? messages[messages.length - 2 - i] : null;
        final newer = i > 0 ? messages[messages.length - i] : null;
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
          onReact: (e) => session.react(m.id, e),
          onLongPress: () => _actions(session, m),
        );

        if (!m.pending) {
          bubble = Dismissible(
            key: ValueKey('swipe-${m.id}'),
            direction: DismissDirection.horizontal,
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

        return Column(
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
            Padding(
              padding: EdgeInsets.only(top: firstInGroup && !showDate ? 6 : 1.5, bottom: 1.5),
              child: bubble,
            ),
          ],
        );
      },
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
            final messages = session.messages;
            final me = _c.session;
            _trackNew(messages, me?.userId);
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
                Container(
                  color: c.glass,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _c.back,
                        icon: Icon(Icons.arrow_back, color: c.text),
                        tooltip: s.t('back'),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('# ${widget.channel.name}',
                                maxLines: 1,
                                style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
                            Text('${session.online} ${s.t('online')}',
                                style: TextStyle(color: c.muted, fontSize: 12)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _c.openMembers,
                        icon: Icon(Icons.person, color: c.text),
                        tooltip: s.t('members'),
                      ),
                    ],
                  ),
                ),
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
                                color: c.dark ? const Color(0xFF12302D) : Colors.white,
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
                Container(
                  color: c.glass,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6, bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _showGifs = !_showGifs),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: _showGifs ? c.accent : c.glassStrong,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(s.t('gifLabel'),
                                style: TextStyle(
                                    color: _showGifs ? c.onAccent : c.accent,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13)),
                          ),
                        ),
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
                            fillColor: c.inputBg,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide(color: c.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide(color: c.accent),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _text.text.trim().isEmpty ? null : () => _submit(session),
                        icon: Icon(Icons.send, color: _text.text.trim().isEmpty ? c.muted : c.accent),
                        tooltip: s.t('send'),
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
    required this.onReact,
    required this.onLongPress,
  });

  final AppController controller;
  final ChatMessage message;
  final bool mine;
  final bool mentionsMe;
  final String myId;
  final bool showName;
  final bool tail;
  final ValueChanged<String> onReact;
  final VoidCallback onLongPress;

  List<InlineSpan> _spans(String text, Color mentionColor) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _mention.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      spans.add(TextSpan(
        text: m.group(0),
        style: TextStyle(
          color: mentionColor,
          fontWeight: FontWeight.w700,
          decoration: mine ? TextDecoration.underline : TextDecoration.none,
        ),
      ));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final st = context.settings;
    final base = st.bubbleColor == 0 ? c.accent : Color(st.bubbleColor);
    final onBase = base.computeLuminance() > 0.38 ? const Color(0xFF05201E) : Colors.white;
    final textColor = mine ? onBase : c.text;
    final r = Radius.circular(st.bubbleRadius);
    final small = Radius.circular(st.bubbleRadius > 8 ? 4 : 2);
    final radius = BorderRadiusDirectional.only(
      topStart: r,
      topEnd: r,
      bottomStart: mine || !tail ? r : small,
      bottomEnd: mine && tail ? small : r,
    );
    final trimmed = message.content.trim();
    final isGif = gifUrlRegex.hasMatch(trimmed);
    final time = TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(message.createdAt)).format(context);
    final reactions = message.reactions.entries.where((e) => e.value.isNotEmpty).toList();
    final reply = message.replyTo;

    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              colors: mine ? [base, base.withOpacity(0.78)] : [c.bubbleOther, c.bubbleOther],
            ),
            border: Border.all(
              color: (mentionsMe && !mine) ? c.accent : c.border,
              width: (mentionsMe && !mine) ? 1.5 : 1,
            ),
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
              if (isGif)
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
              else ...[
                Text.rich(
                  TextSpan(style: TextStyle(color: textColor), children: _spans(message.content, mine ? onBase : c.accent)),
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
                  if (message.editedAt != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Text(s.t('edited'), style: TextStyle(color: textColor.withOpacity(0.6), fontSize: 11)),
                    ),
                  Text(time, style: TextStyle(color: textColor.withOpacity(0.6), fontSize: 11)),
                  if (mine)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 4),
                      child: Icon(message.pending ? Icons.access_time : Icons.done,
                          size: 13, color: textColor.withOpacity(0.7)),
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
                        InkWell(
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
                            child: Text('${e.key} ${e.value.length}',
                                style: TextStyle(fontSize: 12, color: textColor)),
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
