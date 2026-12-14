import 'package:web/web.dart' as web;

/// Web: localStorage and window.open.
Future<Map<String, String>> kvLoadAll() async {
  final out = <String, String>{};
  final storage = web.window.localStorage;
  for (var i = 0; i < storage.length; i++) {
    final key = storage.key(i);
    if (key == null || !key.startsWith('hivvo.')) continue;
    final value = storage.getItem(key);
    if (value != null) out[key.substring(6)] = value;
  }
  return out;
}

Future<void> kvPut(String key, String? value) async {
  if (value == null) {
    web.window.localStorage.removeItem('hivvo.$key');
  } else {
    web.window.localStorage.setItem('hivvo.$key', value);
  }
}

Future<void> openExternal(String url) async {
  web.window.open(url, '_blank');
}
