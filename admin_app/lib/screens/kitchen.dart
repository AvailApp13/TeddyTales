import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../format.dart';
import '../kitchen.dart';
import '../scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// Кухня в «Товарах» (заказчик 17.12, макет `docs/admin/mock-4-kitchen.jpg`):
/// блюда, рецепты с составом, продукты. Данные — `game_config.kitchen`,
/// сохранение целиком — `admin_kitchen_save` (0047).
enum KitchenTab { dishes, recipes, ingredients }

class KitchenPane extends StatefulWidget {
  const KitchenPane({super.key, required this.tab, required this.onTab, this.onCounts});
  final KitchenTab tab;
  final ValueChanged<KitchenTab> onTab;
  final ValueChanged<({int dishes, int recipes, int ingredients})>? onCounts;

  @override
  State<KitchenPane> createState() => KitchenPaneState();
}

class KitchenPaneState extends State<KitchenPane> {
  Kitchen? _kitchen;
  String? _error;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_kitchen == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final k = Kitchen(await AdminScope.of(context).data.kitchen());
      if (!mounted) return;
      _set(k);
      setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = explain(e));
    }
  }

  void _set(Kitchen k) {
    setState(() => _kitchen = k);
    widget.onCounts?.call((dishes: k.dishes.length, recipes: k.recipes.length, ingredients: k.ingredients.length));
  }

  /// «+ Блюдо / + Рецепт / + Продукт» из заголовка «Товаров».
  Future<void> add() async {
    final k = _kitchen;
    if (k == null) return;
    final Kitchen? next = await switch (widget.tab) {
      KitchenTab.dishes => _push(DishEditScreen(kitchen: k)),
      KitchenTab.recipes => _push(RecipeEditScreen(kitchen: k)),
      KitchenTab.ingredients => _push(IngredientEditScreen(kitchen: k)),
    };
    if (next != null && mounted) _set(next);
  }

  Future<Kitchen?> _push(Widget screen) =>
      Navigator.of(context).push<Kitchen>(MaterialPageRoute(builder: (_) => screen));

  Future<void> _open(Widget screen) async {
    final next = await _push(screen);
    if (next != null && mounted) _set(next);
  }

  /// 👁/🙈 прямо в сетке — сразу сохранить на сервере.
  Future<void> _toggle(Kitchen k, void Function(Kitchen) change, String title, bool nowHidden) async {
    final next = k.copy();
    change(next);
    final problems = kitchenProblems(next);
    if (problems.isNotEmpty) {
      toast(context, problems.first);
      return;
    }
    setState(() => _busy = true);
    try {
      final saved = Kitchen(await AdminScope.of(context).data.saveKitchen(next.toJson()));
      if (!mounted) return;
      _set(saved);
      toast(context, nowHidden ? '«$title» убрано с кухни' : '«$title» снова на кухне');
    } catch (e) {
      if (mounted) toast(context, explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = _kitchen;
    final tab = widget.tab;
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ChipStrip([
              FilterChipX('Блюда · ${k?.dishes.length ?? '…'}',
                  on: tab == KitchenTab.dishes, onTap: () => widget.onTab(KitchenTab.dishes)),
              FilterChipX('Рецепты · ${k?.recipes.length ?? '…'}',
                  on: tab == KitchenTab.recipes, onTap: () => widget.onTab(KitchenTab.recipes)),
              FilterChipX('Продукты · ${k?.ingredients.length ?? '…'}',
                  on: tab == KitchenTab.ingredients, onTap: () => widget.onTab(KitchenTab.ingredients)),
            ]),
          ),
        ),
        if (_busy) const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
        if (k == null)
          SliverToBoxAdapter(
            child: _error != null ? StateView.error(_error, retry: _load) : const StateView.loading(),
          )
        else if (tab == KitchenTab.ingredients)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 100,
                mainAxisSpacing: 7,
                crossAxisSpacing: 7,
                childAspectRatio: 0.82,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, n) {
                  final i = k.ingredients[n];
                  return IngredientCell(
                    ingredient: i,
                    onTap: () => _open(IngredientEditScreen(kitchen: k, index: n)),
                  );
                },
                childCount: k.ingredients.length,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.86,
              ),
              delegate: tab == KitchenTab.dishes
                  ? SliverChildBuilderDelegate(
                      (context, n) {
                        final d = k.dishes[n];
                        return DishCard(
                          image: d.image,
                          emoji: d.emoji,
                          title: d.name.ru.isEmpty ? d.id : d.name.ru,
                          meta: [
                            (text: '${d.price} 🪙', color: C.honey),
                            (text: '🍽 +${fmtNum(d.food)}%', color: C.food),
                          ],
                          hidden: d.hidden,
                          onTap: () => _open(DishEditScreen(kitchen: k, index: n)),
                          onToggle: _busy
                              ? null
                              : () => _toggle(k, (x) => x.dishes[n].hidden = !d.hidden, d.name.ru, !d.hidden),
                        );
                      },
                      childCount: k.dishes.length,
                    )
                  : SliverChildBuilderDelegate(
                      (context, n) {
                        final r = k.recipes[n];
                        return DishCard(
                          image: r.image,
                          emoji: r.emoji,
                          title: r.name.ru.isEmpty ? r.id : r.name.ru,
                          stars: r.difficulty,
                          meta: [
                            (text: '+${r.reward} 🪙', color: C.honey),
                            (text: '🍽 +${fmtNum(r.food)}%', color: C.food),
                          ],
                          hidden: r.hidden,
                          onTap: () => _open(RecipeEditScreen(kitchen: k, index: n)),
                          onToggle: _busy
                              ? null
                              : () => _toggle(k, (x) => x.recipes[n].hidden = !r.hidden, r.name.ru, !r.hidden),
                        );
                      },
                      childCount: k.recipes.length,
                    ),
            ),
          ),
      ]),
    );
  }
}

String fmtNum(num n) => n == n.roundToDouble() ? '${n.round()}' : '$n';

/// Картинка кухни: `asset:<путь>` — из копии картинок игры в админке,
/// адрес — из хранилища; нет картинки — эмодзи.
class KitchenImage extends StatelessWidget {
  const KitchenImage(this.ref, {super.key, this.emoji = '', this.fit = BoxFit.contain});
  final String ref;
  final String emoji;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    Widget fallback(BuildContext c, Object e, StackTrace? s) => Center(
      child: FittedBox(child: Text(emoji.isEmpty ? '🍽' : emoji, style: const TextStyle(fontSize: 34))),
    );
    if (ref.startsWith('asset:')) {
      return Image.asset('assets/kitchen/${ref.substring(6)}', fit: fit, errorBuilder: fallback);
    }
    if (ref.startsWith('http')) return Image.network(ref, fit: fit, errorBuilder: fallback);
    return fallback(context, '', null);
  }
}

/// Светлая подложка под тарелку — как кухня игры.
const _plate = Color(0xFFF4EDE3);

class DishCard extends StatelessWidget {
  const DishCard({
    super.key,
    required this.image,
    required this.emoji,
    required this.title,
    required this.meta,
    required this.hidden,
    required this.onTap,
    required this.onToggle,
    this.stars,
  });
  final String image, emoji, title;
  final List<({String text, Color color})> meta;
  final bool hidden;
  final int? stars;
  final VoidCallback onTap;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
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
                color: _plate,
                padding: const EdgeInsets.all(6),
                child: KitchenImage(image, emoji: emoji),
              ),
            ),
            Positioned(
              right: 7,
              top: 7,
              child: GestureDetector(
                onTap: onToggle,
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
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              ),
              if (stars != null) Stars(stars!, size: 12),
            ]),
            const SizedBox(height: 3),
            Row(children: [
              for (final m in meta) ...[
                Text(m.text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: m.color)),
                const SizedBox(width: 8),
              ],
              if (hidden) const Text('скрыто', style: TextStyle(fontSize: 12, color: C.muted)),
            ]),
          ]),
        ),
      ]),
    ),
  );
}

class Stars extends StatelessWidget {
  const Stars(this.n, {super.key, this.size = 15, this.onTap});
  final int n;
  final double size;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    for (var i = 1; i <= 3; i++)
      GestureDetector(
        onTap: onTap == null ? null : () => onTap!(i),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: onTap == null ? 0 : 3),
          child: Text('★', style: TextStyle(fontSize: size, color: i <= n ? C.yellow : const Color(0xFF3A3B44))),
        ),
      ),
  ]);
}

class IngredientCell extends StatelessWidget {
  const IngredientCell({super.key, required this.ingredient, this.onTap, this.badge, this.disabled = false, this.on = false});
  final KIngredient ingredient;
  final VoidCallback? onTap;
  final String? badge;
  final bool disabled, on;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: disabled ? null : onTap,
    child: Opacity(
      opacity: disabled ? 0.35 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(3, 6, 3, 6),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: on ? C.blue : C.line, width: on ? 2 : 1),
        ),
        child: Stack(children: [
          Column(children: [
            Expanded(child: KitchenImage(ingredient.image, emoji: ingredient.emoji)),
            const SizedBox(height: 3),
            Text(ingredient.name.ru.isEmpty ? ingredient.id : ingredient.name.ru,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFCFD0D8))),
          ]),
          if (badge != null)
            Positioned(
              right: 3,
              top: 0,
              child: Text(badge!, style: const TextStyle(fontSize: 11, color: C.blue, fontWeight: FontWeight.w800)),
            ),
        ]),
      ),
    ),
  );
}

// --- Общее для редакторов ----------------------------------------------------

/// Подпись поля капслоком, как в макете.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 5),
    child: Text(text.toUpperCase(),
        style: const TextStyle(fontSize: 12, letterSpacing: 0.4, color: C.muted, fontWeight: FontWeight.w600)),
  );
}

/// Три поля RU / EN / 中文 с галочкой у заполненного.
class NamesFields extends StatelessWidget {
  const NamesFields({super.key, required this.ctrls, this.small = false, this.onChanged});
  final Map<String, TextEditingController> ctrls;
  final bool small;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final l in langs)
      Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: TextField(
          controller: ctrls[l],
          onChanged: (_) => onChanged?.call(),
          style: TextStyle(fontSize: small ? 13.5 : 15),
          decoration: InputDecoration(
            isDense: small,
            prefixIcon: SizedBox(
              width: 44,
              child: Center(
                child: Text(langLabels[l]!,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.muted)),
              ),
            ),
            suffixIcon: ctrls[l]!.text.trim().isEmpty || small
                ? null
                : const Icon(Icons.check, size: 18, color: C.green),
          ),
        ),
      ),
  ]);
}

Map<String, TextEditingController> namesCtrls(LText t) => {
  for (final l in langs) l: TextEditingController(text: t[l]),
};

LText namesOf(Map<String, TextEditingController> c) => LText({
  for (final l in langs) l: c[l]!.text.trim(),
});

/// Плашка ошибки.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: C.redBg, borderRadius: BorderRadius.circular(14)),
    child: Text(text, style: const TextStyle(color: C.red, fontWeight: FontWeight.w600, height: 1.35)),
  );
}

/// Картинка с подписью «нажмите, чтобы заменить».
class ImageHero extends StatelessWidget {
  const ImageHero({super.key, required this.image, required this.emoji, required this.title,
      required this.sub, this.onTap, this.busy = false});
  final String image, emoji, title, sub;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: busy ? null : onTap,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.line),
      ),
      child: Row(children: [
        Container(
          width: 96,
          height: 80,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: _plate, borderRadius: BorderRadius.circular(14)),
          child: busy
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
              : (image.isEmpty
                  ? Center(child: Text(emoji.isEmpty ? '🖼' : emoji, style: const TextStyle(fontSize: 34)))
                  : KitchenImage(image, emoji: emoji)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(sub, style: const TextStyle(fontSize: 13, color: C.muted, height: 1.35)),
          ]),
        ),
      ]),
    ),
  );
}

class ToggleLine extends StatelessWidget {
  const ToggleLine(this.title, {super.key, required this.value, required this.onChanged, this.sub});
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;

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
      Switch(value: value, onChanged: onChanged, activeTrackColor: C.green),
    ]),
  );
}

Future<bool> confirm(BuildContext context, String title, String text, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text, style: const TextStyle(height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes, style: const TextStyle(color: C.red)),
          ),
        ],
      ),
    ) ??
    false;

/// Картинка с телефона → хранилище `kitchen`. Сжатие до 1024 по большей
/// стороне делает сам выбор картинки. Лучше PNG без фона, как утверждённые.
Future<String?> pickKitchenImage(BuildContext context, String folder, String id) async {
  final data = AdminScope.of(context).data;
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final name = file.name.toLowerCase();
  final ext = name.endsWith('.png') ? 'png' : (name.endsWith('.webp') ? 'webp' : 'jpg');
  return data.uploadKitchenImage(folder, id.isEmpty ? 'new' : id, bytes, ext: ext);
}

/// Общий порядок сохранения: проверить у себя, отдать серверу целиком,
/// вернуть то, что сервер сохранил.
mixin KitchenSaver<T extends StatefulWidget> on State<T> {
  bool saving = false;
  String? problem;

  Future<void> saveKitchen(Kitchen next, {String? done}) async {
    final problems = kitchenProblems(next);
    if (problems.isNotEmpty) {
      setState(() => problem = problems.first);
      return;
    }
    setState(() {
      saving = true;
      problem = null;
    });
    try {
      final saved = Kitchen(await AdminScope.of(context).data.saveKitchen(next.toJson()));
      if (!mounted) return;
      if (done != null) toast(context, done);
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) setState(() => problem = explain(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}

// --- Блюдо -------------------------------------------------------------------

class DishEditScreen extends StatefulWidget {
  const DishEditScreen({super.key, required this.kitchen, this.index});
  final Kitchen kitchen;
  final int? index;

  @override
  State<DishEditScreen> createState() => _DishEditScreenState();
}

class _DishEditScreenState extends State<DishEditScreen> with KitchenSaver {
  late final KDish _d = widget.index == null ? KDish.blank() : widget.kitchen.dishes[widget.index!].copy();
  late final _names = namesCtrls(_d.name);
  late final _desc = namesCtrls(_d.desc ?? LText());
  late final _id = TextEditingController(text: _d.id);
  late final _price = TextEditingController(text: '${_d.price}');
  late final _food = TextEditingController(text: fmtNum(_d.food));
  bool _idTouched = false;
  bool _uploading = false;

  bool get _isNew => widget.index == null;

  Iterable<String> get _otherIds => [
    for (var i = 0; i < widget.kitchen.dishes.length; i++)
      if (i != widget.index) widget.kitchen.dishes[i].id,
  ];

  int get _priceValue => int.tryParse(_price.text) ?? 0;

  void _namesChanged() {
    if (_isNew && !_idTouched) _id.text = suggestId(_names['en']!.text, _otherIds);
    setState(() {});
  }

  KDish _collect() => _d
    ..id = _id.text.trim()
    ..name = namesOf(_names)
    ..desc = namesOf(_desc)
    ..price = _priceValue
    ..food = num.tryParse(_food.text.replaceAll(',', '.')) ?? 0;

  Kitchen _with(KDish d) {
    final next = widget.kitchen.copy();
    if (_isNew) {
      next.dishes.add(d);
    } else {
      next.dishes[widget.index!] = d;
    }
    return next;
  }

  Future<void> _save() async {
    final d = _collect();
    final own = checkDish(d, _otherIds);
    if (own != null) {
      setState(() => problem = own);
      return;
    }
    await saveKitchen(_with(d), done: _isNew ? '«${d.name.ru}» на кухне' : 'Сохранено');
  }

  Future<void> _hide() async {
    if (!await confirm(context, 'Убрать из игры?',
        '«${_d.name.ru}» пропадёт с кухни у всех игроков. Вернуть можно здесь же.', 'Убрать')) {
      return;
    }
    await saveKitchen(_with(_collect()..hidden = true), done: '«${_d.name.ru}» убрано с кухни');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Удалить совсем?',
        '«${_d.name.ru}» исчезнет из списка блюд. Игроки его больше не увидят, вернуть можно только заново.',
        'Удалить')) {
      return;
    }
    final next = widget.kitchen.copy()..dishes.removeAt(widget.index!);
    await saveKitchen(next, done: '«${_d.name.ru}» удалено');
  }

  Future<void> _pick() async {
    setState(() => _uploading = true);
    try {
      final url = await pickKitchenImage(context, 'dishes', _id.text.trim());
      if (url != null && mounted) setState(() => _d.image = url);
    } catch (e) {
      if (mounted) setState(() => problem = explain(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _priceValue;
    final priceNote = _price.text.isEmpty ? null : checkPrice(p);
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Новое блюдо' : (_d.name.ru.isEmpty ? _d.id : _d.name.ru))),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
        ImageHero(
          image: _d.image,
          emoji: _d.emoji,
          title: 'Картинка блюда',
          sub: 'тарелка без фона, ракурс кухни · нажмите, чтобы ${_d.image.isEmpty ? 'выбрать' : 'заменить'}',
          busy: _uploading,
          onTap: _pick,
        ),
        if (_isNew) ...[
          const FieldLabel('Код'),
          TextField(
            controller: _id,
            onChanged: (_) => setState(() => _idTouched = true),
            decoration: const InputDecoration(hintText: 'латиницей, например rice_porridge'),
          ),
        ],
        const FieldLabel('Название'),
        NamesFields(ctrls: _names, onChanged: _namesChanged),
        const FieldLabel('Описание · необязательно'),
        NamesFields(ctrls: _desc, small: true),
        const FieldLabel('Цена и сытость'),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixText: '🪙 ',
                suffixText: priceNote == null ? 'без 4' : null,
                suffixStyle: const TextStyle(color: C.green, fontWeight: FontWeight.w700, fontSize: 12),
                errorText: priceNote,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: TextField(
              controller: _food,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(prefixText: '🍽 +', suffixText: '%'),
            ),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Text('КП 8.2: цена 5–15 монет', style: TextStyle(fontSize: 12, color: C.muted)),
        ),
        const FieldLabel('Любимое у характеров'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in traits)
            GestureDetector(
              onTap: () => setState(() => _d.likes.contains(t) ? _d.likes.remove(t) : _d.likes.add(t)),
              child: Tag(traitShort(t), tone: _d.likes.contains(t) ? TagTone.blue : TagTone.plain, size: 12.5),
            ),
        ]),
        const SizedBox(height: 8),
        ToggleLine('На кухне в игре',
            value: !_d.hidden, onChanged: saving ? null : (v) => setState(() => _d.hidden = !v)),
        if (problem != null) ErrorNote(problem!),
        const SizedBox(height: 12),
        Row(children: [
          if (!_isNew && !_d.hidden) ...[
            Expanded(child: BigButton('Убрать из игры', onTap: saving ? null : _hide)),
            const SizedBox(width: 8),
          ],
          Expanded(child: BigButton(saving ? 'Сохраняю…' : 'Сохранить', primary: true, onTap: saving ? null : _save)),
        ]),
        if (!_isNew && _d.hidden) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: saving ? null : _delete,
            child: const Text('Удалить совсем', style: TextStyle(color: C.red)),
          ),
        ],
      ]),
    );
  }
}

String traitShort(String t) => switch (t) {
  'active' => '⚡ Активный',
  'curious' => '🔍 Любознательный',
  'affectionate' => '💗 Ласковый',
  'calm' => '🌿 Спокойный',
  'independent' => '🦊 Самостоятельный',
  'reserved' => '🌙 Сдержанный',
  _ => t,
};

// --- Рецепт ------------------------------------------------------------------

class RecipeEditScreen extends StatefulWidget {
  const RecipeEditScreen({super.key, required this.kitchen, this.index});
  final Kitchen kitchen;
  final int? index;

  @override
  State<RecipeEditScreen> createState() => _RecipeEditScreenState();
}

class _RecipeEditScreenState extends State<RecipeEditScreen> with KitchenSaver {
  // Продукт, заведённый прямо отсюда, уже сохранён на сервере — дальше
  // работаем с кухней, которую вернул сервер.
  late Kitchen _base = widget.kitchen;
  late final KRecipe _r = widget.index == null ? KRecipe.blank() : widget.kitchen.recipes[widget.index!].copy();
  late final _names = namesCtrls(_r.name);
  late final _id = TextEditingController(text: _r.id);
  late final _reward = TextEditingController(text: '${_r.reward}');
  late final _food = TextEditingController(text: fmtNum(_r.food));
  bool _idTouched = false;
  bool _uploading = false;
  bool _changedBase = false;

  bool get _isNew => widget.index == null;

  Iterable<String> get _otherIds => [
    for (var i = 0; i < _base.recipes.length; i++)
      if (i != widget.index) _base.recipes[i].id,
  ];

  void _namesChanged() {
    if (_isNew && !_idTouched) _id.text = suggestId(_names['en']!.text, _otherIds);
    setState(() {});
  }

  KRecipe _collect() => _r
    ..id = _id.text.trim()
    ..name = namesOf(_names)
    ..reward = int.tryParse(_reward.text) ?? 0
    ..food = num.tryParse(_food.text.replaceAll(',', '.')) ?? 0;

  Kitchen _with(KRecipe r) {
    final next = _base.copy();
    if (_isNew) {
      next.recipes.add(r);
    } else {
      next.recipes[widget.index!] = r;
    }
    return next;
  }

  Future<void> _save() async {
    final r = _collect();
    final own = checkRecipe(r, _otherIds, _base.ingredients.map((i) => i.id));
    if (own != null) {
      setState(() => problem = own);
      return;
    }
    await saveKitchen(_with(r), done: _isNew ? '«${r.name.ru}» в рецептах' : 'Рецепт сохранён');
  }

  Future<void> _hide() async {
    if (!await confirm(context, 'Убрать из игры?',
        '«${_r.name.ru}» пропадёт из готовки у всех игроков. Вернуть можно здесь же.', 'Убрать')) {
      return;
    }
    await saveKitchen(_with(_collect()..hidden = true), done: '«${_r.name.ru}» убран из готовки');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Удалить совсем?',
        '«${_r.name.ru}» исчезнет из списка рецептов. Игроки его больше не увидят, вернуть можно только заново.',
        'Удалить')) {
      return;
    }
    final next = _base.copy()..recipes.removeAt(widget.index!);
    await saveKitchen(next, done: '«${_r.name.ru}» удалён');
  }

  Future<void> _pick() async {
    setState(() => _uploading = true);
    try {
      final url = await pickKitchenImage(context, 'recipes', _id.text.trim());
      if (url != null && mounted) setState(() => _r.image = url);
    } catch (e) {
      if (mounted) setState(() => problem = explain(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _addTo({required bool decoy}) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17181D),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => IngredientPicker(kitchen: _base, recipe: _r, decoy: decoy),
    );
    if (picked == null || !mounted) return;
    var id = picked;
    if (picked == IngredientPicker.newOne) {
      final saved = await Navigator.of(context).push<Kitchen>(
        MaterialPageRoute(builder: (_) => IngredientEditScreen(kitchen: _base)),
      );
      if (saved == null || !mounted) return;
      final fresh = saved.ingredients.where((i) => _base.ingredient(i.id) == null).toList();
      setState(() {
        _base = saved;
        _changedBase = true;
      });
      if (fresh.isEmpty) return;
      id = fresh.first.id;
    }
    setState(() {
      problem = null;
      (decoy ? _r.decoys : _r.steps).add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = _base;
    final composition = checkComposition(_r, k.ingredients.map((i) => i.id));
    return PopScope(
      canPop: !_changedBase,
      onPopInvokedWithResult: (didPop, _) {
        // Продукт уже добавлен на сервере — вернуть свежую кухню списку.
        if (!didPop) Navigator.of(context).pop(_base);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'Новый рецепт' : (_r.name.ru.isEmpty ? _r.id : _r.name.ru))),
        body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
          ImageHero(
            image: _r.image,
            emoji: _r.emoji,
            title: [_names['zh']!.text, _names['en']!.text].where((s) => s.trim().isNotEmpty).join(' · ').ifEmpty('Картинка рецепта'),
            sub: 'готовое блюдо на столе · нажмите, чтобы ${_r.image.isEmpty ? 'выбрать' : 'заменить'}',
            busy: _uploading,
            onTap: _pick,
          ),
          if (_isNew) ...[
            const FieldLabel('Код'),
            TextField(
              controller: _id,
              onChanged: (_) => setState(() => _idTouched = true),
              decoration: const InputDecoration(hintText: 'латиницей, например rice_porridge'),
            ),
          ],
          const FieldLabel('Название'),
          NamesFields(ctrls: _names, onChanged: _namesChanged),
          const FieldLabel('Сложность, награда, сытость'),
          Row(children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: C.card,
                border: Border.all(color: C.line),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stars(_r.difficulty, size: 20, onTap: (n) => setState(() => _r.difficulty = n)),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: TextField(
                controller: _reward,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(prefixText: '+', suffixText: '🪙'),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: TextField(
                controller: _food,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(prefixText: '🍽 +', suffixText: '%'),
              ),
            ),
          ]),
          FieldLabel('Шаги по порядку · ${_r.steps.length}'),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => setState(() => _r.steps.insert(to, _r.steps.removeAt(from))),
            children: [
              for (var n = 0; n < _r.steps.length; n++)
                _StepRow(
                  key: ValueKey('step-${_r.steps[n]}'),
                  index: n,
                  ingredient: k.ingredient(_r.steps[n]),
                  id: _r.steps[n],
                  onRemove: () => setState(() => _r.steps.removeAt(n)),
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _AddChip('＋ Добавить шаг', onTap: () => _addTo(decoy: false)),
          ),
          const FieldLabel('Лишние продукты · обманки'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in _r.decoys)
              _IngChip(
                ingredient: k.ingredient(d),
                id: d,
                onRemove: () => setState(() => _r.decoys.remove(d)),
              ),
            _AddChip('＋', onTap: () => _addTo(decoy: true)),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 4),
            child: Text(
              composition == null
                  ? '✓ На столе будет ${_r.onTable} ${plural(_r.onTable, 'продукт', 'продукта', 'продуктов')}. '
                      'Порядок — как выше, перетаскивайте ≡.'
                  : '✕ $composition',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: composition == null ? C.green : C.red),
            ),
          ),
          ToggleLine('В готовке в игре',
              value: !_r.hidden, onChanged: saving ? null : (v) => setState(() => _r.hidden = !v)),
          if (problem != null) ErrorNote(problem!),
          const SizedBox(height: 12),
          Row(children: [
            if (!_isNew && !_r.hidden) ...[
              Expanded(child: BigButton('Убрать из игры', onTap: saving ? null : _hide)),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: BigButton(saving ? 'Сохраняю…' : 'Сохранить рецепт', primary: true, onTap: saving ? null : _save),
            ),
          ]),
          if (!_isNew && _r.hidden) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: saving ? null : _delete,
              child: const Text('Удалить совсем', style: TextStyle(color: C.red)),
            ),
          ],
        ]),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => trim().isEmpty ? other : this;
}

class _StepRow extends StatelessWidget {
  const _StepRow({super.key, required this.index, required this.ingredient, required this.id, required this.onRemove});
  final int index;
  final KIngredient? ingredient;
  final String id;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 5),
    padding: const EdgeInsets.fromLTRB(6, 5, 4, 5),
    decoration: BoxDecoration(
      color: C.card,
      border: Border.all(color: C.line),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(children: [
      Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: C.blueBg, shape: BoxShape.circle),
        child: Text('${index + 1}', style: const TextStyle(color: C.blue, fontSize: 12.5, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(width: 9),
      SizedBox(width: 36, height: 36, child: KitchenImage(ingredient?.image ?? '', emoji: ingredient?.emoji ?? '')),
      const SizedBox(width: 9),
      Expanded(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: ingredient?.name.ru ?? '$id (нет в продуктах)'),
            if (ingredient != null)
              TextSpan(
                text: '  ${ingredient!.name['zh']}',
                style: const TextStyle(color: C.muted, fontWeight: FontWeight.w500, fontSize: 12),
              ),
          ]),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      ReorderableDragStartListener(
        index: index,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text('≡', style: TextStyle(color: C.dim, fontSize: 18)),
        ),
      ),
      GestureDetector(
        onTap: onRemove,
        child: const Padding(
          padding: EdgeInsets.fromLTRB(4, 6, 6, 6),
          child: Text('✕', style: TextStyle(color: C.dim, fontSize: 14)),
        ),
      ),
    ]),
  );
}

class _IngChip extends StatelessWidget {
  const _IngChip({required this.ingredient, required this.id, required this.onRemove});
  final KIngredient? ingredient;
  final String id;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onRemove,
    child: Container(
      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
      decoration: BoxDecoration(
        color: C.card,
        border: Border.all(color: const Color(0xFF6B2A2E)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 26, height: 26, child: KitchenImage(ingredient?.image ?? '', emoji: ingredient?.emoji ?? '')),
        const SizedBox(width: 5),
        Text('${ingredient?.name.ru ?? id} ✕', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      ]),
    ),
  );
}

class _AddChip extends StatelessWidget {
  const _AddChip(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: C.card,
        border: Border.all(color: const Color(0xFF4A4B57)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.blue)),
    ),
  );
}

/// Нижняя шторка: все продукты сеткой (макет, экран 6). Уже в шагах —
/// блеклые с номером шага; для обманки нельзя взять и то, что уже в
/// обманках. Последняя клетка — «＋ Новый продукт».
class IngredientPicker extends StatelessWidget {
  const IngredientPicker({super.key, required this.kitchen, required this.recipe, required this.decoy});
  final Kitchen kitchen;
  final KRecipe recipe;
  final bool decoy;

  static const newOne = '__new__';

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: const Color(0xFF3A3B44), borderRadius: BorderRadius.circular(3)),
            ),
          ),
          Text(decoy ? 'Добавить обманку' : 'Добавить шаг ${recipe.steps.length + 1}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            'Продукты из игры · ${kitchen.ingredients.length}. Уже в рецепте — с номером шага.',
            style: const TextStyle(fontSize: 12, color: C.muted),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: GridView.count(
              shrinkWrap: true,
              crossAxisCount: 4,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              childAspectRatio: 0.86,
              children: [
                for (final i in kitchen.ingredients)
                  IngredientCell(
                    ingredient: i,
                    badge: recipe.steps.contains(i.id) ? '${recipe.steps.indexOf(i.id) + 1}' : null,
                    disabled: recipe.steps.contains(i.id) || (decoy && recipe.decoys.contains(i.id)),
                    onTap: () => Navigator.pop(context, i.id),
                  ),
                GestureDetector(
                  onTap: () => Navigator.pop(context, newOne),
                  child: Container(
                    decoration: BoxDecoration(
                      color: C.card,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: const Color(0xFF4A4B57)),
                    ),
                    alignment: Alignment.center,
                    child: const Text('＋\nНовый\nпродукт',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: C.blue, fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.25)),
                  ),
                ),
              ],
            ),
          ),
        ]),
      ),
    ),
  );
}

// --- Продукт -----------------------------------------------------------------

class IngredientEditScreen extends StatefulWidget {
  const IngredientEditScreen({super.key, required this.kitchen, this.index});
  final Kitchen kitchen;
  final int? index;

  @override
  State<IngredientEditScreen> createState() => _IngredientEditScreenState();
}

class _IngredientEditScreenState extends State<IngredientEditScreen> with KitchenSaver {
  late final KIngredient _i =
      widget.index == null ? KIngredient.blank() : widget.kitchen.ingredients[widget.index!].copy();
  late final _names = namesCtrls(_i.name);
  late final _id = TextEditingController(text: _i.id);
  late final _emoji = TextEditingController(text: _i.emoji);
  bool _idTouched = false;
  bool _uploading = false;

  bool get _isNew => widget.index == null;

  Iterable<String> get _otherIds => [
    for (var n = 0; n < widget.kitchen.ingredients.length; n++)
      if (n != widget.index) widget.kitchen.ingredients[n].id,
  ];

  void _namesChanged() {
    if (_isNew && !_idTouched) _id.text = suggestId(_names['en']!.text, _otherIds);
    setState(() {});
  }

  Future<void> _save() async {
    final i = _i
      ..id = _id.text.trim()
      ..name = namesOf(_names)
      ..emoji = _emoji.text.trim();
    final own = checkIngredient(i, _otherIds);
    if (own != null) {
      setState(() => problem = own);
      return;
    }
    final next = widget.kitchen.copy();
    if (_isNew) {
      next.ingredients.add(i);
    } else {
      next.ingredients[widget.index!] = i;
    }
    await saveKitchen(next, done: _isNew ? '«${i.name.ru}» в продуктах' : 'Сохранено');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Удалить продукт?', '«${_i.name.ru}» исчезнет из списка продуктов.', 'Удалить')) {
      return;
    }
    final next = widget.kitchen.copy()..ingredients.removeAt(widget.index!);
    await saveKitchen(next, done: '«${_i.name.ru}» удалён');
  }

  Future<void> _pick() async {
    setState(() => _uploading = true);
    try {
      final url = await pickKitchenImage(context, 'ingredients', _id.text.trim());
      if (url != null && mounted) setState(() => _i.image = url);
    } catch (e) {
      if (mounted) setState(() => problem = explain(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usedIn = _isNew ? <KRecipe>[] : widget.kitchen.usingIngredient(_i.id);
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Новый продукт' : (_i.name.ru.isEmpty ? _i.id : _i.name.ru))),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 30), children: [
        ImageHero(
          image: _i.image,
          emoji: _emoji.text,
          title: 'Картинка продукта',
          sub: 'без фона, как продукты под столом · нажмите, чтобы ${_i.image.isEmpty ? 'выбрать' : 'заменить'}',
          busy: _uploading,
          onTap: _pick,
        ),
        if (_isNew) ...[
          const FieldLabel('Код'),
          TextField(
            controller: _id,
            onChanged: (_) => setState(() => _idTouched = true),
            decoration: const InputDecoration(hintText: 'латиницей, например rice'),
          ),
        ],
        const FieldLabel('Название'),
        NamesFields(ctrls: _names, onChanged: _namesChanged),
        const FieldLabel('Значок · необязательно'),
        TextField(
          controller: _emoji,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'эмодзи, если картинка не загрузится'),
        ),
        if (!_isNew) ...[
          const FieldLabel('В рецептах'),
          Text(
            usedIn.isEmpty ? 'Ни в одном рецепте' : usedIn.map((r) => r.name.ru).join(', '),
            style: const TextStyle(fontSize: 14, color: C.muted, height: 1.4),
          ),
        ],
        if (problem != null) ErrorNote(problem!),
        const SizedBox(height: 14),
        BigButton(saving ? 'Сохраняю…' : 'Сохранить', primary: true, onTap: saving ? null : _save),
        if (!_isNew) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: saving || usedIn.isNotEmpty ? null : _delete,
            child: Text(
              usedIn.isEmpty ? 'Удалить продукт' : 'Удалить нельзя — продукт в рецептах',
              style: TextStyle(color: usedIn.isEmpty ? C.red : C.dim),
            ),
          ),
        ],
      ]),
    );
  }
}
