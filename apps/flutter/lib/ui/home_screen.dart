import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/models.dart';
import '../core/strings.dart';
import 'qr_dialog.dart';
import 'theme.dart';
import 'widgets.dart';

String _when(BuildContext context, int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (!d.isBefore(today)) return TimeOfDay.fromDateTime(d).format(context);
  if (!d.isBefore(today.subtract(const Duration(days: 1)))) return context.s.t('yesterday');
  return '${d.day}/${d.month}';
}

const _channelEmojis = ['💬', '🎮', '🎵', '📸', '🍔', '⚽', '📚', '💼', '🏠', '❤️', '😂', '🔥', '🎉', '📢', '🛒', '✈️'];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller});
  final AppController controller;

  Future<void> _createServer(BuildContext context) => showInputDialog(
        context,
        title: context.s.t('createCommunity'),
        label: context.s.t('communityName'),
        confirm: context.s.t('create'),
        submit: controller.createServer,
      );

  Future<void> _joinServer(BuildContext context) => showInputDialog(
        context,
        title: context.s.t('joinCommunity'),
        label: context.s.t('inviteCode'),
        hint: context.s.t('inviteCodeHint'),
        confirm: context.s.t('join'),
        maxLength: 8,
        submit: controller.joinServer,
      );

  Future<void> _createChannel(BuildContext context) => showInputDialog(
        context,
        title: context.s.t('createChannel'),
        label: context.s.t('channelName'),
        confirm: context.s.t('create'),
        submit: controller.createChannel,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final servers = controller.servers;
    final selected = controller.selectedServer;
    final channels = controller.orderedChannels;

    return Scaffold(
      backgroundColor: Colors.transparent,
      drawer: Drawer(
        backgroundColor: c.dark ? c.bg : Colors.white,
        child: SafeArea(
          child: ListView(
            children: [
              ListTile(
                leading: RoundAvatar(controller.session?.username ?? 'H', size: 44, brand: true),
                title: Text(controller.session?.username ?? '',
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                subtitle: Text('Hivvo', style: TextStyle(color: c.muted)),
              ),
              const Divider(),
              if (selected != null)
                ListTile(
                  leading: Icon(Icons.vpn_key_outlined, color: c.accent),
                  title: Text('${s.t('yourInviteCode')}: ${selected.inviteCode}', style: TextStyle(color: c.text)),
                  trailing: Text(s.t('copy'), style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: selected.inviteCode));
                    Navigator.of(context).pop();
                  },
                ),
              if (selected != null && canModerate(selected.role))
                ListTile(
                  leading: Icon(Icons.link, color: c.accent),
                  title: Text(s.t('invites'), style: TextStyle(color: c.text)),
                  onTap: () {
                    Navigator.of(context).pop();
                    _showInvites(context);
                  },
                ),
              ListTile(
                leading: Icon(Icons.add, color: c.accent),
                title: Text(s.t('createCommunity'), style: TextStyle(color: c.text)),
                onTap: () {
                  Navigator.of(context).pop();
                  _createServer(context);
                },
              ),
              ListTile(
                leading: Icon(Icons.login, color: c.accent),
                title: Text(s.t('joinCommunity'), style: TextStyle(color: c.text)),
                onTap: () {
                  Navigator.of(context).pop();
                  _joinServer(context);
                },
              ),
              ListTile(
                leading: Icon(Icons.settings, color: c.accent),
                title: Text(s.t('settings'), style: TextStyle(color: c.text)),
                onTap: () {
                  Navigator.of(context).pop();
                  controller.openSettings();
                },
              ),
              ListTile(
                leading: Icon(Icons.logout, color: c.danger),
                title: Text(s.t('logout'), style: TextStyle(color: c.danger)),
                onTap: () {
                  Navigator.of(context).pop();
                  controller.logout();
                },
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: (selected != null && canModerate(selected.role))
          ? Padding(
              padding: const EdgeInsets.only(bottom: 74),
              child: Tooltip(
                message: s.t('createChannel'),
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    gradient: c.brand,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: c.accent2.withOpacity(0.45), blurRadius: 22, offset: const Offset(0, 8))],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _createChannel(context),
                      child: Icon(Icons.add, color: c.onAccent, size: 28),
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: AppBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 4),
                    child: Row(
                      children: [
                        Builder(
                          builder: (ctx) => GestureDetector(
                            onTap: () => Scaffold.of(ctx).openDrawer(),
                            child: RoundAvatar(controller.session?.username ?? 'H', size: 40, brand: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            controller.inDmTab ? s.t('sendDm') : (selected?.name ?? 'Hivvo'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (selected != null)
                          IconButton(
                            onPressed: () => showQrDialog(context, controller.inviteLink(selected.inviteCode)),
                            icon: Icon(Icons.qr_code_2, color: c.text),
                            tooltip: 'QR',
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 92,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      children: [
                        if (servers.isNotEmpty)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 14),
                            child: GestureDetector(
                              onTap: () => controller.selectServer(AppController.dmTab),
                              child: SizedBox(
                                width: 64,
                                child: Column(
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          padding: EdgeInsets.all(controller.inDmTab ? 2.5 : 0),
                                          decoration: BoxDecoration(
                                              gradient: controller.inDmTab ? c.brand : null, shape: BoxShape.circle),
                                          child: Container(
                                            width: controller.inDmTab ? 43 : 48,
                                            height: controller.inDmTab ? 43 : 48,
                                            decoration: BoxDecoration(color: c.glassStrong, shape: BoxShape.circle),
                                            child: Icon(Icons.forum_rounded, color: c.accent, size: 24),
                                          ),
                                        ),
                                        if (controller.dmUnread > 0)
                                          PositionedDirectional(
                                            top: -2,
                                            end: -2,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                  color: c.danger, borderRadius: BorderRadius.circular(50)),
                                              child: Text('${controller.dmUnread}',
                                                  style: const TextStyle(
                                                      color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(s.t('dmTab'),
                                        maxLines: 1,
                                        style: TextStyle(
                                            color: controller.inDmTab ? c.text : c.muted,
                                            fontSize: 12,
                                            fontWeight: controller.inDmTab ? FontWeight.w700 : FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        for (final sv in servers)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 14),
                            child: GestureDetector(
                              onTap: () => controller.selectServer(sv.id),
                              child: SizedBox(
                                width: 64,
                                child: Column(
                                  children: [
                                    RoundAvatar(sv.name, size: 48, ring: sv.id == controller.selectedServerId),
                                    const SizedBox(height: 4),
                                    Text(sv.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: sv.id == controller.selectedServerId ? c.text : c.muted,
                                            fontSize: 12,
                                            fontWeight: sv.id == controller.selectedServerId
                                                ? FontWeight.w700
                                                : FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        GestureDetector(
                          onTap: () => _joinServer(context),
                          child: SizedBox(
                            width: 64,
                            child: Column(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: c.muted, width: 1.5),
                                  ),
                                  child: Icon(Icons.add, color: c.muted),
                                ),
                                const SizedBox(height: 2),
                                Text(s.t('join'), style: TextStyle(color: c.muted, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (controller.sharedText != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Glass(
                        radius: 14,
                        padding: const EdgeInsetsDirectional.only(start: 14, end: 4, top: 6, bottom: 6),
                        child: Row(
                          children: [
                            Icon(Icons.share, size: 18, color: c.accent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.t('shareToChannel'),
                                      style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w700)),
                                  Text(controller.sharedText!.replaceAll('\n', ' '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: c.muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: controller.clearSharedText,
                              icon: Icon(Icons.close, size: 18, color: c.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: c.glass,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                        border: Border(top: BorderSide(color: c.border)),
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                        child: controller.inDmTab ? _dmList(context) : _body(context, selected, channels),
                      ),
                    ),
                  ),
                ],
              ),
              PositionedDirectional(
                start: 16,
                end: 16,
                bottom: 12,
                child: _navBar(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navBar(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget item(IconData icon, String label, bool active, VoidCallback? onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 24, color: active ? c.accent : c.muted),
                  const SizedBox(height: 2),
                  Text(label,
                      style: TextStyle(
                          fontSize: 11,
                          color: active ? c.accent : c.muted,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                ],
              ),
            ),
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: c.dark ? c.surface.withOpacity(0.85) : Colors.white.withOpacity(0.92),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              item(Icons.chat_bubble_rounded, s.t('chatsTab'), true, null),
              item(Icons.group_rounded, s.t('members'),
                  false, controller.selectedServer == null ? null : controller.openMembers),
              item(Icons.settings_rounded, s.t('settings'), false, controller.openSettings),
            ],
          ),
        ),
      ),
    );
  }

  void _pickIcon(BuildContext context, ChannelInfo ch) {
    final c = context.c;
    final s = context.s;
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
              Text(s.t('channelIcon'), style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final e in _channelEmojis)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        controller.setChannelIcon(ch.id, e);
                        Navigator.of(ctx).pop();
                      },
                      child: Padding(padding: const EdgeInsets.all(9), child: Text(e, style: const TextStyle(fontSize: 26))),
                    ),
                ],
              ),
              TextButton(
                onPressed: () {
                  controller.setChannelIcon(ch.id, null);
                  Navigator.of(ctx).pop();
                },
                child: Text(s.t('defaultIcon')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dmList(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final dms = [...controller.dms]
      ..sort((a, b) => (b.last?.createdAt ?? 0).compareTo(a.last?.createdAt ?? 0));
    if (dms.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(s.t('dmEmpty'), textAlign: TextAlign.center, style: TextStyle(color: c.muted)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
      itemCount: dms.length,
      itemBuilder: (context, i) {
        final d = dms[i];
        final last = d.last;
        final draft = controller.draftFor(d.id).trim().replaceAll('\n', ' ');
        final preview = last == null
            ? ''
            : (last.hasImage && last.content.isEmpty
                ? s.t('photo')
                : (gifUrlRegex.hasMatch(last.content.trim()) ? s.t('gifWord') : last.content.replaceAll('\n', ' ')));
        return InkWell(
          onTap: () => controller.openChannel(d.asChannel()),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 16, top: 10, bottom: 10),
            child: Row(
              children: [
                RoundAvatar(d.username, size: 54),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: c.text,
                              fontSize: 16,
                              fontWeight: d.unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(draft.isNotEmpty ? '${s.t('draft')}: $draft' : preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: draft.isNotEmpty ? c.danger : (d.unread > 0 ? c.text : c.muted),
                              fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (last != null)
                      Text(_when(context, last.createdAt),
                          style: TextStyle(color: d.unread > 0 ? c.accent : c.muted, fontSize: 11)),
                    const SizedBox(height: 4),
                    if (d.unread > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(gradient: c.brand, borderRadius: BorderRadius.circular(50)),
                        child: Text(d.unread > 99 ? '99+' : '${d.unread}',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.onAccent, fontSize: 12, fontWeight: FontWeight.w800)),
                      )
                    else
                      const SizedBox(height: 20),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Manage invite links: create one with an expiry / use limit, copy it, revoke it.
  void _showInvites(BuildContext context) {
    final c = context.c;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.dark ? c.surface : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _InvitesSheet(controller: controller),
    );
  }

  Widget _body(BuildContext context, ServerInfo? selected, List<ChannelInfo> channels) {
    final c = context.c;
    final s = context.s;
    if (selected == null) {
      if (controller.loading) return const ChannelListSkeleton();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const RoundAvatar('H', size: 110, brand: true),
              const SizedBox(height: 12),
              Text(s.t('noCommunitiesTitle'),
                  style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(s.t('noCommunitiesBody'), textAlign: TextAlign.center, style: TextStyle(color: c.muted)),
              const SizedBox(height: 16),
              PrimaryButton(s.t('createCommunity'), () => _createServer(context)),
              const SizedBox(height: 8),
              Glass(
                radius: 24,
                onTap: () => _joinServer(context),
                padding: const EdgeInsets.all(14),
                child: Center(
                  child: Text(s.t('joinCommunity'),
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (controller.loading && channels.isEmpty) return const ChannelListSkeleton();
    if (channels.isEmpty) {
      return Center(child: Text(s.t('noChannels'), style: TextStyle(color: c.muted)));
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
      itemCount: channels.length,
      onReorder: controller.reorderChannel,
      itemBuilder: (context, i) {
        final ch = channels[i];
        final last = ch.last;
        final isMuted = controller.muted.contains(ch.id);
        final unread = ch.unread;
        final icon = controller.channelIcons[ch.id];
        final preview = last == null
            ? s.t('noChannelMessages')
            : '${last.username}: ${last.hasImage && last.content.isEmpty ? s.t('photo') : (gifUrlRegex.hasMatch(last.content.trim()) ? s.t('gifWord') : last.content.replaceAll('\n', ' '))}';
        final draft = controller.draftFor(ch.id).trim().replaceAll('\n', ' ');
        final hot = unread > 0 && !isMuted;
        return Material(
          key: ValueKey(ch.id),
          color: hot ? c.accent.withOpacity(0.10) : Colors.transparent,
          child: InkWell(
            onTap: () => controller.openChannel(ch),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 4, top: 10, bottom: 10),
              child: Row(
              children: [
                Opacity(
                  opacity: isMuted ? 0.6 : 1,
                  child: icon != null
                      ? Container(
                          width: 54,
                          height: 54,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.accent.withOpacity(0.18), shape: BoxShape.circle),
                          child: Text(icon, style: const TextStyle(fontSize: 26)),
                        )
                      : Container(
                          width: 54,
                          height: 54,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              gradient: isMuted ? null : c.brand,
                              color: isMuted ? c.glassStrong : null,
                              shape: BoxShape.circle),
                          child: Text('#',
                              style: TextStyle(
                                  color: isMuted ? c.muted : c.onAccent, fontSize: 24, fontWeight: FontWeight.w800)),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ch.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: c.text,
                              fontSize: 16,
                              fontWeight: unread > 0 && !isMuted ? FontWeight.w800 : FontWeight.w600)),
                      const SizedBox(height: 2),
                      draft.isNotEmpty
                          ? Text.rich(
                              TextSpan(children: [
                                TextSpan(
                                    text: '${s.t('draft')}: ',
                                    style: TextStyle(color: c.danger, fontWeight: FontWeight.w700)),
                                TextSpan(text: draft),
                              ]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.muted, fontSize: 13))
                          : Text(preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: unread > 0 && !isMuted ? c.text : c.muted, fontSize: 13)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isMuted) Icon(Icons.notifications_off, size: 13, color: c.muted),
                        if (isMuted) const SizedBox(width: 4),
                        if (last != null)
                          Text(_when(context, last.createdAt),
                              style: TextStyle(color: unread > 0 && !isMuted ? c.accent : c.muted, fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (unread > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                            gradient: isMuted ? null : c.brand,
                            color: isMuted ? c.glassStrong : null,
                            borderRadius: BorderRadius.circular(50)),
                        child: Text(unread > 99 ? '99+' : '$unread',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: isMuted ? c.muted : c.onAccent, fontSize: 12, fontWeight: FontWeight.w800)),
                      )
                    else
                      const SizedBox(height: 20),
                  ],
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert, size: 20, color: c.muted),
                  onSelected: (v) {
                    if (v == 'mute') controller.toggleMute(ch.id);
                    if (v == 'icon') _pickIcon(context, ch);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'mute', child: Text(isMuted ? s.t('unmute') : s.t('mute'))),
                    PopupMenuItem(value: 'icon', child: Text(s.t('channelIcon'))),
                  ],
                ),
              ],
            ),
            ),
          ),
        );
      },
    );
  }
}

class _InvitesSheet extends StatefulWidget {
  const _InvitesSheet({required this.controller});
  final AppController controller;

  @override
  State<_InvitesSheet> createState() => _InvitesSheetState();
}

class _InvitesSheetState extends State<_InvitesSheet> {
  List<InviteInfo>? _list;
  int? _hours = 24; // null = never expires
  int? _maxUses = 1; // null = unlimited
  bool _busy = false;

  static const _hourChoices = <int?>[1, 24, 24 * 7, null];
  static const _useChoices = <int?>[1, 5, 20, null];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await widget.controller.listInvites();
    if (mounted) setState(() => _list = list);
  }

  Future<void> _create() async {
    setState(() => _busy = true);
    final invite = await widget.controller.createInvite(hours: _hours, maxUses: _maxUses);
    if (invite != null) {
      Clipboard.setData(ClipboardData(text: widget.controller.inviteLink(invite.code)));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  String _hoursLabel(Strings s, int? h) {
    if (h == null) return s.t('unlimited');
    if (h >= 24) return s.t('daysShort').replaceFirst('%s', '${h ~/ 24}');
    return s.t('hoursShort').replaceFirst('%s', '$h');
  }

  Widget _choices(HivvoColors c, List<int?> values, int? current, String Function(int?) label,
      ValueChanged<int?> onPick) {
    return Wrap(
      spacing: 8,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(label(v)),
            selected: v == current,
            onSelected: (_) => setState(() => onPick(v)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final ctrl = widget.controller;
    final list = _list;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.t('invites'), style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text(s.t('inviteExpiry'), style: TextStyle(color: c.muted, fontSize: 12)),
              const SizedBox(height: 4),
              _choices(c, _hourChoices, _hours, (v) => _hoursLabel(s, v), (v) => _hours = v),
              const SizedBox(height: 10),
              Text(s.t('inviteMaxUses'), style: TextStyle(color: c.muted, fontSize: 12)),
              const SizedBox(height: 4),
              _choices(c, _useChoices, _maxUses, (v) => v == null ? s.t('unlimited') : '$v', (v) => _maxUses = v),
              const SizedBox(height: 12),
              PrimaryButton(s.t('newInvite'), _busy ? null : _create, busy: _busy),
              const SizedBox(height: 12),
              if (list == null)
                const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
              else if (list.isEmpty)
                Text(s.t('noInvites'), style: TextStyle(color: c.muted))
              else
                for (final inv in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.link, color: c.accent),
                    title: Text(inv.code, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [
                        inv.maxUses == null
                            ? s.t('usesOf').replaceFirst('%s', '${inv.uses}')
                            : s.t('usesOfMax').replaceFirst('%s', '${inv.uses}').replaceFirst('%s', '${inv.maxUses}'),
                        if (inv.expiresAt != null)
                          _hoursLabel(s, ((inv.expiresAt! - DateTime.now().millisecondsSinceEpoch) / 3600000).ceil().clamp(1, 24 * 30).toInt()),
                      ].join(' · '),
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.copy, size: 20, color: c.text),
                          tooltip: s.t('shareLink'),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: ctrl.inviteLink(inv.code)));
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(s.t('copiedDone')), duration: const Duration(seconds: 1)));
                          },
                        ),
                        IconButton(
                          icon: Icon(Icons.block, size: 20, color: c.danger),
                          tooltip: s.t('revoke'),
                          onPressed: () async {
                            await ctrl.revokeInvite(inv.code);
                            await _load();
                          },
                        ),
                      ],
                    ),
                  ),
              if (ctrl.myRole == Roles.owner) ...[
                const Divider(),
                TextButton.icon(
                  onPressed: () async {
                    final ok = await confirmDialog(context,
                        title: s.t('resetCode'), body: s.t('resetCodeBody'), action: s.t('resetCode'));
                    if (ok) await ctrl.resetInviteCode();
                  },
                  icon: Icon(Icons.refresh, color: c.danger),
                  label: Text(s.t('resetCode'), style: TextStyle(color: c.danger)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
