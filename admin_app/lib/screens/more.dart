import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// «Ещё»: то, что было в веб-панели (`admin/index.html`) — уведомления,
/// модерация имён, доступы, история правок.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final email = _currentEmail();
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      const ScreenTitle('Ещё'),
      Section(null, [
        IconLine('📣', 'Отправить уведомление', sub: '«Событие» или «Новинки магазина», три языка',
            trailing: const _Chevron(), onTap: () => open(const PushScreen())),
        IconLine('🏷', 'Модерация имён', sub: 'очередь и стоп-слова',
            trailing: const _Chevron(), onTap: () => open(const NamesScreen())),
        IconLine('🔐', 'Доступы', sub: 'кто входит в админку',
            trailing: const _Chevron(), onTap: () => open(const StaffScreen())),
        IconLine('🕘', 'История правок', sub: 'цены, скрытые вещи и другие настройки',
            trailing: const _Chevron(), onTap: () => open(const HistoryScreen())),
      ]),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 2, 20, 14),
        child: Text('Экономика, зодиак, реплики, задания — следующей версией.',
            style: TextStyle(color: C.dim, fontSize: 13)),
      ),
      Section(null, [
        IconLine('🚪', 'Выйти', sub: email, onTap: () => Supabase.instance.client.auth.signOut()),
      ]),
    ]);
  }

  static String? _currentEmail() {
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) => const Icon(Icons.chevron_right, color: C.muted);
}

// --- Уведомление ------------------------------------------------------------

class PushScreen extends StatefulWidget {
  const PushScreen({super.key});

  @override
  State<PushScreen> createState() => _PushScreenState();
}

class _PushScreenState extends State<PushScreen> {
  static const _kinds = [('event', 'Событие'), ('shop', 'Новинки магазина')];
  static const _langs = [('ru', 'Русский'), ('en', 'English'), ('zh', '中文')];

  String _kind = 'event';
  final _title = {for (final l in _langs) l.$1: TextEditingController()};
  final _body = {for (final l in _langs) l.$1: TextEditingController()};
  List<Json>? _log;
  String? _note;
  bool _bad = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_log == null) _loadLog();
  }

  @override
  void dispose() {
    for (final c in [..._title.values, ..._body.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLog() async {
    try {
      final l = await AdminScope.of(context).data.pushLog();
      if (mounted) setState(() => _log = l);
    } catch (_) {
      if (mounted) setState(() => _log = const []);
    }
  }

  void _say(String text, bool ok) => setState(() {
    _note = text;
    _bad = !ok;
  });

  Future<void> _call(bool dryRun) async {
    final title = {for (final e in _title.entries) e.key: e.value.text.trim()};
    final body = {for (final e in _body.entries) e.key: e.value.text.trim()};
    if (title['ru']!.isEmpty || body['ru']!.isEmpty) {
      _say('Нужны хотя бы русский заголовок и текст', false);
      return;
    }
    if (!dryRun) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: const Text('Отправить уведомление всем, у кого включён этот тип?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Отправить')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final d = await AdminScope.of(context).data.sendPush(kind: _kind, title: title, body: body, dryRun: dryRun);
      final quiet = toInt(d['quiet']) > 0 ? '; в тихих часах (22:00–08:00 у них) не получат: ${d['quiet']}' : '';
      if (d['configured'] == false) {
        _say('Получателей: ${d['recipients']}. Ключ Apple для push ещё не подключён — отправка заработает после него.', false);
      } else if (dryRun) {
        _say('Получат: ${d['recipients']}$quiet', true);
      } else {
        _say('Доставлено: ${d['sent']}${toInt(d['failed']) > 0 ? ', ошибок: ${d['failed']}' : ''}$quiet', true);
        _loadLog();
      }
    } catch (e) {
      _say('Не ушло: ${explain(e)}', false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Уведомление')),
    body: ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 30), children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 10),
        child: Text(
          'Придёт тем, у кого этот тип включён, на языке их телефона. Пустой английский или китайский — уйдёт русский.',
          style: TextStyle(color: C.muted, height: 1.4),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: ChipStrip([
          for (final k in _kinds) FilterChipX(k.$2, on: _kind == k.$1, onTap: () => setState(() => _kind = k.$1)),
        ]),
      ),
      for (final l in _langs)
        Section(l.$2, [
          TextField(controller: _title[l.$1], decoration: const InputDecoration(hintText: 'Заголовок')),
          const SizedBox(height: 6),
          TextField(controller: _body[l.$1], minLines: 2, maxLines: 4, decoration: const InputDecoration(hintText: 'Текст')),
          const SizedBox(height: 8),
        ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: Row(children: [
          Expanded(child: BigButton('Сколько получат', onTap: _busy ? null : () => _call(true))),
          const SizedBox(width: 8),
          Expanded(child: BigButton('Отправить', primary: true, onTap: _busy ? null : () => _call(false))),
        ]),
      ),
      if (_note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          child: Text(_note!, style: TextStyle(color: _bad ? C.red : C.green, height: 1.4)),
        ),
      Section('Отправленные', [
        if (_log == null) const StateView.loading(),
        if (_log != null && _log!.isEmpty)
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Пока ничего не отправляли.', style: TextStyle(color: C.muted))),
        for (final r in _log ?? const <Json>[])
          IconLine(
            r['kind'] == 'shop' ? '🛍' : '📣',
            '${r['title_ru'] ?? ''}',
            sub: '${dateTime(parseTime(r['created_at']))} · доставлено ${r['sent'] ?? 0}'
                '${toInt(r['failed']) > 0 ? ', ошибок ${r['failed']}' : ''}',
          ),
      ]),
    ]),
  );
}

// --- Модерация имён ---------------------------------------------------------

class NamesScreen extends StatefulWidget {
  const NamesScreen({super.key});

  @override
  State<NamesScreen> createState() => _NamesScreenState();
}

class _NamesScreenState extends State<NamesScreen> {
  List<Json>? _queue;
  List<Json>? _blocked;
  String? _error;
  final _pattern = TextEditingController();
  final _locale = TextEditingController(text: 'ru');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_queue == null && _error == null) _load();
  }

  @override
  void dispose() {
    _pattern.dispose();
    _locale.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = AdminScope.of(context).data;
    try {
      final q = await data.nameQueue();
      final b = await data.blocklist();
      if (mounted) {
        setState(() {
          _queue = q;
          _blocked = b;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  Future<void> _do(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  String _statusRu(Object? s) => switch (s) {
    'pending' => 'на проверке',
    'approved' => 'принято',
    'rejected' => 'отклонено',
    _ => '${s ?? ''}',
  };

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context).data;
    return Scaffold(
      appBar: AppBar(title: const Text('Модерация имён')),
      body: _queue == null
          ? (_error != null ? StateView.error(_error, retry: _load) : const StateView.loading())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 30), children: [
                Section('Очередь', [
                  if (_queue!.isEmpty)
                    const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Очередь пуста.', style: TextStyle(color: C.muted))),
                  for (final r in _queue!)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${r['name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            Text('${r['locale']} · ${_statusRu(r['status'])} · ${dateTime(parseTime(r['created_at']))}',
                                style: const TextStyle(color: C.muted, fontSize: 12.5)),
                          ]),
                        ),
                        TextButton(
                            onPressed: () => _do(() => data.decideName(r['id'] as Object, 'approved')),
                            child: const Text('Принять')),
                        TextButton(
                            onPressed: () => _do(() => data.decideName(r['id'] as Object, 'rejected')),
                            child: const Text('Отклонить', style: TextStyle(color: C.red))),
                      ]),
                    ),
                ]),
                Section('Стоп-слова', [
                  Row(children: [
                    Expanded(child: TextField(controller: _pattern, decoration: const InputDecoration(hintText: 'слово или часть'))),
                    const SizedBox(width: 6),
                    SizedBox(width: 62, child: TextField(controller: _locale)),
                    TextButton(
                      onPressed: () {
                        final p = _pattern.text.trim();
                        if (p.isEmpty) return;
                        _pattern.clear();
                        _do(() => data.addBlocked(p, _locale.text.trim().isEmpty ? 'ru' : _locale.text.trim()));
                      },
                      child: const Text('Добавить'),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  for (final b in _blocked ?? const <Json>[])
                    Row(children: [
                      Expanded(child: Text('${b['pattern']}', style: const TextStyle(fontSize: 14.5))),
                      Text('${b['locale']}', style: const TextStyle(color: C.muted)),
                      TextButton(onPressed: () => _do(() => data.removeBlocked(b['id'] as Object)), child: const Text('Убрать')),
                    ]),
                ]),
              ]),
            ),
    );
  }
}

// --- Доступы ----------------------------------------------------------------

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Json>? _rows;
  String? _error;
  String _role = 'admin';
  final _email = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rows == null && _error == null) _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.of(context).data.invites();
      if (mounted) {
        setState(() {
          _rows = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  Future<void> _add() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      toast(context, 'Введите почту');
      return;
    }
    try {
      await AdminScope.of(context).data.invite(email, _role);
      _email.clear();
      await _load();
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  Future<void> _remove(String email) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('Убрать доступ $email?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Убрать')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AdminScope.of(context).data.uninvite(email);
      await _load();
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Доступы')),
    body: ListView(padding: const EdgeInsets.only(top: 4, bottom: 30), children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 10),
        child: Text(
          'Кому можно входить в админку. Человек создаёт доступ этой почтой в приложении и сразу получает роль.',
          style: TextStyle(color: C.muted, height: 1.4),
        ),
      ),
      Section(null, [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(hintText: 'почта сотрудника'),
        ),
        const SizedBox(height: 8),
        Row(children: [
          FilterChipX('администратор', on: _role == 'admin', onTap: () => setState(() => _role = 'admin')),
          const SizedBox(width: 7),
          FilterChipX('заказы', on: _role == 'orders', onTap: () => setState(() => _role = 'orders')),
          const Spacer(),
          TextButton(onPressed: _add, child: const Text('Пригласить')),
        ]),
        const SizedBox(height: 4),
      ]),
      if (_rows == null && _error != null) StateView.error(_error, retry: _load),
      if (_rows == null && _error == null) const StateView.loading(),
      if (_rows != null)
        Section('Список · ${_rows!.length}', [
          for (final r in _rows!)
            IconLine(
              r['role'] == 'admin' ? '🛡' : '📦',
              '${r['email']}',
              sub: r['role'] == 'admin' ? 'администратор' : 'заказы',
              trailing: TextButton(onPressed: () => _remove('${r['email']}'), child: const Text('Убрать')),
            ),
        ]),
    ]),
  );
}

// --- История правок -----------------------------------------------------------

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Json>? _rows;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rows == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.of(context).data.history();
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  static const _keys = {
    'item_prices': 'Цены вещей',
    'item_overrides': 'Скрытые вещи',
    'food_rules': 'Правила еды',
    'stage_durations': 'Длительность стадий',
    'starting_items': 'Стартовый набор',
    'zodiac_inclinations': 'Знаки зодиака',
    'test_wallet_floor': 'Кошелёк для проверки',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('История правок')),
    body: _rows == null
        ? (_error != null ? StateView.error(_error, retry: _load) : const StateView.loading())
        : _rows!.isEmpty
            ? const StateView.empty('Пока пусто.')
            : ListView(padding: const EdgeInsets.only(top: 4, bottom: 30), children: [
                Section(null, [
                  for (final r in _rows!)
                    IconLine(
                      '🕘',
                      _keys['${r['key']}'] ?? '${r['key']}',
                      sub: '${dateTime(parseTime(r['changed_at']))} · ${_short(r['new_value'])}',
                    ),
                ]),
              ]),
  );

  static String _short(Object? v) {
    final s = jsonEncode(v);
    return s.length > 90 ? '${s.substring(0, 90)}…' : s;
  }
}
