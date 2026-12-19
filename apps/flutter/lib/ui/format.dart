import 'package:flutter/material.dart';
import '../core/models.dart';
import '../core/strings.dart';

/// Light message formatting: **bold**, *italic*, ~~strike~~, `code`, ```blocks```,
/// "- " bullet lists and @mentions.
final RegExp _formatPattern = RegExp(
  r'```([\s\S]+?)```|\*\*([^\n]+?)\*\*|~~([^\n]+?)~~|\*([^\s*][^*\n]*?)\*|`([^`\n]+)`|@([\p{L}\p{N}_]{3,20})',
  unicode: true,
);
final RegExp _bulletPattern = RegExp(r'^- ', multiLine: true);

List<InlineSpan> formatSpans(
  String text, {
  required Color mentionColor,
  required bool underlineMention,
  required Color codeBackground,
}) {
  final src = text.replaceAll(_bulletPattern, '• ');
  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in _formatPattern.allMatches(src)) {
    if (m.start > last) spans.add(TextSpan(text: src.substring(last, m.start)));
    final block = m.group(1);
    final bold = m.group(2);
    final strike = m.group(3);
    final italic = m.group(4);
    final code = m.group(5);
    if (block != null) {
      spans.add(TextSpan(
        text: block.trim(),
        style: TextStyle(fontFamily: 'monospace', backgroundColor: codeBackground, fontSize: 13),
      ));
    } else if (bold != null) {
      spans.add(TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w700)));
    } else if (strike != null) {
      spans.add(TextSpan(text: strike, style: const TextStyle(decoration: TextDecoration.lineThrough)));
    } else if (italic != null) {
      spans.add(TextSpan(text: italic, style: const TextStyle(fontStyle: FontStyle.italic)));
    } else if (code != null) {
      spans.add(TextSpan(
        text: code,
        style: TextStyle(fontFamily: 'monospace', backgroundColor: codeBackground, fontSize: 13),
      ));
    } else {
      spans.add(TextSpan(
        text: m.group(0),
        style: TextStyle(
          color: mentionColor,
          fontWeight: FontWeight.w700,
          decoration: underlineMention ? TextDecoration.underline : TextDecoration.none,
        ),
      ));
    }
    last = m.end;
  }
  if (last < src.length) spans.add(TextSpan(text: src.substring(last)));
  return spans;
}

/// True when the message is just a few emoji (shown large, without a bubble).
bool isEmojiOnly(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 24) return false;
  var units = 0;
  for (final r in t.runes) {
    if (r == 0x200D || r == 0xFE0F || r == 0x20E3 || (r >= 0x1F3FB && r <= 0x1F3FF)) continue;
    if (r == 0x20 || r == 0x0A) continue;
    final emoji = (r >= 0x1F300 && r <= 0x1FAFF) ||
        (r >= 0x2600 && r <= 0x27BF) ||
        (r >= 0x1F000 && r <= 0x1F2FF) ||
        (r >= 0x2B00 && r <= 0x2BFF) ||
        (r >= 0x231A && r <= 0x23FF) ||
        r == 0x00A9 ||
        r == 0x00AE ||
        r == 0x203C ||
        r == 0x2049 ||
        r == 0x2122 ||
        r == 0x2139;
    if (!emoji) return false;
    // A flag is two regional indicators: count the pair once.
    if (r >= 0x1F1E6 && r <= 0x1F1FF) {
      units += 1;
      continue;
    }
    units += 2;
  }
  return units >= 2 && units <= 10;
}

/// "Online now" or "Last seen 5 min ago" for a member.
String lastSeenText(Strings s, Member m) {
  if (m.online) return s.t('onlineNow');
  if (m.lastSeen <= 0) return s.t('neverSeen');
  final diff = DateTime.now().millisecondsSinceEpoch - m.lastSeen;
  final minutes = (diff / 60000).floor();
  final String ago;
  if (minutes < 60) {
    ago = s.t('agoMin').replaceFirst('%s', '${minutes < 1 ? 1 : minutes}');
  } else if (minutes < 60 * 24) {
    ago = s.t('agoHour').replaceFirst('%s', '${(minutes / 60).floor()}');
  } else {
    ago = s.t('agoDay').replaceFirst('%s', '${(minutes / 1440).floor()}');
  }
  return '${s.t('lastSeen')} $ago';
}
