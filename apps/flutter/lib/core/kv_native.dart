import 'native.dart';

/// Android: key/value storage and external links go through the Kotlin layer.
Future<Map<String, String>> kvLoadAll() => Native.prefsAll();
Future<void> kvPut(String key, String? value) => Native.prefsPut(key, value);
Future<void> openExternal(String url) => Native.openUrl(url);
