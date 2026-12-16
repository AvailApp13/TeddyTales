import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'player_card.dart';

/// Игроки — `admin_players` (миграция 0046), по 50 с подгрузкой.
class PlayersScreen extends StatefulWidget {
  const PlayersScreen({super.key, this.now});

  /// Для тестов: «сейчас», от которого считаются «новый» и «7 ч».
  final DateTime? now;

  @override
  State<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends State<PlayersScreen> {
  static const _filters = [
    ('all', 'Все'),
    ('new', 'Новые'),
    ('online', 'В игре'),
    ('boys', '👦 Мальчики'),
    ('girls', '👧 Девочки'),
    ('buyers', 'Покупали'),
    ('registered', 'Зарегистрированы'),
    ('guests', 'Гости'),
  ];
  static const _page = 50;

  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'all';
  PlayersPage? _head;
  final List<PlayerRow> _rows = [];
  bool _loading = false;
  bool _more = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_head == null && !_loading && _error == null) _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    final req = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AdminScope.of(context)
          .data
          .players(filter: _filter, search: _search.text.trim(), limit: _page, offset: 0);
      if (!mounted || req != _request) return;
      setState(() {
        _head = page;
        _rows
          ..clear()
          ..addAll(page.items);
        _more = page.items.length >= _page && _rows.length < page.total;
      });
    } catch (e) {
      if (mounted && req == _request) setState(() => _error = explain(e));
    } finally {
      if (mounted && req == _request) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_more || _head == null) return;
    final req = _request;
    setState(() => _loading = true);
    try {
      final page = await AdminScope.of(context)
          .data
          .players(filter: _filter, search: _search.text.trim(), limit: _page, offset: _rows.length);
      if (!mounted || req != _request) return;
      setState(() {
        _rows.addAll(page.items);
        _more = page.items.length >= _page && _rows.length < page.total;
      });
    } catch (e) {
      if (mounted) toast(context, explain(e));
    } finally {
      if (mounted && req == _request) setState(() => _loading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _reload);
  }

  @override
  Widget build(BuildContext context) {
    final h = _head;
    final now = widget.now ?? DateTime.now();
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: 4 + _rows.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return ScreenTitle('Игроки', trailing: [
              if (h != null) Pill('${h.boys} 👦 · ${h.girls} 👧'),
            ]);
          }
          if (i == 1) {
            return TileRow([
              NumTile(h == null ? '—' : '+${h.new24}', 'за 24 часа'),
              NumTile(h == null ? '—' : '${h.all}', 'всего'),
              NumTile(h == null ? '—' : '${h.online}', 'сейчас в игре', color: C.green),
              NumTile(h == null ? '—' : '${h.buyers}', 'покупали'),
            ]);
          }
          if (i == 2) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Почта, имя мишки или ID',
                  prefixIcon: Icon(Icons.search, color: C.dim),
                  border: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.all(Radius.circular(16))),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide.none, borderRadius: BorderRadius.all(Radius.circular(16))),
                ),
              ),
            );
          }
          if (i == 3) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ChipStrip([
                for (final f in _filters)
                  FilterChipX(
                    f.$1 == _filter && h != null ? '${f.$2} · ${h.total}' : f.$2,
                    on: f.$1 == _filter,
                    onTap: () {
                      if (_filter == f.$1) return;
                      setState(() => _filter = f.$1);
                      _reload();
                    },
                  ),
              ]),
            );
          }
          final r = i - 4;
          if (r < _rows.length) {
            final row = _rows[r];
            return PlayerTile(
              row,
              now: now,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => PlayerCardScreen(row.id, title: row.petName)),
              ),
            );
          }
          if (_error != null && _rows.isEmpty) return StateView.error(_error, retry: _reload);
          if (_loading) return const StateView.loading();
          if (_rows.isEmpty) return const StateView.empty('Никого не нашлось');
          return const SizedBox(height: 8);
        },
      ),
    );
  }
}

/// Карточка игрока в списке — как в макете.
class PlayerTile extends StatelessWidget {
  const PlayerTile(this.p, {super.key, required this.now, this.onTap});
  final PlayerRow p;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final place = [
      if (p.city != null) p.city!,
      if (p.city == null && p.countryCode != null) countryName(p.countryCode, p.countryEnglish),
      providerName(p.provider),
    ].join(' · ');
    final device = deviceTag(p.os);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: C.line),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BearAvatar(skin: p.skin, country: p.countryCode),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(p.petName ?? 'Без имени',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                if (p.online)
                  const Text('● в игре', style: TextStyle(fontSize: 12, color: C.green, fontWeight: FontWeight.w600))
                else
                  Text(ago(p.seenAt, now: now), style: const TextStyle(fontSize: 12, color: C.muted)),
              ]),
              const SizedBox(height: 2),
              Text(place,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: C.muted)),
              const SizedBox(height: 6),
              Wrap(spacing: 5, runSpacing: 5, children: [
                if (p.isNew(now)) const Tag('новый', tone: TagTone.pink),
                if (p.stage != null) Tag('${stageIcon(p.stage)} ${stageName(p.stage, skin: p.skin)}'),
                if (p.bought > 0)
                  Tag('🛍 ${p.bought} ${plural(p.bought, 'покупка', 'покупки', 'покупок')}', tone: TagTone.honey),
                if (p.appSeconds > 0) Tag('⏱ ${duration(p.appSeconds)}', tone: TagTone.blue),
                if (device != null) Tag(device),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
