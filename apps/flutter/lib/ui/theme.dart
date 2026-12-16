import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../core/strings.dart';

/// Glass-style palette (same values as the Android and web clients).
class HivvoColors {
  final bool dark;
  final Color accent;
  final Color onAccent;
  final Color bg;
  final Color glow1;
  final Color glow2;
  final Color glass;
  final Color glassStrong;
  final Color border;
  final Color text;
  final Color muted;
  final Color bubbleOther;
  final Color inputBg;
  final Color danger;

  const HivvoColors({
    required this.dark,
    required this.accent,
    required this.onAccent,
    required this.bg,
    required this.glow1,
    required this.glow2,
    required this.glass,
    required this.glassStrong,
    required this.border,
    required this.text,
    required this.muted,
    required this.bubbleOther,
    required this.inputBg,
    required this.danger,
  });

  factory HivvoColors.build(bool dark, Color accent, {bool amoled = false}) {
    final onAccent = accent.computeLuminance() > 0.38 ? const Color(0xFF05201E) : Colors.white;
    if (dark) {
      const text = Color(0xFFE8FBF9);
      return HivvoColors(
        dark: true,
        accent: accent,
        onAccent: onAccent,
        bg: amoled ? const Color(0xFF000000) : const Color(0xFF04100F),
        glow1: accent.withOpacity(amoled ? 0.12 : 0.28),
        glow2: const Color(0xFF0A788C).withOpacity(amoled ? 0.08 : 0.22),
        glass: Colors.white.withOpacity(0.06),
        glassStrong: Colors.white.withOpacity(0.11),
        border: Colors.white.withOpacity(0.13),
        text: text,
        muted: text.withOpacity(0.62),
        bubbleOther: Colors.white.withOpacity(0.09),
        inputBg: Colors.black.withOpacity(0.28),
        danger: const Color(0xFFFF6B7A),
      );
    }
    const text = Color(0xFF0B1F1E);
    return HivvoColors(
      dark: false,
      accent: accent,
      onAccent: onAccent,
      bg: const Color(0xFFF4F8F8),
      glow1: accent.withOpacity(0.16),
      glow2: const Color(0xFF78C8FF).withOpacity(0.12),
      glass: Colors.white.withOpacity(0.85),
      glassStrong: const Color(0xFFE6EEEE),
      border: const Color(0xFF04100F).withOpacity(0.09),
      text: text,
      muted: text.withOpacity(0.60),
      bubbleOther: Colors.white,
      inputBg: Colors.white,
      danger: const Color(0xFFD62839),
    );
  }
}

const accentPresets = <int>[
  0xFF19D3C5, // turquoise (default)
  0xFFF2B01E, // honey
  0xFF8B7CFF, // violet
  0xFFFF5D8F, // rose
  0xFF3DA9FF, // sky
  0xFF8BD450, // lime
];

/// Colors + strings + direction for the current settings, available to every widget.
class HivvoScope extends InheritedWidget {
  const HivvoScope({
    super.key,
    required this.colors,
    required this.strings,
    required this.settings,
    required super.child,
  });

  final HivvoColors colors;
  final Strings strings;
  final Settings settings;

  static HivvoScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HivvoScope>()!;

  @override
  bool updateShouldNotify(HivvoScope old) =>
      old.colors != colors || old.strings != strings || old.settings != settings;
}

extension HivvoContext on BuildContext {
  HivvoColors get c => HivvoScope.of(this).colors;
  Strings get s => HivvoScope.of(this).strings;
  Settings get settings => HivvoScope.of(this).settings;
}
