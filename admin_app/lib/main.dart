import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'models.dart';
import 'scope.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'theme.dart';

/// TeddyTales Admin — отдельное приложение для команды, только TestFlight
/// (заказчик 16.12, `docs/admin/README.md`). Игра о нём не знает.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Supabase.initialize(url: ServerConfig.url, publishableKey: ServerConfig.key);
  final catalog = await loadCatalog();
  runApp(AdminApp(
    data: SupabaseAdminData(Supabase.instance.client),
    catalog: catalog,
    home: const AuthGate(),
  ));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.data, required this.catalog, required this.home, this.theme});
  final AdminData data;
  final Catalog catalog;
  final Widget home;
  final ThemeData? theme;

  @override
  Widget build(BuildContext context) => AdminScope(
    data: data,
    catalog: catalog,
    child: MaterialApp(
      title: 'TeddyTales Admin',
      debugShowCheckedModeBanner: false,
      theme: theme ?? adminTheme(),
      home: home,
    ),
  );
}

/// Вход: есть сессия и роль сотрудника — вкладки, иначе — экран входа.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _auth = Supabase.instance.client.auth;
  StreamSubscription<AuthState>? _sub;
  String? _role;
  bool _checking = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _sub = _auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.signedOut) _check();
    });
    _check();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_auth.currentSession == null) {
      if (mounted) {
        setState(() {
          _role = null;
          _checking = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _checking = true);
    String? role;
    String? message;
    try {
      final row = await Supabase.instance.client.from('staff').select('role').maybeSingle();
      role = row?['role'] as String?;
      if (role == null) {
        await _auth.signOut();
        message = 'Этой почте доступ не выдан. Попросите администратора добавить её в «Доступы».';
      }
    } catch (e) {
      message = explain(e);
    }
    if (!mounted) return;
    setState(() {
      _role = role;
      _message = message;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(strokeWidth: 2.5)));
    }
    if (_role == null) return LoginScreen(message: _message);
    if (_role != 'admin') {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(
                'Роль «заказы»: заказов в приложении пока нет — раздел появится вместе с ними.',
                textAlign: TextAlign.center,
                style: TextStyle(color: C.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextButton(onPressed: () => _auth.signOut(), child: const Text('Выйти')),
            ]),
          ),
        ),
      );
    }
    return const HomeScreen();
  }
}
