import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/models.dart';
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
                leading: const HexAvatar('H', size: 44),
                title: Text(controller.session?.username ?? '',
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                subtitle: Text('Hivvo', style: TextStyle(color: c.muted)),
              ),
              const Divider(),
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
          ? FloatingActionButton(
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              tooltip: s.t('createChannel'),
              onPressed: () => _createChannel(context),
              child: const Icon(Icons.add),
            )
          : null,
      body: AppBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                      icon: Icon(Icons.menu, color: c.text),
                      tooltip: s.t('menu'),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      selected?.name ?? 'Hivvo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              if (servers.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: servers.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final sv = servers[i];
                      final active = sv.id == controller.selectedServerId;
                      return ChoiceChip(
                        avatar: HexAvatar(sv.name, size: 22),
                        label: Text(sv.name),
                        selected: active,
                        selectedColor: c.accent,
                        backgroundColor: c.glass,
                        labelStyle: TextStyle(color: active ? c.onAccent : c.text, fontWeight: FontWeight.w600),
                        side: BorderSide(color: c.border),
                        showCheckmark: false,
                        onSelected: (_) => controller.selectServer(sv.id),
                      );
                    },
                  ),
                ),
              if (selected != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Glass(
                    radius: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('${s.t('yourInviteCode')}: ${selected.inviteCode}',
                              style: TextStyle(color: c.muted)),
                        ),
                        TextButton(
                          onPressed: () => showQrDialog(context, controller.inviteLink(selected.inviteCode)),
                          child: Text('QR', style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
                        ),
                        TextButton(
                          onPressed: () => Clipboard.setData(ClipboardData(text: selected.inviteCode)),
                          child: Text(s.t('copy'), style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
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
              Expanded(child: _body(context, selected, channels)),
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
        backgroundColor: c.dark ? const Color(0xFF0A1C1A) : Colors.white,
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
              const HexAvatar('H', size: 110),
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
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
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
        return Padding(
          key: ValueKey(ch.id),
          padding: const EdgeInsets.only(bottom: 8),
          child: Glass(
            onTap: () => controller.openChannel(ch),
            padding: const EdgeInsetsDirectional.only(start: 14, end: 2, top: 10, bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accent.withOpacity(0.16), shape: BoxShape.circle),
                  child: icon != null
                      ? Text(icon, style: const TextStyle(fontSize: 21))
                      : Text('#', style: TextStyle(color: c.accent, fontSize: 20, fontWeight: FontWeight.w800)),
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
                      Text(preview,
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
                            color: isMuted ? c.glassStrong : c.accent, borderRadius: BorderRadius.circular(50)),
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
        );
      },
    );
  }
}
