import 'package:flutter/material.dart';

import '../core/controller.dart';
import 'theme.dart';
import 'widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final c = widget.controller;
    final error = _register
        ? await c.register(_email.text, _username.text, _password.text)
        : await c.login(_email.text, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return AppBackdrop(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const RoundAvatar('H', size: 96, brand: true),
                  const SizedBox(height: 12),
                  Text('Hivvo', style: TextStyle(color: c.text, fontSize: 32, fontWeight: FontWeight.w800)),
                  Text(s.t('tagline'), style: TextStyle(color: c.muted)),
                  const SizedBox(height: 20),
                  Glass(
                    radius: 24,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        GlassField(controller: _email, label: s.t('email'), keyboard: TextInputType.emailAddress),
                        const SizedBox(height: 10),
                        if (_register) ...[
                          GlassField(controller: _username, label: s.t('username')),
                          const SizedBox(height: 10),
                        ],
                        GlassField(
                          controller: _password,
                          label: s.t('password'),
                          obscure: true,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(s.error(_error!), style: TextStyle(color: c.danger)),
                          ),
                        const SizedBox(height: 14),
                        PrimaryButton(_register ? s.t('register') : s.t('login'), _submit, busy: _busy),
                        TextButton(
                          onPressed: () => setState(() {
                            _register = !_register;
                            _error = null;
                          }),
                          child: Text(
                            _register ? s.t('haveAccount') : s.t('noAccount'),
                            style: TextStyle(color: c.accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
