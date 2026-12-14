import 'package:flutter/foundation.dart';

/// Where the Hivvo Worker lives. On the web the app is served by the Worker itself,
/// so the page origin is the API; on Android we use the production address.
const String _production = 'https://hivvo.luyaluya131.workers.dev';

String get apiBase {
  if (kIsWeb) {
    final origin = Uri.base.origin;
    if (origin.startsWith('http')) return origin;
  }
  return _production;
}

String get wsBase => apiBase.replaceFirst(RegExp(r'^http'), 'ws');
