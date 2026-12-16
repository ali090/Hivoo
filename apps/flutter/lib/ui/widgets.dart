import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Soft glow background (the app backdrop).
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      color: c.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, -1.0),
                radius: 1.2,
                colors: [c.glow1, Colors.transparent],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(1.0, 1.0),
                radius: 1.2,
                colors: [c.glow2, Colors.transparent],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Chat background chosen in Settings.
class ChatBackdrop extends StatelessWidget {
  const ChatBackdrop({super.key, required this.kind, required this.child});
  final String kind;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    List<Color>? colors;
    switch (kind) {
      case 'plain':
        return Container(color: c.bg, child: child);
      case 'aurora':
        colors = const [Color(0xFF0B3D4F), Color(0xFF2B1D5A), Color(0xFF0E6B5C)];
        break;
      case 'sunset':
        colors = const [Color(0xFF4A1D4F), Color(0xFFB4445A), Color(0xFFE79A3C)];
        break;
      case 'forest':
        colors = const [Color(0xFF06241A), Color(0xFF14513A), Color(0xFF3F8B4F)];
        break;
      case 'hive':
        colors = [c.bg, Color.alphaBlend(c.accent.withOpacity(0.18), c.bg)];
        break;
    }
    if (colors == null) return AppBackdrop(child: child);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
      child: child,
    );
  }
}

/// Frosted glass panel.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 18,
    this.strong = false,
    this.padding,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final bool strong;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: strong ? c.glassStrong : c.glass,
          shape: RoundedRectangleBorder(borderRadius: shape, side: BorderSide(color: c.border)),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
          ),
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, this.onPressed, {super.key, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: double.infinity,
      height: 50,
      decoration: BoxDecoration(
        gradient: onPressed == null ? null : c.brand,
        color: onPressed == null ? c.glassStrong : null,
        borderRadius: BorderRadius.circular(25),
        boxShadow: onPressed == null
            ? const []
            : [BoxShadow(color: c.accent2.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: c.onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        ),
        onPressed: busy ? null : onPressed,
        child: busy
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: c.onAccent),
              )
            : Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ),
    );
  }
}

/// Round avatar with the name's initial on the brand gradient (or a hue from the name).
class RoundAvatar extends StatelessWidget {
  const RoundAvatar(this.name, {super.key, this.size = 44, this.brand = false, this.emoji, this.ring = false});
  final String name;
  final double size;
  final bool brand; // use the brand gradient instead of the name's hue
  final String? emoji;
  final bool ring; // gradient ring around the avatar (selected)

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    var hash = 0;
    for (final r in name.runes) {
      hash = (hash * 31 + r) & 0x7fffffff;
    }
    final h = (hash % 360).toDouble();
    final g = brand
        ? c.brand
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              HSLColor.fromAHSL(1, h, 0.6, 0.5).toColor(),
              HSLColor.fromAHSL(1, (h + 40) % 360, 0.6, 0.36).toColor(),
            ],
          );
    final letter = name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();
    final core = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(gradient: g, shape: BoxShape.circle),
      child: emoji != null
          ? Text(emoji!, style: TextStyle(fontSize: size * 0.46))
          : Text(letter,
              style: TextStyle(
                  color: brand ? c.onAccent : Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42)),
    );
    if (!ring) return core;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(gradient: c.brand, shape: BoxShape.circle),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: c.bg, shape: BoxShape.circle),
        child: core,
      ),
    );
  }
}

class GlassField extends StatelessWidget {
  const GlassField({
    super.key,
    required this.controller,
    required this.label,
    this.obscure = false,
    this.keyboard,
    this.onSubmitted,
    this.autofocus = false,
    this.maxLength,
  });

  final TextEditingController controller;
  final String label;
  final bool obscure;
  final TextInputType? keyboard;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboard,
      autofocus: autofocus,
      maxLength: maxLength,
      onSubmitted: onSubmitted,
      style: TextStyle(color: c.text),
      cursorColor: c.accent,
      decoration: InputDecoration(
        counterText: '',
        labelText: label,
        labelStyle: TextStyle(color: c.muted),
        floatingLabelStyle: TextStyle(color: c.accent),
        filled: true,
        fillColor: c.inputBg,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
      ),
    );
  }
}

class _HexClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(w * 0.5, 0)
      ..lineTo(w, h * 0.25)
      ..lineTo(w, h * 0.75)
      ..lineTo(w * 0.5, h)
      ..lineTo(0, h * 0.75)
      ..lineTo(0, h * 0.25)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Hexagon avatar with the name's initial; the hue comes from the name.
class HexAvatar extends StatelessWidget {
  const HexAvatar(this.name, {super.key, this.size = 40});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    var hash = 0;
    for (final r in name.runes) {
      hash = (hash * 31 + r) & 0x7fffffff;
    }
    final color = HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.55, 0.45).toColor();
    return ClipPath(
      clipper: _HexClipper(),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        color: color,
        child: Text(
          name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42),
        ),
      ),
    );
  }
}

/// Single-field dialog. [submit] returns null on success or an error code.
Future<void> showInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  required String confirm,
  required Future<String?> Function(String) submit,
  String? hint,
  int maxLength = 40,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _InputDialog(
      title: title,
      label: label,
      confirm: confirm,
      submit: submit,
      hint: hint,
      maxLength: maxLength,
    ),
  );
}

class _InputDialog extends StatefulWidget {
  const _InputDialog({
    required this.title,
    required this.label,
    required this.confirm,
    required this.submit,
    this.hint,
    required this.maxLength,
  });

  final String title;
  final String label;
  final String confirm;
  final Future<String?> Function(String) submit;
  final String? hint;
  final int maxLength;

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_text.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.submit(_text.text);
    if (!mounted) return;
    if (result == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return AlertDialog(
      backgroundColor: c.dark ? c.bg : Colors.white,
      title: Text(widget.title, style: TextStyle(color: c.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassField(
            controller: _text,
            label: widget.label,
            autofocus: true,
            maxLength: widget.maxLength,
            onSubmitted: (_) => _go(),
          ),
          if (widget.hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(widget.hint!, style: TextStyle(color: c.muted)),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(s.error(_error!), style: TextStyle(color: c.danger)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(s.t('cancel'), style: TextStyle(color: c.muted)),
        ),
        TextButton(
          onPressed: _busy ? null : _go,
          child: Text(widget.confirm, style: TextStyle(color: c.accent)),
        ),
      ],
    );
  }
}

/// Confirmation dialog; true when confirmed.
Future<bool> confirmDialog(BuildContext context, {required String title, required String body, required String action}) async {
  final c = context.c;
  final s = context.s;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.dark ? c.bg : Colors.white,
      title: Text(title, style: TextStyle(color: c.text)),
      content: Text(body, style: TextStyle(color: c.muted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(s.t('cancel'), style: TextStyle(color: c.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(action, style: TextStyle(color: c.danger)),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showCode(BuildContext context, String code) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(context.s.error(code))));
}

/// Network image that also works on the web when the host sends no CORS headers
/// (falls back to a plain <img> element there).
Widget netImage(String url, {BoxFit fit = BoxFit.cover}) => Image.network(
      url,
      fit: fit,
      webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );


/// Pulsing grey block shown while content loads (instead of a spinner).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8});
  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final base = c.dark ? Colors.white : Colors.black;
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base.withOpacity(0.05 + 0.08 * _a.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Placeholder rows that look like the channel list.
class ChannelListSkeleton extends StatelessWidget {
  const ChannelListSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        children: [
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Glass(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Skeleton(width: 40, height: 40, radius: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Skeleton(width: 90.0 + (i % 3) * 30, height: 14),
                          const SizedBox(height: 8),
                          const Skeleton(height: 11),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
}

/// Placeholder bubbles while a chat connects.
class ChatSkeleton extends StatelessWidget {
  const ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (var i = 0; i < 5; i++)
              Align(
                alignment: i.isEven ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Skeleton(width: 120.0 + (i * 37) % 130, height: 38, radius: 18),
                ),
              ),
          ],
        ),
      );
}

/// Full-screen image/GIF viewer with pinch-to-zoom. Tap anywhere to close.
void showImageViewer(BuildContext context, String url) {
  Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black87,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, a, _) => FadeTransition(
      opacity: a,
      child: GestureDetector(
        onTap: () => Navigator.of(ctx).pop(),
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(child: netImage(url, fit: BoxFit.contain)),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ));
}
