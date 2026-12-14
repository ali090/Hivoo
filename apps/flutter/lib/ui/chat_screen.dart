import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/chat_session.dart';
import '../core/controller.dart';
import '../core/models.dart';
import 'gif_picker.dart';
import 'link_preview_card.dart';
import 'theme.dart';
import 'widgets.dart';

final RegExp _mention = RegExp(r'@([\p{L}\p{N}_]{3,20})', unicode: true);
final RegExp _mentionTail = RegExp(r'@([\p{L}\p{N}_]*)$', unicode: true);

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.controller, required this.channel});
  final AppController controller;
  final ChannelInfo channel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  ChatMessage? _editing;
  bool _showGifs = false;

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit(ChatSession session) {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    final edit = _editing;
    final ok = edit != null ? session.edit(edit.id, body) : session.sendMessage(body);
    if (ok) {
      _editing = null;
      _text.clear();
    }
  }

  void _actions(ChatSession session, ChatMessage m) {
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
              _action(ctx, s.t('copy'), c.text, () => Clipboard.setData(ClipboardData(text: m.content))),
              if (mine)
                _action(ctx, s.t('edit'), c.text, () {
                  setState(() {
                    _editing = m;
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
            final tail = _mentionTail.firstMatch(_text.text);
            final candidates = tail == null
                ? const <Member>[]
                : _c.members
                    .where((m) =>
                        m.userId != me?.userId &&
                        m.username.toLowerCase().startsWith(tail.group(1)!.toLowerCase()))
                    .take(8)
                    .toList();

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
                if (session.status != SocketStatus.open)
                  Container(
                    width: double.infinity,
                    color: c.glassStrong,
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      session.status == SocketStatus.connecting ? s.t('connecting') : s.t('disconnected'),
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                  ),
                if (session.error != null)
                  Container(
                    width: double.infinity,
                    color: c.glassStrong,
                    padding: const EdgeInsets.all(6),
                    child: Text(s.error(session.error!), style: TextStyle(color: c.danger, fontSize: 12)),
                  ),
                Expanded(
                  child: messages.isEmpty && session.status == SocketStatus.open
                      ? Center(child: Text(s.t('noMessages'), style: TextStyle(color: c.muted)))
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          itemCount: messages.length,
                          itemBuilder: (context, i) {
                            final m = messages[messages.length - 1 - i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: _Bubble(
                                key: ValueKey(m.id),
                                controller: _c,
                                message: m,
                                mine: m.userId == me?.userId,
                                mentionsMe: me != null && m.mentions.contains(me.username),
                                myId: me?.userId ?? '',
                                onReact: (e) => session.react(m.id, e),
                                onLongPress: () => _actions(session, m),
                              ),
                            );
                          },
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
                  Container(
                    color: c.glassStrong,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.t('editing'),
                                  style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w600)),
                              Text(_editing!.content,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12)),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() {
                            _editing = null;
                            _text.clear();
                          }),
                          icon: Icon(Icons.close, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                if (_showGifs)
                  GifPicker(
                    controller: _c,
                    onPick: (url) {
                      session.sendMessage(url);
                      setState(() => _showGifs = false);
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
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.controller,
    required this.message,
    required this.mine,
    required this.mentionsMe,
    required this.myId,
    required this.onReact,
    required this.onLongPress,
  });

  final AppController controller;
  final ChatMessage message;
  final bool mine;
  final bool mentionsMe;
  final String myId;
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
    final textColor = mine ? c.onAccent : c.text;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 4),
      bottomRight: Radius.circular(mine ? 4 : 18),
    );
    final isGif = gifUrlRegex.hasMatch(message.content.trim());
    final time = TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(message.createdAt)).format(context);
    final reactions = message.reactions.entries.where((e) => e.value.isNotEmpty).toList();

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
              colors: mine ? [c.accent, c.accent.withOpacity(0.78)] : [c.bubbleOther, c.bubbleOther],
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
              if (!mine)
                Text(message.username,
                    style: TextStyle(color: c.accent, fontWeight: FontWeight.w800, fontSize: 13)),
              if (isGif)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220, minHeight: 80),
                    child: netImage(message.content.trim(), fit: BoxFit.contain),
                  ),
                )
              else ...[
                Text.rich(
                  TextSpan(style: TextStyle(color: textColor), children: _spans(message.content, mine ? c.onAccent : c.accent)),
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
                                style: TextStyle(fontSize: 12, color: mine ? c.onAccent : c.text)),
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
