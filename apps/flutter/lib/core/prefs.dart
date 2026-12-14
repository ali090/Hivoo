import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class Settings {
  final String theme; // system | dark | light
  final String language; // system | ar | en
  final int accent; // ARGB
  final String chatBackground; // glow | plain | hive | aurora | sunset | forest
  final bool blurSensitive;
  final bool blockAds;

  const Settings({
    this.theme = 'system',
    this.language = 'system',
    this.accent = 0xFF19D3C5,
    this.chatBackground = 'glow',
    this.blurSensitive = true,
    this.blockAds = true,
  });

  Settings copyWith({
    String? theme,
    String? language,
    int? accent,
    String? chatBackground,
    bool? blurSensitive,
    bool? blockAds,
  }) =>
      Settings(
        theme: theme ?? this.theme,
        language: language ?? this.language,
        accent: accent ?? this.accent,
        chatBackground: chatBackground ?? this.chatBackground,
        blurSensitive: blurSensitive ?? this.blurSensitive,
        blockAds: blockAds ?? this.blockAds,
      );
}

/// Token + settings only; no messages are cached on disk.
class Prefs {
  Prefs(this._p);
  final SharedPreferences _p;

  static Future<Prefs> open() async => Prefs(await SharedPreferences.getInstance());

  Settings loadSettings() => Settings(
        theme: _p.getString('theme') ?? 'system',
        language: _p.getString('language') ?? 'system',
        accent: _p.getInt('accent') ?? 0xFF19D3C5,
        chatBackground: _p.getString('chatBackground') ?? 'glow',
        blurSensitive: _p.getBool('blurSensitive') ?? true,
        blockAds: _p.getBool('blockAds') ?? true,
      );

  Future<void> saveSettings(Settings s) async {
    await _p.setString('theme', s.theme);
    await _p.setString('language', s.language);
    await _p.setInt('accent', s.accent);
    await _p.setString('chatBackground', s.chatBackground);
    await _p.setBool('blurSensitive', s.blurSensitive);
    await _p.setBool('blockAds', s.blockAds);
  }

  Session? loadSession() {
    final token = _p.getString('token');
    final id = _p.getString('userId');
    final name = _p.getString('username');
    if (token == null || id == null || name == null) return null;
    return Session(token, id, name);
  }

  Future<void> saveSession(Session s) async {
    await _p.setString('token', s.token);
    await _p.setString('userId', s.userId);
    await _p.setString('username', s.username);
  }

  Future<void> clearSession() async {
    await _p.remove('token');
    await _p.remove('userId');
    await _p.remove('username');
  }
}
