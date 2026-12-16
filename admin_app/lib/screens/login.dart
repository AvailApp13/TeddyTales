import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

/// Вход по почте и паролю. Доступ — у почт из «Доступов» (`staff_invites`):
/// при создании доступа сервер сам выдаёт роль.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.message});
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _note;
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    if (widget.message != null) {
      _note = widget.message;
      _bad = true;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go({required bool create}) async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _note = 'Введите почту и пароль не короче 6 знаков.';
        _bad = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _note = create ? 'Создаю доступ…' : 'Вхожу…';
      _bad = false;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (create) {
        final r = await auth.signUp(email: email, password: password);
        if (r.session == null) {
          setState(() {
            _note = 'Доступ создан. Подтвердите почту по письму, затем нажмите «Войти».';
            _bad = false;
          });
        }
      } else {
        await auth.signInWithPassword(email: email, password: password);
      }
    } catch (e) {
      setState(() {
        _note = explain(e);
        _bad = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF2C3A52)),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset('assets/avatars/av_boy.png', fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 18),
              const Text('TeddyTales Admin',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('Вход для команды. Почта должна быть в «Доступах».',
                  textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
              const SizedBox(height: 26),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'Почта'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: true,
                onSubmitted: (_) => _go(create: false),
                decoration: const InputDecoration(hintText: 'Пароль'),
              ),
              const SizedBox(height: 16),
              BigButton('Войти', primary: true, onTap: _busy ? null : () => _go(create: false)),
              const SizedBox(height: 10),
              BigButton('Создать доступ', onTap: _busy ? null : () => _go(create: true)),
              if (_note != null) ...[
                const SizedBox(height: 16),
                Text(_note!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _bad ? C.red : C.green, height: 1.4)),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}
