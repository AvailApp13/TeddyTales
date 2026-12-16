import 'dart:async';

import 'package:flutter/material.dart';

import '../scope.dart';
import '../theme.dart';
import 'dashboard.dart';
import 'errors.dart';
import 'goods.dart';
import 'more.dart';
import 'players.dart';

/// Вкладки внизу: Дашборд · Игроки · Товары · Ошибки · Ещё (макет 16.12).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialTab = 1, this.pollBadge = true});
  final int initialTab;
  final bool pollBadge;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _tab = widget.initialTab;
  int _newErrors = 0;
  Timer? _badge;

  @override
  void initState() {
    super.initState();
    if (widget.pollBadge) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pollBadge());
      _badge = Timer.periodic(const Duration(seconds: 60), (_) => _pollBadge());
    }
  }

  @override
  void dispose() {
    _badge?.cancel();
    super.dispose();
  }

  Future<void> _pollBadge() async {
    try {
      final page = await AdminScope.of(context).data.errors();
      if (mounted) setState(() => _newErrors = page.newCount);
    } catch (_) {
      // Значок — подсказка; без сети просто остаётся прежним.
    }
  }

  static const _tabs = [
    (Icons.space_dashboard_outlined, 'Дашборд'),
    (Icons.people_alt_outlined, 'Игроки'),
    (Icons.shopping_bag_outlined, 'Товары'),
    (Icons.warning_amber_rounded, 'Ошибки'),
    (Icons.more_horiz, 'Ещё'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: IndexedStack(index: _tab, children: [
        const DashboardScreen(),
        const PlayersScreen(),
        const GoodsScreen(),
        ErrorsScreen(
          active: _tab == 3,
          onNewCount: (n) {
            if (n != _newErrors) setState(() => _newErrors = n);
          },
        ),
        const MoreScreen(),
      ]),
    ),
    bottomNavigationBar: Container(
      decoration: const BoxDecoration(
        color: C.tabBar,
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(children: [
            for (var i = 0; i < _tabs.length; i++)
              Expanded(
                child: _TabButton(
                  icon: _tabs[i].$1,
                  label: _tabs[i].$2,
                  on: _tab == i,
                  badge: i == 3 && _newErrors > 0 ? _newErrors : null,
                  onTap: () => setState(() => _tab = i),
                ),
              ),
          ]),
        ),
      ),
    ),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.icon, required this.label, required this.on, required this.onTap, this.badge});
  final IconData icon;
  final String label;
  final bool on;
  final int? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Stack(clipBehavior: Clip.none, children: [
        Container(
          width: 54,
          height: 30,
          decoration: BoxDecoration(
            gradient: on ? C.gradient : null,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, size: 22, color: on ? Colors.white : C.muted),
        ),
        if (badge != null)
          Positioned(
            right: 2,
            top: -5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(9)),
              child: Text('$badge',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Text(label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          style: TextStyle(
            fontSize: 11,
            color: on ? C.text : C.muted,
            fontWeight: on ? FontWeight.w700 : FontWeight.w400,
          )),
    ]),
  );
}
