import 'package:flutter/material.dart';

import '../core/prefs.dart';
import '../core/strings.dart';

/// Background tones the user can pick (dark base, light base, glow tint).
class BgTone {
  final String id;
  final Color dark;
  final Color light;
  final Color surface; // dark-mode card / bubble base
  const BgTone(this.id, this.dark, this.light, this.surface);
}

const bgTones = <BgTone>[
  BgTone('navy', Color(0xFF0B1220), Color(0xFFF3F6FC), Color(0xFF1A2740)),
  BgTone('teal', Color(0xFF04100F), Color(0xFFF2F8F7), Color(0xFF12302D)),
  BgTone('plum', Color(0xFF140B1E), Color(0xFFF8F3FB), Color(0xFF2A1B3D)),
  BgTone('forest', Color(0xFF07140D), Color(0xFFF2F8F3), Color(0xFF16301F)),
  BgTone('graphite', Color(0xFF101114), Color(0xFFF4F4F5), Color(0xFF23252B)),
];

BgTone bgToneById(String id) => bgTones.firstWhere((t) => t.id == id, orElse: () => bgTones.first);

/// Palette (dark / light / AMOLED) built from the user's accent gradient and background tone.
class HivvoColors {
  final bool dark;
  final Color accent;
  final Color accent2;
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
  final Color surface;

  const HivvoColors({
    required this.dark,
    required this.accent,
    required this.accent2,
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
    required this.surface,
  });

  LinearGradient get brand => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent, accent2],
      );

  factory HivvoColors.build(bool dark, Color accent,
      {Color? accent2, String tone = 'navy', bool amoled = false}) {
    final a2 = accent2 ?? const Color(0xFF3B82F6);
    final mid = Color.lerp(accent, a2, 0.5)!;
    final onAccent = mid.computeLuminance() > 0.34 ? const Color(0xFF06182A) : Colors.white;
    final t = bgToneById(tone);
    if (dark) {
      const text = Color(0xFFEAF1FF);
      final bg = amoled ? const Color(0xFF000000) : t.dark;
      final surface = amoled ? const Color(0xFF16181C) : t.surface;
      return HivvoColors(
        dark: true,
        accent: accent,
        accent2: a2,
        onAccent: onAccent,
        bg: bg,
        glow1: accent.withOpacity(amoled ? 0.10 : 0.26),
        glow2: a2.withOpacity(amoled ? 0.07 : 0.20),
        glass: Colors.white.withOpacity(0.06),
        glassStrong: Colors.white.withOpacity(0.11),
        border: Colors.white.withOpacity(0.12),
        text: text,
        muted: const Color(0xFFA9B8D4),
        bubbleOther: surface,
        inputBg: amoled ? const Color(0xFF111316) : Color.alphaBlend(Colors.white.withOpacity(0.06), bg),
        danger: const Color(0xFFFF6B7A),
        surface: surface,
      );
    }
    const text = Color(0xFF111A2E);
    return HivvoColors(
      dark: false,
      accent: accent,
      accent2: a2,
      onAccent: onAccent,
      bg: t.light,
      glow1: accent.withOpacity(0.16),
      glow2: a2.withOpacity(0.12),
      glass: Colors.white.withOpacity(0.85),
      glassStrong: const Color(0xFFE6ECF4),
      border: const Color(0xFF0B1220).withOpacity(0.09),
      text: text,
      muted: const Color(0xFF55627D),
      bubbleOther: Colors.white,
      inputBg: Colors.white,
      danger: const Color(0xFFD62839),
      surface: Colors.white,
    );
  }
}

/// Gradient pairs offered in Settings (first = accent, second = accent2).
const gradientPresets = <(int, int)>[
  (0xFF2DD4BF, 0xFF3B82F6), // teal -> blue (default)
  (0xFFF59E0B, 0xFFEF4444), // amber -> red
  (0xFFA78BFA, 0xFFEC4899), // violet -> pink
  (0xFF38BDF8, 0xFF6366F1), // sky -> indigo
  (0xFFA3E635, 0xFF14B8A6), // lime -> teal
  (0xFFFB7185, 0xFFF97316), // rose -> orange
];

const accentPresets = <int>[
  0xFF2DD4BF, // teal
  0xFFF59E0B, // amber
  0xFFA78BFA, // violet
  0xFF38BDF8, // sky
  0xFFA3E635, // lime
  0xFFFB7185, // rose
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
