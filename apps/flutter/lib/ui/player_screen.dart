import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/controller.dart';
import '../core/native.dart';
import 'link_preview_card.dart';
import 'theme.dart';
import 'web_embed_stub.dart' if (dart.library.js_interop) 'web_embed_web.dart';

/// Full-screen watching. Direct video files play natively (no ads); pages play in the Android
/// ad-block WebView, or in an <iframe> on the web.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  bool _failed = false;

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    Native.setPlayerActive(true);
    if (_c.playerIsFile && _c.playerUrl != null) {
      final v = VideoPlayerController.networkUrl(Uri.parse(_c.playerUrl!));
      _video = v;
      v.initialize().then((_) {
        if (!mounted) return;
        v.setLooping(true);
        v.play();
        setState(() {});
      }).catchError((_) {
        if (mounted) setState(() => _failed = true);
      });
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    Native.setPlayerActive(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  void _rotate() {
    final landscape = MediaQuery.of(context).orientation == Orientation.landscape;
    SystemChrome.setPreferredOrientations(
      landscape
          ? const [DeviceOrientation.portraitUp]
          : const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
    );
  }

  Widget _content() {
    final url = _c.playerUrl ?? '';
    if (_c.playerIsFile) {
      final v = _video;
      if (_failed) {
        return Center(
          child: TextButton(
            onPressed: () => openExternal(url),
            child: Text(context.s.t('playVideo'), style: const TextStyle(color: Colors.white)),
          ),
        );
      }
      if (v == null || !v.value.isInitialized) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      return GestureDetector(
        onTap: () {
          v.value.isPlaying ? v.pause() : v.play();
          setState(() {});
        },
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))),
            VideoProgressIndicator(v, allowScrubbing: true),
            if (!v.value.isPlaying)
              const Center(child: Icon(Icons.play_arrow, color: Colors.white70, size: 72)),
          ],
        ),
      );
    }
    if (kIsWeb) return buildWebEmbed(_c.playerEmbed ?? url);
    if (Native.supported) {
      return AndroidView(
        viewType: 'hivvo/webview',
        creationParams: <String, dynamic>{'url': url, 'blockAds': _c.settings.blockAds},
        creationParamsCodec: const StandardMessageCodec(),
      );
    }
    return Center(
      child: TextButton(
        onPressed: () => openExternal(url),
        child: Text(context.s.t('playVideo'), style: const TextStyle(color: Colors.white)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(child: _content()),
          if (!_c.inPip)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RoundButton('✕', _c.back),
                    if (!kIsWeb) ...[
                      const SizedBox(width: 8),
                      _RoundButton('⟳', _rotate),
                    ],
                    if (Native.supported) ...[
                      const SizedBox(width: 8),
                      _RoundButton('⧉', Native.enterPip),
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

class _RoundButton extends StatelessWidget {
  const _RoundButton(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.black.withOpacity(0.55), shape: BoxShape.circle),
        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 18)),
      ),
    );
  }
}
