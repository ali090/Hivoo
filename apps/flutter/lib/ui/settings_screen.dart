import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/native.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final st = controller.settings;

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
          child: Text(title, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
        );

    Widget choice(String label, List<(String, String)> options, String value, ValueChanged<String> onPick) {
      return Glass(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final o in options)
                  ChoiceChip(
                    label: Text(o.$2),
                    selected: value == o.$1,
                    selectedColor: c.accent,
                    backgroundColor: c.glass,
                    showCheckmark: false,
                    side: BorderSide(color: c.border),
                    labelStyle: TextStyle(color: value == o.$1 ? c.onAccent : c.text),
                    onSelected: (_) => onPick(o.$1),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    Widget toggle(String label, String hint, bool value, ValueChanged<bool> onChanged) {
      return Glass(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
          subtitle: Text(hint, style: TextStyle(color: c.muted, fontSize: 12)),
          value: value,
          activeColor: c.accent,
          onChanged: onChanged,
        ),
      );
    }

    return AppBackdrop(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: controller.back,
                  icon: Icon(Icons.arrow_back, color: c.text),
                  tooltip: s.t('back'),
                ),
                Text(s.t('settings'), style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700)),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: Column(
                        children: [
                          RoundAvatar(controller.session?.username ?? 'H', size: 84, brand: true),
                          const SizedBox(height: 8),
                          Text(controller.session?.username ?? '',
                              style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                  section(s.t('appearance')),
                  Glass(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('modeLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (final m in [
                              ('system', Icons.brightness_auto, s.t('themeSystem')),
                              ('dark', Icons.dark_mode, s.t('themeDark')),
                              ('light', Icons.light_mode, s.t('themeLight')),
                              ('amoled', Icons.contrast, s.t('modeAmoled')),
                            ])
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => controller.updateSettings(m.$1 == 'amoled'
                                      ? st.copyWith(theme: 'dark', amoled: true)
                                      : st.copyWith(theme: m.$1, amoled: false)),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    decoration: BoxDecoration(
                                      gradient: (st.amoled ? 'amoled' : st.theme) == m.$1 ? c.brand : null,
                                      color: (st.amoled ? 'amoled' : st.theme) == m.$1 ? null : c.glassStrong,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(m.$2,
                                            size: 22,
                                            color: (st.amoled ? 'amoled' : st.theme) == m.$1 ? c.onAccent : c.text),
                                        const SizedBox(height: 4),
                                        Text(m.$3,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: (st.amoled ? 'amoled' : st.theme) == m.$1
                                                    ? c.onAccent
                                                    : c.text)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  choice(
                    s.t('languageLabel'),
                    [('system', s.t('languageSystem')), ('ar', 'العربية'), ('en', 'English')],
                    st.language,
                    (v) => controller.updateSettings(st.copyWith(language: v)),
                  ),
                  const SizedBox(height: 8),
                  Glass(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('brandColorsLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final g in gradientPresets)
                              GestureDetector(
                                onTap: () => controller.updateSettings(st.copyWith(accent: g.$1, accent2: g.$2)),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [Color(g.$1), Color(g.$2)],
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: st.accent == g.$1 && st.accent2 == g.$2 ? c.text : Colors.transparent,
                                      width: 3,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(s.t('bgToneLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final tn in bgTones)
                              GestureDetector(
                                onTap: () => controller.updateSettings(st.copyWith(bgTone: tn.id)),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: c.dark ? tn.surface : tn.light,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: st.bgTone == tn.id ? c.accent : c.border,
                                      width: st.bgTone == tn.id ? 3 : 1,
                                    ),
                                  ),
                                  child: Center(
                                    child: Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                          color: c.dark ? tn.dark : Colors.white, shape: BoxShape.circle),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  choice(
                    s.t('chatBackgroundLabel'),
                    [
                      ('glow', s.t('bgGlow')),
                      ('plain', s.t('bgPlain')),
                      ('hive', s.t('bgHive')),
                      ('aurora', s.t('bgAurora')),
                      ('sunset', s.t('bgSunset')),
                      ('forest', s.t('bgForest')),
                    ],
                    st.chatBackground,
                    (v) => controller.updateSettings(st.copyWith(chatBackground: v)),
                  ),
                  section(s.t('chatSection')),
                  Glass(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('fontSizeLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        Slider(
                          value: st.fontScale,
                          min: 0.85,
                          max: 1.35,
                          divisions: 10,
                          activeColor: c.accent,
                          label: '${(st.fontScale * 100).round()}%',
                          onChanged: (v) => controller.updateSettings(st.copyWith(fontScale: v)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Glass(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('bubbleColorLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            GestureDetector(
                              onTap: () => controller.updateSettings(st.copyWith(bubbleColor: 0)),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: st.bubbleColor == 0 ? c.text : c.border, width: 3),
                                ),
                                child: Icon(Icons.auto_awesome, size: 18, color: c.muted),
                              ),
                            ),
                            for (final color in accentPresets)
                              GestureDetector(
                                onTap: () => controller.updateSettings(st.copyWith(bubbleColor: color)),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: Color(color),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: st.bubbleColor == color ? c.text : Colors.transparent,
                                      width: 3,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  choice(
                    s.t('bubbleShapeLabel'),
                    [('round', s.t('shapeRound')), ('soft', s.t('shapeSoft')), ('square', s.t('shapeSquare'))],
                    st.bubbleShape,
                    (v) => controller.updateSettings(st.copyWith(bubbleShape: v)),
                  ),
                  if (Native.supported) ...[
                    section(s.t('notifyLabel')),
                    toggle(s.t('notifyLabel'), s.t('notifyHint'), st.notify,
                        (v) => controller.updateSettings(st.copyWith(notify: v))),
                    if (st.notify) ...[
                      const SizedBox(height: 8),
                      Glass(
                        onTap: Native.requestBatteryExemption,
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(Icons.battery_charging_full, color: c.accent),
                            const SizedBox(width: 10),
                            Expanded(child: Text(s.t('batteryFree'), style: TextStyle(color: c.text))),
                          ],
                        ),
                      ),
                    ],
                  ],
                  section(s.t('linkPreviewsLabel')),
                  toggle(s.t('blurSensitiveLabel'), s.t('blurSensitiveHint'), st.blurSensitive,
                      (v) => controller.updateSettings(st.copyWith(blurSensitive: v))),
                  const SizedBox(height: 8),
                  toggle(s.t('blockAdsLabel'), s.t('blockAdsHint'), st.blockAds,
                      (v) => controller.updateSettings(st.copyWith(blockAds: v))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
