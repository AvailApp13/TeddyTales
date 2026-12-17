import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'kitchen.dart';

/// Товары (заказчик 17.12, макет `docs/admin/mock-3-goods-sections.jpg`):
/// сверху переключатель — Игровая · Кухня · Одежда · Ванная.
///
/// Игровая, одежда и ванная — вещи каталога (`assets/catalog.json`), цены —
/// `game_config.item_prices`, показ — `game_config.item_overrides`
/// ({id: {hidden: true}}), сколько купили — `admin_item_stats`. Ключи
/// ванной — `bath_<слой>`. Кухня — `game_config.kitchen` ([KitchenPane]).
class GoodsScreen extends StatefulWidget {
  const GoodsScreen({super.key, this.initialPart = GoodsPart.room});
  final GoodsPart initialPart;

  @override
  State<GoodsScreen> createState() => _GoodsScreenState();
}

enum GoodsPart { room, kitchen, clothes, bath }

class _GoodsScreenState extends State<GoodsScreen> {
  late GoodsPart _part = widget.initialPart;
  String? _section;
  String _clothesGroup = 'all';
  String _bathKind = 'wall';
  KitchenTab _kitchenTab = KitchenTab.dishes;
  final _kitchen = GlobalKey<KitchenPaneState>();
  ({int dishes, int recipes, int ingredients})? _kitchenCounts;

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

  int _price(String id, int fallback) => _prices[id] ?? fallback;

  Future<void> _toggleHidden(String id, String title) async {
    final next = Map<String, dynamic>.from(_overrides);
    final cur = asMap(next[id]);
    if (_hidden(id)) {
      cur.remove('hidden');
    } else {
      cur['hidden'] = true;
    }
    if (cur.isEmpty) {
      next.remove(id);
    } else {
      next[id] = cur;
    }
    try {
      await AdminScope.of(context).data.writeConfig('item_overrides', next);
      if (!mounted) return;
      setState(() => _overrides = next);
      toast(context, _hidden(id) ? '«$title» скрыта из магазина' : '«$title» снова в магазине');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  Future<void> _editPrice(String id, String title, int current) async {
    final v = await askPrice(context, title, current);
    if (v == null || !mounted) return;
    // Все цены — одним объектом: правим его целиком.
    final next = Map<String, int>.from(_prices)..[id] = v;
    try {
      await AdminScope.of(context).data.writeConfig('item_prices', next);
      if (!mounted) return;
      setState(() => _prices = next);
      toast(context, v == 0 ? '«$title»: бесплатно' : 'Цена «$title»: $v 🪙');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    }
  }

  Widget _addButton() {
    final (label, onTap) = switch (_part) {
      GoodsPart.room => (
        '+ Добавить',
        () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewItemScreen())),
      ),
      GoodsPart.kitchen => (
        switch (_kitchenTab) {
          KitchenTab.dishes => '+ Блюдо',
          KitchenTab.recipes => '+ Рецепт',
          KitchenTab.ingredients => '+ Продукт',
        },
        () => _kitchen.currentState?.add(),
      ),
      _ => (null, null),
    };
    if (label == null) return const SizedBox.shrink();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(gradient: C.gradient, borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = AdminScope.of(context).catalog;
    final kc = _kitchenCounts;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ScreenTitle('Товары', trailing: [_addButton()]),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 9),
        child: Segments(
          [
            ('Игровая', '${catalog.roomCount} ${plural(catalog.roomCount, 'вещь', 'вещи', 'вещей')}'),
            ('Кухня', kc == null ? '…' : '${kc.dishes} · ${kc.recipes} · ${kc.ingredients}'),
            ('Одежда', '${catalog.clothes.length} ${plural(catalog.clothes.length, 'вещь', 'вещи', 'вещей')}'),
            ('Ванная', '${catalog.bath.length} ${plural(catalog.bath.length, 'вариант', 'варианта', 'вариантов')}'),
          ],
          selected: _part.index,
          onSelect: (i) => setState(() => _part = GoodsPart.values[i]),
        ),
      ),
      Expanded(
        // Кухня держит своё состояние, пока открыты другие разделы.
        child: IndexedStack(index: _part.index, children: [
          KeyedSubtree(key: const Key('pane-room'), child: _roomPane(catalog)),
          KitchenPane(
            key: _kitchen,
            tab: _kitchenTab,
            onTab: (t) => setState(() => _kitchenTab = t),
            onCounts: (c) {
              if (mounted && c != _kitchenCounts) setState(() => _kitchenCounts = c);
            },
          ),
          KeyedSubtree(key: const Key('pane-clothes'), child: _clothesPane(catalog)),
          KeyedSubtree(key: const Key('pane-bath'), child: _bathPane(catalog)),
        ]),
      ),
    ]);
  }

  Widget _errorSliver() => SliverToBoxAdapter(
    child: _error != null && !_loaded ? StateView.error(_error, retry: _load) : const SizedBox.shrink(),
  );

  Widget _roomPane(Catalog catalog) {
    final items = catalog.inSection(_section!);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(slivers: [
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
        _errorSliver(),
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
              (context, n) {
                final i = items[n];
                return GoodCard(
                  title: i.title,
                  image: i.image!,
                  cover: i.kind == 'wallpaper' || i.kind == 'floor',
                  price: _price(i.id, i.price),
                  sub: 'купили ${_bought[i.id] ?? 0}',
                  tag: Tag(_hidden(i.id) ? 'скрыта' : 'в магазине'),
                  hidden: _hidden(i.id),
                  loaded: _loaded,
                  onPrice: () => _editPrice(i.id, i.title, _price(i.id, i.price)),
                  onToggle: () => _toggleHidden(i.id, i.title),
                );
              },
              childCount: items.length,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _clothesPane(Catalog catalog) {
    final groups = [
      for (final g in catalog.clothesGroups)
        if (catalog.clothes.any((c) => c.group == g.key)) g,
    ];
    final items = [
      for (final c in catalog.clothes)
        if (_clothesGroup == 'all' || c.group == _clothesGroup) c,
    ];
    String groupTitle(String key) => catalog.clothesGroups
        .firstWhere((g) => g.key == key, orElse: () => MapEntry(key, key))
        .value;
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(slivers: [
        const SliverToBoxAdapter(
          child: NoteBanner(
            title: 'В игре одежды пока нет',
            text: ' — выйдет обновлением после первого выпуска (решение 13.12). '
                'Здесь заранее готовим каталог: цены, стадии, показ.',
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipStrip([
              FilterChipX('Все · ${catalog.clothes.length}',
                  on: _clothesGroup == 'all', onTap: () => setState(() => _clothesGroup = 'all')),
              for (final g in groups)
                FilterChipX('${g.value} · ${catalog.clothes.where((c) => c.group == g.key).length}',
                    on: _clothesGroup == g.key, onTap: () => setState(() => _clothesGroup = g.key)),
            ]),
          ),
        ),
        _errorSliver(),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 7),
            itemBuilder: (context, n) {
              final c = items[n];
              final stage = stageFrom(c.suitsFrom);
              return ClothesRow(
                icon: c.icon,
                title: c.title,
                sub: '${groupTitle(c.group).toLowerCase()} · $stage',
                warn: c.headwear ? '⚠ не зелёная (Китай)' : null,
                price: _price(c.id, c.price),
                hidden: _hidden(c.id),
                loaded: _loaded,
                onPrice: () => _editPrice(c.id, c.title, _price(c.id, c.price)),
                onToggle: () => _toggleHidden(c.id, c.title),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _bathPane(Catalog catalog) {
    const kinds = [('wall', 'Стены'), ('floor', 'Пол'), ('rug', 'Коврик')];
    final items = catalog.bath.where((b) => b.kind == _bathKind).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(slivers: [
        const SliverToBoxAdapter(
          child: NoteBanner(
            title: 'Выбор стены, пола и коврика ванной в игре — позже',
            text: '; здесь каталог заранее. ⚠ Цены ждут согласования.',
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipStrip([
              for (final k in kinds)
                FilterChipX('${k.$2} · ${catalog.bath.where((b) => b.kind == k.$1).length}',
                    on: _bathKind == k.$1, onTap: () => setState(() => _bathKind = k.$1)),
            ]),
          ),
        ),
        _errorSliver(),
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
              (context, n) {
                final b = items[n];
                return GoodCard(
                  title: b.title,
                  image: b.image ?? '',
                  cover: b.kind != 'rug',
                  price: _price(b.id, b.price),
                  sub: null,
                  tag: Tag(
                    _hidden(b.id) ? 'скрыта' : (b.isDefault ? 'сейчас в игре' : 'вариант'),
                    tone: b.isDefault && !_hidden(b.id) ? TagTone.green : TagTone.plain,
                  ),
                  hidden: _hidden(b.id),
                  loaded: _loaded,
                  onPrice: () => _editPrice(b.id, b.title, _price(b.id, b.price)),
                  onToggle: () => _toggleHidden(b.id, b.title),
                );
              },
              childCount: items.length,
            ),
          ),
        ),
      ]),
    );
  }
}

/// «С какой стадии» — для одежды.
String stageFrom(String stage) => switch (stage) {
  'newborn' => 'с рождения',
  'crawling' => 'с «Малыша»',
  'firstSteps' => 'с «Первых шагов»',
  'growing' => 'с «Подрастающего»',
  'adult' => 'со «Взрослого»',
  _ => stage,
};

/// Диалог цены: число, без цифры 4 (Китай, ТЗ 10.9). 0 — бесплатно.
Future<int?> askPrice(BuildContext context, String title, int current) {
  final ctrl = TextEditingController(text: '$current');
  String? problem;
  return showDialog<int>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(title),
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
}

/// Переключатель разделов по макету: название и подпись мелко.
class Segments extends StatelessWidget {
  const Segments(this.parts, {super.key, required this.selected, required this.onSelect});
  final List<(String, String)> parts;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: C.card,
      border: Border.all(color: C.line),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(children: [
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0) const SizedBox(width: 3),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              decoration: BoxDecoration(
                gradient: i == selected ? C.gradient : null,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Column(children: [
                Text(parts[i].$1,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: i == selected ? Colors.white : C.muted)),
                Text(parts[i].$2,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: i == selected ? const Color(0xFFFFE6F0) : C.dim)),
              ]),
            ),
          ),
        ),
      ],
    ]),
  );
}

/// Медовая плашка над разделом: жирное начало и пояснение.
class NoteBanner extends StatelessWidget {
  const NoteBanner({super.key, required this.title, required this.text});
  final String title, text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(14, 0, 14, 9),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: C.honeyBg, borderRadius: BorderRadius.circular(14)),
    child: Text.rich(
      TextSpan(children: [
        TextSpan(text: title, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFFFD98A))),
        TextSpan(text: text),
      ]),
      style: const TextStyle(color: C.honey, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.35),
    ),
  );
}

/// Карточка вещи с картинкой: цена (нажать — изменить), показ 👁/🙈.
class GoodCard extends StatelessWidget {
  const GoodCard({
    super.key,
    required this.title,
    required this.image,
    required this.cover,
    required this.price,
    required this.sub,
    required this.tag,
    required this.hidden,
    required this.loaded,
    required this.onPrice,
    required this.onToggle,
  });
  final String title, image;
  final bool cover, hidden, loaded;
  final int price;
  final String? sub;
  final Widget tag;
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
              child: image.isEmpty
                  ? const Center(child: Text('🖼', style: TextStyle(fontSize: 30)))
                  : Image.asset(image, fit: cover ? BoxFit.cover : BoxFit.contain),
            ),
          ),
          Positioned(
            right: 7,
            top: 7,
            child: EyeButton(hidden: hidden, onTap: loaded ? onToggle : null),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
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
            if (sub != null) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(sub!,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          tag,
        ]),
      ),
    ]),
  );
}

/// 👁 — в магазине, 🙈 — скрыта.
class EyeButton extends StatelessWidget {
  const EyeButton({super.key, required this.hidden, this.onTap});
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
      child: Text(hidden ? '🙈' : '👁', style: const TextStyle(fontSize: 13)),
    ),
  );
}

/// Строка одежды: значок вместо картинки, группа и стадия, цена, показ.
class ClothesRow extends StatelessWidget {
  const ClothesRow({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.price,
    required this.hidden,
    required this.loaded,
    required this.onPrice,
    required this.onToggle,
    this.warn,
  });
  final String icon, title, sub;
  final String? warn;
  final int price;
  final bool hidden, loaded;
  final VoidCallback onPrice, onToggle;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: hidden ? 0.5 : 1,
    child: Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 9, 9),
      decoration: BoxDecoration(
        color: C.card,
        border: Border.all(color: C.line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xFF2A2B33), borderRadius: BorderRadius.circular(12)),
          child: Text(icon, style: const TextStyle(fontSize: 24)),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(hidden ? '$sub · скрыта' : sub, style: const TextStyle(fontSize: 12, color: C.muted)),
            if (warn != null)
              Text(warn!, style: const TextStyle(fontSize: 12, color: C.yellow, fontWeight: FontWeight.w600)),
          ]),
        ),
        GestureDetector(
          onTap: loaded ? onPrice : null,
          child: Text(price == 0 ? 'бесплатно ✎' : '$price 🪙 ✎',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.honey)),
        ),
        const SizedBox(width: 8),
        EyeButton(hidden: hidden, onTap: loaded ? onToggle : null),
      ]),
    ),
  );
}

/// «Новая вещь» игровой — по макету, пока заглушка: выпуск без обновления
/// игры требует сборки игры, которая скачивает вещи (следующая версия).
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
