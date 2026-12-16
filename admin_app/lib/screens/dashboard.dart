import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// Дашборд — `admin_overview` (миграция 0046).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _zones = [('Asia/Shanghai', 'Пекин · UTC+8'), ('Europe/Moscow', 'Москва · UTC+3')];
  static const _periods = [7, 30, 90];

  int _zone = 0;
  int _days = 30;
  Overview? _data;
  String? _error;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null && !_loading) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await AdminScope.of(context).data.overview(tz: _zones[_zone].$1, days: _days);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final catalog = AdminScope.of(context).catalog;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const ScreenTitle('Дашборд'),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 14, 4),
          child: Row(children: [
            Pill('🕘 ${_zones[_zone].$2} ▾', onTap: () {
              setState(() => _zone = (_zone + 1) % _zones.length);
              _load();
            }),
            Pill('$_days дн ▾', onTap: () {
              setState(() => _days = _periods[(_periods.indexOf(_days) + 1) % _periods.length]);
              _load();
            }),
          ]),
        ),
        if (d == null && _error != null) StateView.error(_error, retry: _load),
        if (d == null && _error == null) const StateView.loading(),
        if (d != null) ...[
          TileRow([
            NumTile('${d.players}', 'игроков'),
            NumTile('+${d.new24}', 'за 24 часа'),
            NumTile('${d.online}', 'в игре сейчас', color: C.green),
            NumTile(d.d1 == null ? '—' : '${d.d1}%', 'вернулись на 2-й день'),
          ]),
          const SizedBox(height: 4),
          Section('Новые и активные за день', [
            SizedBox(height: 130, child: DayChart(d.series)),
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 6),
              child: Row(children: [
                _Legend(C.blue, 'активные'),
                SizedBox(width: 14),
                _Legend(C.pink, 'новые'),
              ]),
            ),
          ]),
          Section('Мишки', [
            _SplitBar([
              ('👦 Мальчики ${d.skins['boy'] ?? 0}', d.skins['boy'] ?? 0, const Color(0xFF2D5D93)),
              ('👧 Девочки ${d.skins['girl'] ?? 0}', d.skins['girl'] ?? 0, const Color(0xFF8A3557)),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6),
              child: Row(children: [
                for (final s in stageOrder)
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(children: [
                        Text(stageIcon(s), style: const TextStyle(fontSize: 20)),
                        Text('${d.stages[s] ?? 0}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        Text(stageShort(s), style: const TextStyle(fontSize: 11, color: C.muted)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
          Section('Страны', [
            if (d.countries.isEmpty) const Text('Пока нет данных', style: TextStyle(color: C.muted)),
            for (final c in d.countries)
              _HBar(
                '${c.code == '??' ? '🌐' : flagOf(c.code)} ${countryName(c.code, c.english)}',
                c.n,
                d.countries.map((e) => e.n).fold(1, math.max),
              ),
            const SizedBox(height: 6),
          ]),
          Section('Вход и устройства', [
            _SplitBar([
              for (final p in const ['apple', 'google', 'email', 'guest'])
                if ((d.providers[p] ?? 0) > 0)
                  ('${providerShort(p)} ${_pct(d.providers[p]!, d.providers)}', d.providers[p]!, _providerColor(p)),
            ]),
            const SizedBox(height: 6),
            _SplitBar([
              if ((d.os['ios'] ?? 0) > 0) ('📱 iPhone ${_pct(d.os['ios']!, d.os)}', d.os['ios']!, const Color(0xFF3A3B44)),
              if ((d.os['android'] ?? 0) > 0)
                ('🤖 Android ${_pct(d.os['android']!, d.os)}', d.os['android']!, const Color(0xFF2E5A3C)),
              if ((d.os['?'] ?? 0) > 0) ('ещё не прислали ${d.os['?']}', d.os['?']!, C.card2),
            ]),
            const SizedBox(height: 8),
          ]),
          Section('Покупки за 7 дней', [
            KeyValue('За монеты', '${d.bought7}'),
            KeyValue('За деньги', '${d.paid7}'),
            if (d.topItems.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 6, bottom: 2),
                child: Text('Чаще всего покупают', style: TextStyle(color: C.muted, fontSize: 12.5)),
              ),
            for (final t in d.topItems) KeyValue(catalog.titleOf(t.key), '${t.value}'),
          ]),
        ],
      ]),
    );
  }

  static String _pct(int n, Map<String, int> all) {
    final total = all.values.fold(0, (a, b) => a + b);
    return total == 0 ? '' : '${(100 * n / total).round()}%';
  }

  static Color _providerColor(String p) => switch (p) {
    'apple' => const Color(0xFF3A3B44),
    'google' => const Color(0xFF2D5D93),
    'email' => const Color(0xFF6B4B1C),
    _ => const Color(0xFF4B2C3A),
  };
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(fontSize: 12, color: C.muted)),
  ]);
}

/// Полоса долей: «Мальчики 74 | Девочки 54».
class _SplitBar extends StatelessWidget {
  const _SplitBar(this.parts);
  final List<(String, int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.$2 > 0).toList();
    if (shown.isEmpty) return const Text('Пока нет данных', style: TextStyle(color: C.muted));
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 24,
        child: Row(children: [
          for (final p in shown)
            Expanded(
              flex: math.max(1, p.$2),
              child: Container(
                color: p.$3,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 7),
                child: Text(p.$1,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _HBar extends StatelessWidget {
  const _HBar(this.label, this.n, this.max);
  final String label;
  final int n, max;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Expanded(flex: 5, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
      const SizedBox(width: 6),
      Expanded(
        flex: 6,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: max == 0 ? 0 : n / max,
            minHeight: 9,
            backgroundColor: C.card2,
            color: C.blue,
          ),
        ),
      ),
      SizedBox(
        width: 40,
        child: Text('$n',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 13, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
      ),
    ]),
  );
}

/// Столбики по дням: активные (голубые) и новые (розовые) в одном масштабе.
class DayChart extends StatelessWidget {
  const DayChart(this.points, {super.key});
  final List<DayPoint> points;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ChartPainter(points), size: Size.infinite);
}

/// Округление шкалы вверх до «красивого» числа: 1, 2, 5 × 10ⁿ, делённого на 2.
int niceMax(int v) {
  if (v <= 2) return 2;
  final p = math.pow(10, (math.log(v) / math.ln10).floor()).toInt();
  for (final m in [1, 2, 4, 5, 10]) {
    if (m * p >= v && (m * p) % 2 == 0) return m * p;
  }
  return 10 * p;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.points);
  final List<DayPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, bottom = 18.0, top = 6.0;
    final h = size.height - bottom - top;
    final w = size.width - left;
    final maxV = niceMax(points.fold(0, (m, p) => math.max(m, math.max(p.active, p.newPlayers))));
    final grid = Paint()..color = C.line;

    void label(String text, Offset at, {TextAlign align = TextAlign.left}) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: const TextStyle(color: C.muted, fontSize: 10)),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = switch (align) {
        TextAlign.right => at.dx - tp.width,
        TextAlign.center => at.dx - tp.width / 2,
        _ => at.dx,
      };
      tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    }

    for (final v in [0, maxV ~/ 2, maxV]) {
      final y = top + h - h * v / maxV;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      label('$v', Offset(left - 5, y), align: TextAlign.right);
    }
    if (points.isEmpty) return;
    final bw = w / points.length;
    final blue = Paint()..color = C.blue.withValues(alpha: 0.85);
    final pink = Paint()..color = C.pink;
    for (var i = 0; i < points.length; i++) {
      final x = left + i * bw + 1;
      final bwi = math.max(1.0, bw - 3);
      final ha = h * points[i].active / maxV;
      final hn = h * points[i].newPlayers / maxV;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, top + h - ha, bwi, ha), const Radius.circular(2)), blue);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, top + h - hn, bwi, hn), const Radius.circular(2)), pink);
    }
    final y = size.height - bottom / 2 + 2;
    label(dayMonth(points.first.day), Offset(left, y));
    if (points.length > 2) {
      label(dayMonth(points[points.length ~/ 2].day), Offset(left + (points.length ~/ 2 + 0.5) * bw, y),
          align: TextAlign.center);
    }
    label(dayMonth(points.last.day), Offset(size.width, y), align: TextAlign.right);
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.points != points;
}
