import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// Товары: вещи каталога игры (`assets/catalog.json`), цены из
/// `game_config.item_prices`, скрытые — `game_config.item_overrides`
/// ({id: {hidden: true}}), сколько купили — `admin_item_stats`.
class GoodsScreen extends StatefulWidget {
  const GoodsScreen({super.key});

  @override
  State<GoodsScreen> createState() => _GoodsScreenState();
}

class _GoodsScreenState extends State<GoodsScreen> {
  String? _section;
  Map<String, int> _prices = {};
  Json _overrides = {};
  Map<String, int> _bought = {};
  bool _loaded = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _section ??= AdminScope.of(context).catalog.sections.first.key;
    if (!_loaded && _error == null) _load();
  }

  Future<void> _load() async {
    final data = AdminScope.of(context).data;
    try {
      final results = await Future.wait([
        data.config('item_prices'),
        data.config('item_overrides'),
        data.itemStats(),
      ]);
      if (!mounted) return;
      setState(() {
        _prices = asCounts(results[0]);
        _overrides = asMap(results[1]);
        _bought = results[2] as Map<String, int>;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  bool _hidden(String id) => asMap(_overrides[id])['hidden'] == true;

  int _price(CatalogItem i) => _prices[i.id] ?? i.price;

  Future<void> _toggleHidden(CatalogItem i) async {
    final next = Map<String, dynamic>.from(_overrides);
    final cur = asMap(next[i.id]);
    if (_hidden(i.id)) {
      cur.remove('hidden');
    } else {
      cur['hidden'] = true;
    }
    if (cur.isEmpty) {
      next.remove(i.id);
    } else {
      next[i.id] = cur;
    }
    try {
      await AdminScope.of(context).data.writeConfig('item_overrides', next);
      if (!mounted) return;
      setState(() => _overrides = next);
      toast(context, _hidden(i.id) ? '«${i.title}» скрыта из магазина' : '«${i.title}» снова в магазине');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  Future<void> _editPrice(CatalogItem i) async {
    final ctrl = TextEditingController(text: '${_price(i)}');
    String? problem;
    final v = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(i.title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(suffixText: '🪙', hintText: 'Цена в монетах'),
              onChanged: (_) => set(() => problem = null),
            ),
            if (problem != null) ...[
              const SizedBox(height: 8),
              Text(problem!, style: const TextStyle(color: C.red, fontSize: 13)),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Отмена')),
            TextButton(
              onPressed: () {
                final n = int.tryParse(ctrl.text);
                if (n == null) {
                  set(() => problem = 'Введите число');
                } else if (priceHasFour(n)) {
                  set(() => problem = 'Без цифры 4 — избегаем её в ценах (Китай, ТЗ 10.9)');
                } else {
                  Navigator.pop(c, n);
                }
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (v == null || !mounted) return;
    // Веб-панель хранит все цены одним объектом: правим его целиком.
    final next = Map<String, int>.from(_prices)..[i.id] = v;
    try {
      await AdminScope.of(context).data.writeConfig('item_prices', next);
      if (!mounted) return;
      setState(() => _prices = next);
      toast(context, 'Цена «${i.title}»: $v 🪙');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = AdminScope.of(context).catalog;
    final items = catalog.inSection(_section!);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: ScreenTitle('Товары', trailing: [
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewItemScreen())),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(gradient: C.gradient, borderRadius: BorderRadius.circular(20)),
                child: const Text('+ Добавить', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipStrip([
              for (final s in catalog.sections)
                FilterChipX('${s.value} · ${catalog.inSection(s.key).length}',
                    on: _section == s.key, onTap: () => setState(() => _section = s.key)),
            ]),
          ),
        ),
        if (_error != null && !_loaded) SliverToBoxAdapter(child: StateView.error(_error, retry: _load)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, n) => _ItemCard(
                items[n],
                price: _price(items[n]),
                bought: _bought[items[n].id] ?? 0,
                hidden: _hidden(items[n].id),
                loaded: _loaded,
                onPrice: () => _editPrice(items[n]),
                onToggle: () => _toggleHidden(items[n]),
              ),
              childCount: items.length,
            ),
          ),
        ),
      ]),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard(this.item,
      {required this.price,
      required this.bought,
      required this.hidden,
      required this.loaded,
      required this.onPrice,
      required this.onToggle});
  final CatalogItem item;
  final int price, bought;
  final bool hidden, loaded;
  final VoidCallback onPrice, onToggle;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: C.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Stack(fit: StackFit.expand, children: [
          Opacity(
            opacity: hidden ? 0.35 : 1,
            child: Container(
              color: const Color(0xFF2A2B33),
              child: Image.asset(item.image!,
                  fit: item.kind == 'wallpaper' || item.kind == 'floor' ? BoxFit.cover : BoxFit.contain),
            ),
          ),
          Positioned(
            right: 7,
            top: 7,
            child: GestureDetector(
              onTap: loaded ? onToggle : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                child: Text(hidden ? '🙈' : '👁', style: const TextStyle(fontSize: 13)),
              ),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.2)),
          const SizedBox(height: 4),
          Row(children: [
            Flexible(
              child: GestureDetector(
                onTap: loaded ? onPrice : null,
                child: Text(price == 0 ? 'бесплатно ✎' : '$price 🪙 ✎',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.honey)),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text('купили $bought',
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 6),
          Tag(hidden ? 'скрыта' : 'в магазине'),
        ]),
      ),
    ]),
  );
}

/// «Новая вещь» — по макету, пока заглушка: выпуск без обновления игры
/// требует сборки игры, которая скачивает вещи (следующая версия).
class NewItemScreen extends StatelessWidget {
  const NewItemScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Новая вещь')),
    body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: C.yellowBg, borderRadius: BorderRadius.circular(14)),
        child: const Text(
          'Выпуск новых вещей — в следующей версии: нужна сборка игры, которая скачивает вещи.',
          style: TextStyle(color: C.yellow, fontWeight: FontWeight.w600, height: 1.35),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF4A4B57)),
        ),
        child: const Row(children: [
          SizedBox(width: 92, height: 70, child: Center(child: Text('🖼', style: TextStyle(fontSize: 30)))),
          SizedBox(width: 12),
          Expanded(
            child: Text('Пакет вещи из Blender\nвещь на всех местах, тени, где нажимается',
                style: TextStyle(fontSize: 13.5, color: C.muted, height: 1.35)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      for (final f in const ['Раздел', 'Название RU', 'Название EN', 'Название 中文', 'Цена (без цифры 4)', 'Показ с — по'])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(enabled: false, decoration: InputDecoration(hintText: f)),
        ),
      const _Switch('Новинка 14 дней'),
      const _Switch('Уведомить игроков', sub: '«Новинки» на трёх языках'),
      const _Switch('Проверено для Китая', sub: 'нет зелёной шапки, часов, траурного белого'),
      const SizedBox(height: 12),
      const Row(children: [
        Expanded(child: BigButton('Примерить в комнате')),
        SizedBox(width: 8),
        Expanded(child: BigButton('Выпустить', primary: true)),
      ]),
    ]),
  );
}

class _Switch extends StatelessWidget {
  const _Switch(this.title, {this.sub});
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          if (sub != null) Text(sub!, style: const TextStyle(fontSize: 12, color: C.muted)),
        ]),
      ),
      const Switch(value: false, onChanged: null),
    ]),
  );
}
