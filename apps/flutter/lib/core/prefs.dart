import 'dart:convert';

import 'kv_native.dart' if (dart.library.js_interop) 'kv_web.dart';
import 'models.dart';

class Settings {
  final String theme; // system | dark | light
  final String language; // system | ar | en
  final int accent; // ARGB
  final String chatBackground; // glow | plain | hive | aurora | sunset | forest
  final bool blurSensitive;
  final bool blockAds;
  final double fontScale; // 0.85 .. 1.35
  final int bubbleColor; // ARGB, 0 = follow the accent color
  final String bubbleShape; // round | soft | square
  final bool amoled; // pure black background in dark mode
  final int accent2; // ARGB, second color of the brand gradient
  final String bgTone; // navy | teal | plum | forest | graphite
  final bool notify; // background notifications (Android service)

  const Settings({
    this.theme = 'system',
    this.language = 'system',
    this.accent = 0xFF19D3C5,
    this.chatBackground = 'glow',
    this.blurSensitive = true,
    this.blockAds = true,
    this.fontScale = 1.0,
    this.bubbleColor = 0,
    this.bubbleShape = 'round',
    this.amoled = false,
    this.accent2 = 0xFF3B82F6,
    this.bgTone = 'navy',
    this.notify = false,
  });

  Settings copyWith({
    String? theme,
    String? language,
    int? accent,
    String? chatBackground,
    bool? blurSensitive,
    bool? blockAds,
    double? fontScale,
    int? bubbleColor,
    String? bubbleShape,
    bool? amoled,
    int? accent2,
    String? bgTone,
    bool? notify,
  }) =>
      Settings(
        theme: theme ?? this.theme,
        language: language ?? this.language,
        accent: accent ?? this.accent,
        chatBackground: chatBackground ?? this.chatBackground,
        blurSensitive: blurSensitive ?? this.blurSensitive,
        blockAds: blockAds ?? this.blockAds,
        fontScale: fontScale ?? this.fontScale,
        bubbleColor: bubbleColor ?? this.bubbleColor,
        bubbleShape: bubbleShape ?? this.bubbleShape,
        amoled: amoled ?? this.amoled,
        accent2: accent2 ?? this.accent2,
        bgTone: bgTone ?? this.bgTone,
        notify: notify ?? this.notify,
      );

  double get bubbleRadius => bubbleShape == 'square' ? 6 : (bubbleShape == 'soft' ? 12 : 20);

  @override
  bool operator ==(Object other) =>
      other is Settings &&
      other.theme == theme &&
      other.language == language &&
      other.accent == accent &&
      other.chatBackground == chatBackground &&
      other.blurSensitive == blurSensitive &&
      other.blockAds == blockAds &&
      other.fontScale == fontScale &&
      other.bubbleColor == bubbleColor &&
      other.bubbleShape == bubbleShape &&
      other.amoled == amoled &&
      other.accent2 == accent2 &&
      other.bgTone == bgTone &&
      other.notify == notify;

  @override
  int get hashCode => Object.hash(theme, language, accent, chatBackground, blurSensitive, blockAds,
      fontScale, bubbleColor, bubbleShape, amoled, accent2, bgTone, notify);
}

/// Token + settings only; no messages are cached on disk. Values live in a small string map that is
/// loaded once at startup and written through [kvPut] (Android SharedPreferences / web localStorage).
class Prefs {
  Prefs(this._m);
  final Map<String, String> _m;

  static Future<Prefs> open() async => Prefs(Map<String, String>.of(await kvLoadAll()));

  void _put(String key, String? value) {
    if (value == null) {
      _m.remove(key);
    } else {
      _m[key] = value;
    }
    kvPut(key, value);
  }

  Settings loadSettings() => Settings(
        theme: _m['theme'] ?? 'system',
        language: _m['language'] ?? 'system',
        accent: int.tryParse(_m['accent'] ?? '') ?? 0xFF19D3C5,
        chatBackground: _m['chatBackground'] ?? 'glow',
        blurSensitive: _m['blurSensitive'] != 'false',
        blockAds: _m['blockAds'] != 'false',
        fontScale: (double.tryParse(_m['fontScale'] ?? '') ?? 1.0).clamp(0.85, 1.35).toDouble(),
        bubbleColor: int.tryParse(_m['bubbleColor'] ?? '') ?? 0,
        bubbleShape: _m['bubbleShape'] ?? 'round',
        amoled: _m['amoled'] == 'true',
        accent2: int.tryParse(_m['accent2'] ?? '') ?? 0xFF3B82F6,
        bgTone: _m['bgTone'] ?? 'navy',
        notify: _m['notify'] == 'true',
      );

  Future<void> saveSettings(Settings s) async {
    _put('theme', s.theme);
    _put('language', s.language);
    _put('accent', s.accent.toString());
    _put('chatBackground', s.chatBackground);
    _put('blurSensitive', s.blurSensitive.toString());
    _put('blockAds', s.blockAds.toString());
    _put('fontScale', s.fontScale.toString());
    _put('bubbleColor', s.bubbleColor.toString());
    _put('bubbleShape', s.bubbleShape);
    _put('amoled', s.amoled.toString());
    _put('accent2', s.accent2.toString());
    _put('bgTone', s.bgTone);
    _put('notify', s.notify.toString());
  }

  String? raw(String key) => _m[key];
  void putRaw(String key, String? value) => _put(key, value);

  /// Last-read timestamp per channel ("channelId" -> epoch ms), kept as a small JSON map.
  Map<String, int> loadReads() {
    final raw = _m['reads'];
    if (raw == null) return {};
    try {
      final obj = jsonDecode(raw) as Map<String, dynamic>;
      return {for (final e in obj.entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      return {};
    }
  }

  void saveReads(Map<String, int> reads) => _put('reads', jsonEncode(reads));

  Session? loadSession() {
    final token = _m['token'];
    final id = _m['userId'];
    final name = _m['username'];
    if (token == null || id == null || name == null) return null;
    return Session(token, id, name);
  }

  Future<void> saveSession(Session s) async {
    _put('token', s.token);
    _put('userId', s.userId);
    _put('username', s.username);
  }

  Future<void> clearSession() async {
    _put('token', null);
    _put('userId', null);
    _put('username', null);
  }
}
