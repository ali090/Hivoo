import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'theme.dart';

/// QR code for an invite link. Always black on white so every scanner reads it.
Future<void> showQrDialog(BuildContext context, String link) {
  final c = context.c;
  final s = context.s;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.dark ? c.bg : Colors.white,
      title: Text(s.t('qrTitle'), style: TextStyle(color: c.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: QrImageView(
              data: link,
              version: QrVersions.auto,
              size: 220,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(s.t('qrHint'), style: TextStyle(color: c.muted)),
          const SizedBox(height: 6),
          SelectableText(link, style: TextStyle(color: c.accent)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: link)),
          child: Text(s.t('copyLink'), style: TextStyle(color: c.accent)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(s.t('cancel'), style: TextStyle(color: c.muted)),
        ),
      ],
    ),
  );
}
