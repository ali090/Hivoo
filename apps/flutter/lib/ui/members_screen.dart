import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final myRole = controller.myRole;
    final me = controller.session?.userId;
    final members = controller.members;

    String roleLabel(String r) => r == Roles.owner
        ? s.t('roleOwner')
        : r == Roles.moderator
            ? s.t('roleModerator')
            : s.t('roleMember');

    return AppBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: controller.back,
                  icon: Icon(Icons.arrow_back, color: c.text),
                  tooltip: s.t('back'),
                ),
                Text('${s.t('members')} (${members.length})',
                    style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700)),
              ],
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: members.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final m = members[i];
                  final isMe = m.userId == me;
                  final canManage = myRole == Roles.owner && m.role != Roles.owner;
                  final canKick = !isMe &&
                      ((myRole == Roles.owner && m.role != Roles.owner) ||
                          (myRole == Roles.moderator && m.role == Roles.member));
                  return Glass(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        HexAvatar(m.username, size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(isMe ? '${m.username} (${s.t('you')})' : m.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500)),
                              Text(roleLabel(m.role),
                                  style: TextStyle(
                                      color: m.role == Roles.member ? c.muted : c.accent, fontSize: 12)),
                            ],
                          ),
                        ),
                        if (canKick)
                          _Pill(s.t('kick'), c.danger, () async {
                            final ok = await confirmDialog(
                              context,
                              title: s.t('kick'),
                              body: s.t('kickConfirm').replaceFirst('%s', m.username),
                              action: s.t('kick'),
                            );
                            if (ok) controller.kickMember(m.userId);
                          }),
                        if (canManage) ...[
                          const SizedBox(width: 6),
                          m.role == Roles.member
                              ? _Pill(s.t('makeModerator'), c.accent,
                                  () => controller.setRole(m.userId, Roles.moderator))
                              : _Pill(s.t('makeMember'), c.accent,
                                  () => controller.setRole(m.userId, Roles.member)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color, this.onTap);
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: context.c.glassStrong, borderRadius: BorderRadius.circular(50)),
        child: Text(label, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
