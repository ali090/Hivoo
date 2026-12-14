import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/native.dart';
import '../core/kv_native.dart' if (dart.library.js_interop) '../core/kv_web.dart' show openExternal;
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
  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    Native.setPlayerActive(true);
  }

  @override
  void dispose() {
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
    if (kIsWeb) {
      return _c.playerIsFile ? buildWebVideo(url) : buildWebEmbed(_c.playerEmbed ?? url);
    }
    if (Native.supported) {
      // Direct video files use the native VideoView (no ads); pages use the ad-block WebView.
      return _HybridView(
        viewType: _c.playerIsFile ? 'hivvo/video' : 'hivvo/webview',
        params: <String, dynamic>{'url': url, 'blockAds': _c.settings.blockAds},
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

/// Android view in Hybrid Composition mode. The default (texture) mode cannot show video
/// surfaces: WebViews play sound over a black picture and VideoView renders in the wrong place.
class _HybridView extends StatelessWidget {
  const _HybridView({required this.viewType, required this.params});
  final String viewType;
  final Map<String, dynamic> params;

  @override
  Widget build(BuildContext context) {
    return PlatformViewLink(
      viewType: viewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
        },
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
      ),
      onCreatePlatformView: (PlatformViewCreationParams p) {
        return PlatformViewsService.initExpensiveAndroidView(
          id: p.id,
          viewType: viewType,
          layoutDirection: TextDirection.ltr,
          creationParams: params,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => p.onFocusChanged(true),
        )
          ..addOnPlatformViewCreatedListener(p.onPlatformViewCreated)
          ..create();
      },
    );
  }
}
