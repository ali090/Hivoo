import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const _trusted = [
  'youtube.com',
  'youtube-nocookie.com',
  'dailymotion.com',
  'vimeo.com',
  'streamable.com',
];

final Set<String> _registered = <String>{};

/// Embeds the player page in an <iframe>. Known players run unsandboxed (they need it);
/// unknown embeds are sandboxed.
Widget buildWebEmbed(String url) {
  final viewType = 'hivvo-embed-${url.hashCode}';
  if (_registered.add(viewType)) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    final trusted = _trusted.any((d) => host == d || host.endsWith('.$d'));
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int id) {
      final iframe = web.HTMLIFrameElement()
        ..src = url
        ..allowFullscreen = true;
      iframe.style.border = 'none';
      iframe.style.width = '100%';
      iframe.style.height = '100%';
      iframe.allow = 'autoplay; fullscreen; picture-in-picture; encrypted-media';
      iframe.referrerPolicy = 'strict-origin-when-cross-origin';
      if (!trusted) {
        iframe.setAttribute('sandbox', 'allow-scripts allow-same-origin allow-presentation');
      }
      return iframe;
    });
  }
  return HtmlElementView(viewType: viewType);
}

/// Direct video file in a native <video> element (controls, loop, no ads).
Widget buildWebVideo(String url) {
  final viewType = 'hivvo-video-${url.hashCode}';
  if (_registered.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int id) {
      final video = web.HTMLVideoElement()
        ..src = url
        ..controls = true
        ..autoplay = true
        ..loop = true;
      video.setAttribute('playsinline', 'true');
      video.style.width = '100%';
      video.style.height = '100%';
      video.style.backgroundColor = 'black';
      return video;
    });
  }
  return HtmlElementView(viewType: viewType);
}
