import 'package:flutter/material.dart';

import '../core/controller.dart';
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
                  section(s.t('appearance')),
                  choice(
                    s.t('themeLabel'),
                    [('system', s.t('themeSystem')), ('dark', s.t('themeDark')), ('light', s.t('themeLight'))],
                    st.theme,
                    (v) => controller.updateSettings(st.copyWith(theme: v)),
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
                        Text(s.t('accentLabel'), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final color in accentPresets)
                              GestureDetector(
                                onTap: () => controller.updateSettings(st.copyWith(accent: color)),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: Color(color),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: st.accent == color ? c.text : Colors.transparent,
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
                  const SizedBox(height: 8),
                  toggle(s.t('amoledLabel'), s.t('amoledHint'), st.amoled,
                      (v) => controller.updateSettings(st.copyWith(amoled: v))),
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
