import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'player_card.dart';

String statusName(String s, {String? fixedIn}) => switch (s) {
  'new' => 'новая',
  'work' => 'в работе',
  'fixed' => fixedIn == null ? 'исправлено' : 'исправлено в $fixedIn',
  'ignored' => 'не важно',
  _ => s,
};

TagTone statusTone(String s) => switch (s) {
  'new' => TagTone.red,
  'work' => TagTone.yellow,
  _ => TagTone.plain,
};

Color statusDot(String s) => switch (s) {
  'new' => C.red,
  'work' => C.yellow,
  _ => C.dim,
};

/// Ошибки — `admin_errors` (миграция 0046): опрос раз в 10 с, пока вкладка
/// открыта; новые приходят сами.
class ErrorsScreen extends StatefulWidget {
  const ErrorsScreen({super.key, required this.active, this.onNewCount, this.now});
  final bool active;
  final ValueChanged<int>? onNewCount;
  final DateTime? now;

  @override
  State<ErrorsScreen> createState() => _ErrorsScreenState();
}

class _ErrorsScreenState extends State<ErrorsScreen> {
  static const _filters = [('all', 'Все'), ('new', 'Новые'), ('work', 'В работе'), ('fixed', 'Исправлено')];

  ErrorsPage? _page;
  String? _error;
  String _filter = 'all';
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ErrorsScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active) {
      if (_timer == null) {
        _load();
        _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
      }
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await AdminScope.of(context).data.errors();
      if (!mounted) return;
      setState(() {
        _page = p;
        _error = null;
      });
      widget.onNewCount?.call(p.newCount);
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    final now = widget.now ?? DateTime.now();
    final groups = p == null
        ? <ErrorGroup>[]
        : p.groups.where((g) => _filter == 'all' || g.status == _filter || (_filter == 'fixed' && g.status == 'ignored')).toList();
    int count(String f) => p == null ? 0 : p.groups.where((g) => f == 'all' || g.status == f).length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        ScreenTitle('Ошибки', trailing: [
          Pill('● приходят сразу', color: C.green, bg: C.greenBg),
        ]),
        TileRow([
          NumTile(p == null ? '—' : '${p.newCount}', 'новых', color: C.red),
          NumTile(p == null ? '—' : '${p.last24}', 'за 24 часа'),
          NumTile(p == null ? '—' : '${p.players24}', 'игроков задело'),
          NumTile(p?.cleanPct == null ? '—' : '${p!.cleanPct}%', 'без ошибок', color: C.green),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 10),
          child: ChipStrip([
            for (final f in _filters)
              FilterChipX('${f.$2} · ${count(f.$1)}', on: _filter == f.$1, onTap: () => setState(() => _filter = f.$1)),
          ]),
        ),
        if (p == null && _error != null) StateView.error(_error, retry: _load),
        if (p == null && _error == null) const StateView.loading(),
        if (p != null && groups.isEmpty)
          const StateView.empty('Ошибок нет. Новые появятся здесь сами — экран обновляется каждые 10 секунд.', icon: '✅'),
        for (final g in groups)
          ErrorTile(
            g,
            now: now,
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ErrorDetailScreen(g)));
              _load();
            },
          ),
        Section(null, const [
          IconLine('📕', 'Приложение закрылось целиком',
              sub: 'такие падения сюда не приходят — они в App Store Connect и Google Play Console'),
        ]),
      ]),
    );
  }
}

class ErrorTile extends StatelessWidget {
  const ErrorTile(this.g, {super.key, required this.now, this.onTap});
  final ErrorGroup g;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(width: 9, height: 9, decoration: BoxDecoration(color: statusDot(g.status), shape: BoxShape.circle)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(g.message,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          Text(ago(g.lastAt, now: now), style: const TextStyle(fontSize: 12, color: C.muted)),
        ]),
        if (g.where.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 4, 0, 0),
            child: Text(g.where,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'Menlo', fontSize: 11.5, color: C.muted)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 7, 0, 0),
          child: Wrap(spacing: 5, runSpacing: 5, children: [
            Tag(statusName(g.status, fixedIn: g.fixedIn), tone: statusTone(g.status)),
            Tag('${g.count} ${plural(g.count, 'раз', 'раза', 'раз')}'),
            if (g.players > 0) Tag('${g.players} ${plural(g.players, 'игрок', 'игрока', 'игроков')}'),
            if (g.model != null) Tag('${g.os == 'android' ? '🤖' : '📱'} ${g.model}'),
            if (g.screen != null) Tag(g.screen!),
          ]),
        ),
      ]),
    ),
  );
}

/// Подробности ошибки: последние 30 случаев и статус.
class ErrorDetailScreen extends StatefulWidget {
  const ErrorDetailScreen(this.group, {super.key});
  final ErrorGroup group;

  @override
  State<ErrorDetailScreen> createState() => _ErrorDetailScreenState();
}

class _ErrorDetailScreenState extends State<ErrorDetailScreen> {
  List<ErrorEvent>? _events;
  String? _error;
  late String _status = widget.group.status;
  late String? _fixedIn = widget.group.fixedIn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_events == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final e = await AdminScope.of(context).data.errorEvents(widget.group.fingerprint);
      if (mounted) setState(() => _events = e);
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  Future<void> _set(String status, {String? fixedIn}) async {
    try {
      await AdminScope.of(context).data.setErrorStatus(widget.group.fingerprint, status, fixedIn: fixedIn);
      if (!mounted) return;
      setState(() {
        _status = status;
        _fixedIn = fixedIn;
      });
      toast(context, 'Отмечено: ${statusName(status, fixedIn: fixedIn)}');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  Future<void> _askFixed() async {
    final ctrl = TextEditingController(text: widget.group.version ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Исправлено в версии'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'например, 1.0.1')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Готово')),
        ],
      ),
    );
    if (v != null) await _set('fixed', fixedIn: v.isEmpty ? null : v);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Ошибка')),
      body: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
        Section(null, [
          Text(g.message, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3)),
          const SizedBox(height: 8),
          Wrap(spacing: 5, runSpacing: 5, children: [
            Tag(statusName(_status, fixedIn: _fixedIn), tone: statusTone(_status)),
            Tag(g.kind),
            Tag('${g.count} ${plural(g.count, 'раз', 'раза', 'раз')} за 30 дней'),
            Tag('${g.count24} за 24 ч'),
          ]),
          const SizedBox(height: 8),
          KeyValue('Впервые', dateTime(g.firstAt, now: now)),
          KeyValue('Последний раз', dateTime(g.lastAt, now: now)),
          if (g.detail != null) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(10)),
              child: SelectableText(g.detail!,
                  style: const TextStyle(fontFamily: 'Menlo', fontSize: 11.5, color: Color(0xFFC9CAD2), height: 1.4)),
            ),
          ],
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Row(children: [
            Expanded(child: BigButton('В работе', onTap: () => _set('work'))),
            const SizedBox(width: 8),
            Expanded(child: BigButton('Исправлено…', primary: true, onTap: _askFixed)),
            const SizedBox(width: 8),
            Expanded(child: BigButton('Не важно', onTap: () => _set('ignored'))),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 4, 18, 8),
          child: Text('ПОСЛЕДНИЕ СЛУЧАИ', style: TextStyle(fontSize: 12, letterSpacing: 1.3, color: C.muted)),
        ),
        if (_events == null && _error != null) StateView.error(_error, retry: _load),
        if (_events == null && _error == null) const StateView.loading(),
        for (final e in _events ?? const <ErrorEvent>[])
          Section(null, [
            IconLine(
              e.os == 'android' ? '🤖' : '📱',
              [e.model ?? 'телефон неизвестен', if (e.os != null) '${osName(e.os)} ${e.osVersion ?? ''}'.trim()].join(' · '),
              sub: [
                dateTime(e.at, now: now),
                if (e.version != null) 'TeddyTales ${e.version}${e.build != null ? ' (${e.build})' : ''}',
                if (e.screen != null) e.screen!,
              ].join(' · '),
              trailing: e.playerId == null ? null : const Text('игрок ›', style: TextStyle(color: C.blue, fontWeight: FontWeight.w600)),
              onTap: e.playerId == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerCardScreen(e.playerId!))),
            ),
          ], padBottom: 4),
      ]),
    );
  }
}
