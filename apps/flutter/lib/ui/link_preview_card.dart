import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/controller.dart';
import '../core/models.dart';
import 'theme.dart';
import 'widgets.dart';

final RegExp _urlRegex = RegExp(r'''https?://[^\s<>"']+''', caseSensitive: false);
final RegExp _trailing = RegExp(r'''[).,!?؟،;:'"]+$''');

String? firstUrl(String content) {
  final m = _urlRegex.firstMatch(content);
  return m?.group(0)?.replaceAll(_trailing, '');
}

Future<void> openExternal(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Preview card for the first link in a message. Direct video and embeds open the full-screen
/// player; everything else opens the browser. Sensitive previews stay hidden until revealed.
class LinkPreviewCard extends StatefulWidget {
  const LinkPreviewCard({super.key, required this.controller, required this.content});
  final AppController controller;
  final String content;

  @override
  State<LinkPreviewCard> createState() => _LinkPreviewCardState();
}

class _LinkPreviewCardState extends State<LinkPreviewCard> {
  Future<LinkPreview?>? _future;
  String? _url;
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _url = firstUrl(widget.content);
    if (_url != null) _future = widget.controller.loadPreview(_url!);
  }

  @override
  Widget build(BuildContext context) {
    if (_future == null) return const SizedBox.shrink();
    return FutureBuilder<LinkPreview?>(
      future: _future,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null || !p.hasContent) return const SizedBox.shrink();
        return _body(context, p);
      },
    );
  }

  Widget _body(BuildContext context, LinkPreview p) {
    final c = context.c;
    final s = context.s;
    final hidden = p.sensitive && context.settings.blurSensitive && !_revealed;
    final w = p.width;
    final h = p.height;
    final ratio = (w != null && h != null && h > 0) ? (w / h).clamp(0.6, 2.4).toDouble() : 16 / 9;
    final hasMedia = p.videoUrl != null || p.embedUrl != null || p.image != null;

    Widget poster({required VoidCallback onTap, bool play = true}) => GestureDetector(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              if (p.image != null)
                netImage(p.image!),
              if (play)
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(color: Colors.black.withOpacity(0.6), shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow, color: Colors.white, size: 32),
                  ),
                ),
            ],
          ),
        );

    Widget media;
    if (hidden) {
      media = Container(
        color: const Color(0xFF111A19),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🙈', style: TextStyle(fontSize: 30)),
            Text(s.t('sensitiveContent'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SizedBox(
              width: 120,
              child: PrimaryButton(s.t('reveal'), () => setState(() => _revealed = true)),
            ),
          ],
        ),
      );
    } else if (p.videoUrl != null) {
      media = poster(onTap: () => widget.controller.openPlayer(p.videoUrl!, true));
    } else if (p.embedUrl != null) {
      media = poster(onTap: () => widget.controller.openPlayer(p.url, false, embed: p.embedUrl));
    } else {
      media = poster(onTap: () => openExternal(p.url), play: false);
    }

    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasMedia) AspectRatio(aspectRatio: ratio, child: ColoredBox(color: Colors.black, child: media)),
          InkWell(
            onTap: () => openExternal(p.url),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p.siteName != null)
                    Text(p.siteName!, maxLines: 1, style: TextStyle(color: c.muted, fontSize: 11)),
                  if (hidden)
                    Text(s.t('sensitiveContent'), style: TextStyle(color: c.text, fontWeight: FontWeight.w700))
                  else ...[
                    if (p.title != null)
                      Text(p.title!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                    if (p.description != null)
                      Text(p.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.muted, fontSize: 13)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
