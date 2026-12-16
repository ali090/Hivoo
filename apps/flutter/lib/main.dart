import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/controller.dart';
import 'core/prefs.dart';
import 'core/strings.dart';
import 'ui/auth_screen.dart';
import 'ui/chat_screen.dart';
import 'ui/home_screen.dart';
import 'ui/members_screen.dart';
import 'ui/player_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await Prefs.open();
  runApp(HivvoApp(controller: AppController(prefs)));
}

/// `/join/CODE` in the page address (web) -> invite code.
String? _inviteFromUrl() {
  if (!kIsWeb) return null;
  final segments = Uri.base.pathSegments;
  if (segments.length >= 2 && segments[0] == 'join') return segments[1];
  return null;
}

class HivvoApp extends StatefulWidget {
  const HivvoApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<HivvoApp> createState() => _HivvoAppState();
}

class _HivvoAppState extends State<HivvoApp> {
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _errors;

  @override
  void initState() {
    super.initState();
    _errors = widget.controller.errors.listen((code) {
      final s = _currentStrings();
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.error(code))));
    });
    widget.controller.init(initialInvite: _inviteFromUrl());
  }

  @override
  void dispose() {
    _errors?.cancel();
    super.dispose();
  }

  bool _arabic(Settings st) {
    switch (st.language) {
      case 'ar':
        return true;
      case 'en':
        return false;
      default:
        return WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar';
    }
  }

  Strings _currentStrings() => _arabic(widget.controller.settings) ? stringsAr : stringsEn;

  ThemeData _theme(Brightness b, Settings st) {
    final accent = Color(st.accent);
    final colors = HivvoColors.build(b == Brightness.dark, accent,
        accent2: Color(st.accent2), tone: st.bgTone, amoled: st.amoled);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
        primary: colors.accent,
        onPrimary: colors.onAccent,
        surface: colors.bg,
        onSurface: colors.text,
        error: colors.danger,
      ),
      scaffoldBackgroundColor: colors.bg,
      fontFamily: 'IBMPlexSansArabic',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final st = widget.controller.settings;
        final accent = Color(st.accent);
        final arabic = _arabic(st);
        return MaterialApp(
          title: 'Hivvo',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: _messenger,
          themeMode: (st.theme == 'dark' || st.amoled)
              ? ThemeMode.dark
              : st.theme == 'light'
                  ? ThemeMode.light
                  : ThemeMode.system,
          theme: _theme(Brightness.light, st),
          darkTheme: _theme(Brightness.dark, st),
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            final mq = MediaQuery.of(context);
            final system = mq.textScaler.scale(100) / 100;
            return HivvoScope(
              colors: HivvoColors.build(dark, accent,
                  accent2: Color(st.accent2), tone: st.bgTone, amoled: st.amoled),
              strings: arabic ? stringsAr : stringsEn,
              settings: st,
              child: MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(system * st.fontScale)),
                child: Directionality(
                  textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
          home: _Root(controller: widget.controller),
        );
      },
    );
  }
}

class _Root extends StatelessWidget {
  const _Root({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget body;
    switch (controller.auth) {
      case AuthState.loading:
        body = AppBackdrop(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const HexAvatar('H', size: 96),
                const SizedBox(height: 14),
                Text('Hivvo',
                    style: TextStyle(color: c.text, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 1)),
              ],
            ),
          ),
        );
        break;
      case AuthState.loggedOut:
        body = AuthScreen(controller: controller);
        break;
      case AuthState.loggedIn:
        switch (controller.screen) {
          case AppScreen.home:
            body = HomeScreen(controller: controller);
            break;
          case AppScreen.chat:
            final channel = controller.openChannelInfo;
            body = channel == null
                ? HomeScreen(controller: controller)
                : ChatScreen(controller: controller, channel: channel);
            break;
          case AppScreen.members:
            body = MembersScreen(controller: controller);
            break;
          case AppScreen.settings:
            body = SettingsScreen(controller: controller);
            break;
          case AppScreen.player:
            body = PlayerScreen(controller: controller);
            break;
        }
        break;
    }
    final key = 'root';
    final atRoot = controller.auth != AuthState.loggedIn || controller.screen == AppScreen.home;
    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.back();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(key: ValueKey('$key-${controller.screen}-${controller.auth}'), child: body),
        ),
      ),
    );
  }
}
