import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the small Kotlin layer (Android only; every call is a no-op elsewhere):
/// invite links, picture-in-picture, ad-block host list.
class Native {
  static const MethodChannel _channel = MethodChannel('hivvo/native');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Called with the invite code when a `/join/CODE` or `hivvo://join/CODE` link opens the app.
  static void Function(String code)? onInvite;

  /// Called with text shared to Hivvo from another app (Share menu).
  static void Function(String text)? onShare;

  /// Called when the activity enters/leaves picture-in-picture.
  static void Function(bool inPip)? onPip;

  static void init() {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'invite':
          final code = call.arguments as String?;
          if (code != null) onInvite?.call(code);
          break;
        case 'share':
          final text = call.arguments as String?;
          if (text != null) onShare?.call(text);
          break;
        case 'pip':
          onPip?.call(call.arguments == true);
          break;
      }
      return null;
    });
  }

  /// Link that launched the app (cold start), if any.
  static Future<String?> initialInvite() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('initialInvite');
    } catch (_) {
      return null;
    }
  }

  /// Text shared to the app that launched it (cold start), if any.
  static Future<String?> initialShare() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('initialShare');
    } catch (_) {
      return null;
    }
  }

  /// Tell Kotlin whether a video is on screen, so leaving the app starts picture-in-picture.
  static Future<void> setPlayerActive(bool active) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('setPlayerActive', active);
    } catch (_) {}
  }

  static Future<void> enterPip() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('enterPip');
    } catch (_) {}
  }

  /// All saved key/value pairs (Android SharedPreferences, kept in Kotlin so no plugin is needed).
  static Future<Map<String, String>> prefsAll() async {
    if (!supported) return {};
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('prefsAll');
      return {for (final e in (raw ?? const {}).entries) e.key.toString(): e.value.toString()};
    } catch (_) {
      return {};
    }
  }

  static Future<void> prefsPut(String key, String? value) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('prefsPut', {'key': key, 'value': value});
    } catch (_) {}
  }

  static Future<void> openUrl(String url) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('openUrl', url);
    } catch (_) {}
  }

  /// Opens the full-screen native player (its own Android screen) for a video file or a page.
  static Future<void> openPlayer(String url, bool isFile, bool blockAds) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('openPlayer', {'url': url, 'isFile': isFile, 'blockAds': blockAds});
    } catch (_) {}
  }

  /// Starts the background service that polls for new messages and shows notifications.
  static Future<void> startNotifier() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('startNotifier');
    } catch (_) {}
  }

  static Future<void> stopNotifier() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('stopNotifier');
    } catch (_) {}
  }

  /// Opens the system dialog that lets Hivvo run without battery restrictions.
  static Future<void> requestBatteryExemption() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('requestBatteryExemption');
    } catch (_) {}
  }

  /// Start the weekly ad-host list refresh on the Kotlin side.
  static Future<void> refreshBlocklist() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('refreshBlocklist');
    } catch (_) {}
  }
}
