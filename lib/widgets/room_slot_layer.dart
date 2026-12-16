import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../game/game_state.dart';
import '../game/hit_mask.dart';
import '../game/item_metrics.dart';
import '../game/item_shapes.dart';
import '../game/photo_frame.dart';
import '../game/play_toy.dart';
import '../game/room_kind.dart';
import '../game/room_render.dart';
import '../game/room_slots.dart';
import '../game/shop_items.dart';
import '../l10n/catalog_l10n.dart';
import '../l10n/l10n.dart';
import '../game/room_camera.dart';
import '../theme/app_colors.dart';
import 'item_picture.dart';
import 'photo_frame_picture.dart';
import 'play_scene.dart';

/// По какую сторону от мишки лежит место.
enum SlotDepth {
  /// Дальше мишки: задняя стена, стены, дальняя половина пола.
  behind,

  /// Ближе мишки: коврик и игрушки переднего плана.
  front,
}

/// Считается по линии пола места, а не по полю `depth`.
///
/// `depth` — порядок отрисовки внутри захода (ковёр рисуется первым, потому
/// что на нём стоят), а глубину в комнате задаёт то, на какой линии пола
/// вещь стоит. Линия, на которой стоит мишка, у каждой комнаты своя: она
/// зависит от того, чем эта комната снята. Настенное всегда позади: стена
/// дальше всего.
SlotDepth slotDepth(RoomSlot slot) =>
    slot.fit == ItemFit.wall || slot.y <= cameraOf(slot.room).standLine
    ? SlotDepth.behind
    : SlotDepth.front;

/// Показывать ли пунктирные рамки пустых мест.
///
/// Выключено по просьбе заказчика 20.09: «убери эти квадраты подсказки, куда
/// можно добавить мебель, пока спрячь — не удаляй». Спрятана только
/// подсветка: места остаются на своих координатах и по-прежнему нажимаются,
/// поэтому обставить комнату можно и сейчас, просто без пунктира на виду.
/// Вернуть — поменять на `true`.
const bool showSlotHints = false;

/// Вещь, которая стоит в месте и которую есть чем нарисовать.
///
/// Вещь без картинки нарисовать нечем: в комнате она не стоит, хотя в
/// сохранении может остаться — каталог держит такие позиции до отрисовки.
ShopItem? _standing(GameState game, RoomSlot slot) {
  final itemId = game.itemInSlot(slot.id);
  return itemId == null || metricsOf(itemId) == null
      ? null
      : ItemCatalog.byId(itemId);
}

/// Где место на кадре комнаты, в долях кадра.
///
/// Вещь, посчитанная в 3D на этом месте, лежит готовым слоем вместе со
/// своей тенью — ровно там, где её посчитали (room_render.dart). Размер
/// другой занятой вещи — её собственный, с поправкой на глубину; пустого
/// места — по тому, что здесь ожидается. Иначе рамка пустого места прыгала
/// бы в зависимости от того, что в неё поставят.
SlotBox slotBoxIn(GameState game, RoomSlot slot) {
  final item = _standing(game, slot);
  final render = item == null ? null : roomRenderOf(slot.id, item.id);
  if (render != null) {
    return (
      left: render.left,
      top: render.top,
      width: render.width,
      height: render.height,
    );
  }
  return item == null ? boxOfHint(slot) : boxOf(slot, item);
}

/// Какие места обведены пунктиром: в обустройстве ([hint]) — все пустые,
/// пока вещь не выбрана, а с вещью в руках — все места, куда она встанет
/// (занятые — пунктиром поверх стоящей вещи: тап заменит одно другим).
Set<RoomSlot> framedSlots(
  GameState game,
  RoomKind room, {
  required bool hint,
  ShopItem? picked,
}) {
  if (!hint) return const {};
  return {
    for (final slot in slotsOf(room))
      if (picked == null
          ? game.itemInSlot(slot.id) == null
          : slot.takes(picked))
        slot,
  };
}

/// Зазор между пунктирными рамками соседних мест, доля кадра.
const double _frameGap = 0.006;

/// Где места видны на кадре (доли кадра): занятое — вещь, пустое — его
/// рамка; рамки пустых мест из [framed] не налезают ни друг на друга, ни
/// на обведённые вещи, ни на ленту обустройства.
///
/// Заказчик 06.12 (U-51): в «Обставить» рамка ковра лежала под рамками
/// игрушек (игрушки стоят на ковре), комод — под рамкой угла, кресло —
/// под рамкой игрушки слева. Рамка — подсказка «сюда можно», размер она
/// обещает, а не форму (см. [boxOfHint]), поэтому большая рамка уступает
/// меньшей: от неё остаётся самая большая часть, свободная от соседей.
/// Стоящая вещь стоит на линии пола — её рамка снизу почти не режется
/// (не больше 15 % высоты); ковёр и стена режутся с любой стороны.
///
/// [visibleBottom] — низ видимой над лентой части кадра (доля кадра, см.
/// [furnishVisibleBottom]). Пока вещь не выбрана, все девять мест сразу
/// на маленьком телефоне и планшете над лентой не помещаются: комната
/// поднята, насколько пускает верх (заказчик 10.10: «верх важнее»), а
/// нижняя рамка ковра уходила под ленту. Теперь рамка пустого места,
/// как и под игрушками, уступает ленте — остаётся самая большая её часть
/// над лентой, место видно целиком (проверка исправления U-51). Лента
/// важнее правила 15 %: рамку стоящей вещи она режет снизу сколько нужно.
/// Ковёр при этом обычно встаёт между игрушками — там его середина, и
/// эта часть больше полоски под игрушками.
Map<RoomSlot, SlotBox> shownSlotBoxes(
  GameState game,
  RoomKind room, {
  Set<RoomSlot> framed = const {},
  double? visibleBottom,
}) {
  final slots = slotsOf(room);
  final boxes = {for (final slot in slots) slot: slotBoxIn(game, slot)};
  // Обведённая вещь не двигается — рамки уступают ей.
  final placed = <SlotBox>[
    for (final slot in framed)
      if (_standing(game, slot) != null) boxes[slot]!,
  ];
  final empty = [
    for (final slot in slots)
      if (framed.contains(slot) && _standing(game, slot) == null) slot,
  ]..sort((a, b) => _area(boxes[a]!).compareTo(_area(boxes[b]!)));
  for (final slot in empty) {
    final hint = boxes[slot]!;
    final floor = slot.fit == ItemFit.floor;
    final box =
        _clear(hint, placed, floor: floor, maxBottom: visibleBottom) ??
        _clear(hint, placed, floor: false, maxBottom: visibleBottom) ??
        _clear(hint, placed, floor: floor) ??
        hint;
    boxes[slot] = box;
    placed.add(box);
  }
  return boxes;
}

double _area(SlotBox b) => b.width * b.height;

bool _overlap(SlotBox a, SlotBox b) =>
    a.left < b.left + b.width - 1e-9 &&
    b.left < a.left + a.width - 1e-9 &&
    a.top < b.top + b.height - 1e-9 &&
    b.top < a.top + a.height - 1e-9;

/// Самая большая часть рамки [a], свободная от [others] (с зазором) и не
/// ниже [maxBottom]; `null` — такой части нет.
SlotBox? _clear(
  SlotBox a,
  List<SlotBox> others, {
  required bool floor,
  double? maxBottom,
}) {
  final hits = [
    for (final b in others)
      if (_overlap(a, b)) b,
  ];
  final aRight = a.left + a.width;
  final aBottom = a.top + a.height;
  final limit = maxBottom ?? double.infinity;
  final under = aBottom > limit + 1e-9;
  if (hits.isEmpty && !under) return a;
  final lefts = {a.left, for (final b in hits) b.left + b.width + _frameGap};
  final rights = {aRight, for (final b in hits) b.left - _frameGap};
  final tops = {a.top, for (final b in hits) b.top + b.height + _frameGap};
  final bottoms = {
    aBottom,
    for (final b in hits) b.top - _frameGap,
    if (under) limit,
  };
  SlotBox? best;
  var bestArea = 0.0;
  for (final l in lefts) {
    for (final r in rights) {
      for (final t in tops) {
        for (final bt in bottoms) {
          if (l < a.left || r > aRight || t < a.top || bt > aBottom) continue;
          if (r - l <= 0 || bt - t <= 0) continue;
          if (bt > limit + 1e-9) continue;
          if (floor && bt < aBottom - 0.15 * a.height) continue;
          final c = (left: l, top: t, width: r - l, height: bt - t);
          if (hits.any((b) => _overlap(c, b))) continue;
          if (_area(c) > bestArea) {
            best = c;
            bestArea = _area(c);
          }
        }
      }
    }
  }
  return best;
}

/// Запас между местом и краем ленты (или статус-бара), точки.
const double furnishMargin = 8;

/// Низ видимой над лентой части кадра комнаты (доля кадра) после подъёма
/// комнаты на [lift] ([furnishLift]): ниже — лента с краем [barTop] и
/// запасом [margin]. Граница для рамок пустых мест ([shownSlotBoxes]).
double furnishVisibleBottom({
  required Rect frame,
  required double barTop,
  required double lift,
  double margin = furnishMargin,
}) => (barTop - margin + lift - frame.top) / frame.height;

/// На сколько точек приподнять комнату, чтобы прямоугольники [boxes] (доли
/// кадра, см. [shownSlotBoxes]) были видны целиком над краем [barTop] —
/// лентой обустройства или панелью магазина.
///
/// Заказчик 10.10: место ковра лежит внизу, под лентой обустройства, — ни
/// рамки, ни самого ковра не видно, и заменить ковёр было нечем. Тогда
/// над лентой поднималась середина места; 06.12 (U-51) — нижняя треть
/// ковра всё ещё под лентой: теперь место видно целиком, с запасом
/// [margin]. То же для покупки в магазине (U-23): ковёр и игрушки вставали
/// под панелью. Самое верхнее не уходит под статус-бар ([topInset]) — если
/// на всё сразу высоты не хватает, верх важнее: картины и полку снизу не
/// достать вовсе; что под лентой осталось, рамки пустых мест отдают ленте
/// ([furnishVisibleBottom]). [frame] — кадр комнаты на экране.
double furnishLift({
  required Iterable<SlotBox> boxes,
  required Rect frame,
  required double barTop,
  required double topInset,
  double margin = furnishMargin,
}) {
  var need = 0.0;
  var room = double.infinity;
  for (final box in boxes) {
    final top = frame.top + box.top * frame.height;
    final bottom = frame.top + (box.top + box.height) * frame.height;
    need = math.max(need, bottom + margin - barTop);
    room = math.min(room, top - margin - topInset);
  }
  if (room == double.infinity) return 0;
  // Комнату только приподнимают, никогда не опускают: сцена обрезана по
  // своим границам, и сдвинутая вниз открыла бы над собой пустую полосу
  // (второй осмотр 01.12). Места на стене на планшете выводит из-под шапки
  // сам кадр — он срезан сначала снизу ([RoomCamera.tabletFloorCrop]).
  return need.clamp(0.0, math.max(0.0, room));
}

/// Комната по местам: что где стоит и куда можно поставить.
///
/// Слой один на обе задачи — занятые места и свободные, — потому что это
/// одно и то же множество мест, показанное по-разному. Держать их двумя
/// слоями значило бы дважды считать одну и ту же геометрию и однажды
/// разойтись в пикселе.
///
/// Свободные места подсвечиваются не все: пунктир по всей комнате прячет
/// мишку за собой. Сколько показывать — решает [hintLimit].
///
/// Слой рисуется в два захода — [SlotDepth.behind] под мишкой и
/// [SlotDepth.front] над ним. Один заход не годится: мишка стоит на трети
/// глубины комнаты, и вещи у задней стены должны быть за ним, а коврик и
/// корзина переднего плана — перед. Подсветка при этом считается по всем
/// местам сразу, иначе каждый заход подсветил бы свои три.
class RoomSlotLayer extends StatelessWidget {
  const RoomSlotLayer({
    super.key,
    required this.game,
    required this.room,
    required this.onTapItem,
    required this.onTapEmpty,
    this.depth = SlotDepth.front,
    this.hintLimit = 3,
    this.hint = false,
    this.picked,
    this.visibleBottom,
    this.play,
  });

  final GameState game;
  final RoomKind room;

  /// «Поиграть» (заказчик 12.12): игрушка у ковра, с которой играет мишка,
  /// подпрыгивает ([PlayDirector.toySlot]); `null` — сцены нет.
  final PlayDirector? play;

  /// Показывать ли свободные места. Постоянной подсветки в комнате нет —
  /// заказчик 20.09: «убери эти квадраты подсказки»; она включается только
  /// на время обустройства.
  final bool hint;

  /// Если вещь уже выбрана, подсвечиваются только места, которые её примут:
  /// кроватку некуда вешать на стену, и предлагать это место незачем.
  final ShopItem? picked;

  /// Какой заход рисуем: дальние места или ближние.
  final SlotDepth depth;

  /// Тап по стоящей вещи: открыть «убрать или заменить».
  final void Function(RoomSlot slot, ShopItem item) onTapItem;

  /// Тап по свободному месту: предложить, что сюда поставить.
  final ValueChanged<RoomSlot> onTapEmpty;

  final int hintLimit;

  /// Низ видимой над лентой обустройства части кадра (доля кадра,
  /// [furnishVisibleBottom]): рамки пустых мест ниже не опускаются (U-51).
  /// `null` — ленты нет.
  final double? visibleBottom;

  @override
  Widget build(BuildContext context) {
    final slots = slotsOf(room);

    // Подсвечиваются не все свободные места, а несколько — и не первые
    // попавшиеся.
    //
    // Порядок такой: сначала места, куда человеку есть что поставить прямо
    // сейчас, из уже купленного. Двенадцать бесплатных вещей (КП 10.8) не
    // должны лежать в инвентаре мёртвым грузом, и первое действие в комнате
    // должно быть бесплатным и мгновенным.
    //
    // Дальше крупное вперёд мелкого: комнату делает кроватка, а не картинка
    // на стене. Три подсвеченные рамки под картины в пустой комнате
    // показывают, что обставлять нечем, — ровно обратное тому, что нужно.
    final empty =
        [
          for (final slot in slots)
            if (game.itemInSlot(slot.id) == null) slot,
        ]..sort((a, b) {
          final hasA = _hasItemFor(game, a);
          final hasB = _hasItemFor(game, b);
          if (hasA != hasB) return hasA ? -1 : 1;
          return b.metres.compareTo(a.metres);
        });
    // В обустройстве лимит не нужен: человек пришёл ставить вещи и должен
    // видеть все места сразу. Лимит был про подсказку «попробуй сюда» на
    // обычном экране, а это другой разговор.
    final hinted = hint ? empty.toSet() : empty.take(hintLimit).toSet();
    // Рамки — те же, что считает подъём комнаты ([furnishLift]): не
    // налезают друг на друга и не уходят под ленту (U-51).
    final framed = framedSlots(game, room, hint: hint, picked: picked);
    final boxes = shownSlotBoxes(
      game,
      room,
      framed: framed,
      visibleBottom: visibleBottom,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;

        return Stack(
          children: [
            for (final slot in slots)
              if (slotDepth(slot) == depth)
                _positioned(
                  slot: slot,
                  box: boxes[slot]!,
                  width: width,
                  height: height,
                  game: game,
                  hinted:
                      hint &&
                      (picked == null
                          ? hinted.contains(slot)
                          : slot.takes(picked!)),
                  // Места перекрываются: ковёр лежит под ногами почти во всю
                  // ширину, а поверх него — места игрушек, ближе к зрителю.
                  // Пока вещь в руках, чужое место не должно ловить тап:
                  // заказчик 21.09 жал в подсвеченную рамку ковра и получал
                  // «для этой вещи здесь нет места» — тап забирала игрушка.
                  deaf: picked != null && !slot.takes(picked!),
                  onTapItem: onTapItem,
                  onTapEmpty: onTapEmpty,
                  play: play?.toySlot == slot.id ? play : null,
                ),
          ],
        );
      },
    );
  }

  /// Есть ли у игрока купленная вещь, которую можно поставить в это место.
  static bool _hasItemFor(GameState game, RoomSlot slot) {
    for (final id in game.owned) {
      final item = ItemCatalog.byId(id);
      if (slot.takes(item) && game.slotOf(id) == null) return true;
    }
    return false;
  }

  static Widget _positioned({
    required RoomSlot slot,
    required SlotBox box,
    required double width,
    required double height,
    required GameState game,
    required bool hinted,
    required bool deaf,
    required void Function(RoomSlot, ShopItem) onTapItem,
    required ValueChanged<RoomSlot> onTapEmpty,
    PlayDirector? play,
  }) {
    final item = _standing(game, slot);
    final render = item == null ? null : roomRenderOf(slot.id, item.id);
    // Игрушка, с которой играет мишка: в прыжке — без тени, тень на полу.
    final toy = play == null || item == null
        ? null
        : playToyOf(slot.id, item.id);

    return Positioned(
      left: box.left * width,
      top: box.top * height,
      width: box.width * width,
      height: box.height * height,
      child: IgnorePointer(
        ignoring: deaf,
        child: item != null
            ? _FilledSlot(
                item: item,
                layer: render == null
                    ? null
                    : roomRenderAsset(slot.id, item.id),
                // Своё фото в окне рамки «мишка с сердцем» (п. 24, 16.12).
                photoWindow: render != null && item.id == PhotoFrame.itemId
                    ? PhotoFrame.layerWindow[slot.id]
                    : null,
                // Нажимается только сама вещь — не тень и не прозрачные
                // углы картинки (заказчик 09.10: нажатие по комоду
                // открывало кресло).
                shape: render != null ? render.hit : itemShapes[item.id],
                hop: toy == null
                    ? null
                    : (still) => PlayToyHop(
                        director: play!,
                        toy: toy,
                        toyAsset: playToyAsset(slot.id, item.id),
                        shadowAsset: playShadowAsset(slot.id, item.id),
                        still: still,
                      ),
                // Занятое место, куда выбранная вещь тоже встанет, обводится
                // пунктиром: иначе человек с кроваткой в руках не видит на
                // экране ни одной подсказки — единственное место, где она
                // помещается, уже занято комодом, — и упирается в тупик.
                replaceable: hinted,
                onTap: () => onTapItem(slot, item),
              )
            : hinted
            ? _EmptySlot(slot: slot, onTap: () => onTapEmpty(slot))
            // Неподсвеченное свободное место всё равно нажимается: человек,
            // который уже понял правило, не должен ждать, пока игра
            // соблаговолит подсветить именно это место.
            : _QuietSlot(onTap: () => onTapEmpty(slot)),
      ),
    );
  }
}

/// Стоящая вещь: картинка ровно того размера, каким вещь видна с этой
/// глубины.
class _FilledSlot extends StatelessWidget {
  const _FilledSlot({
    required this.item,
    required this.onTap,
    this.layer,
    this.shape,
    this.replaceable = false,
    this.hop,
    this.photoWindow,
  });

  final ShopItem item;

  /// Окно рамки в слое (доли слоя) и его скругление (доля ширины слоя):
  /// сюда встаёт своё фото игрока ([PhotoFrame]); `null` — вещь не рамка.
  final (Rect, double)? photoWindow;

  /// Игрушка в «Поиграть»: прыжок поверх прежней картинки ([PlayToyHop]).
  final Widget Function(Widget still)? hop;

  /// Слой вещи, посчитанной в 3D на этом месте; `null` — картинка магазина.
  final String? layer;

  /// Где на картинке сама вещь; `null` — нажимается весь прямоугольник.
  final HitMask? shape;

  Widget _picture() {
    final Widget base = layer == null
        ? ItemPicture(item: item)
        : Image.asset(layer!, fit: BoxFit.fill, gaplessPlayback: true);
    final window = photoWindow;
    final still = window == null
        ? base
        : ValueListenableBuilder<File?>(
            valueListenable: PhotoFrame.photo,
            child: base,
            builder: (context, file, base) => file == null
                ? base!
                : LayoutBuilder(
                    builder: (context, c) {
                      final (rect, radius) = window;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          base!,
                          Positioned(
                            left: rect.left * c.maxWidth,
                            top: rect.top * c.maxHeight,
                            width: rect.width * c.maxWidth,
                            height: rect.height * c.maxHeight,
                            child: PhotoFramePicture(
                              key: ValueKey(file.path),
                              file: file,
                              radius: radius * c.maxWidth,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          );
    return hop == null ? still : hop!(still);
  }

  /// Сюда встанет и то, что сейчас в руках: тап заменит одно другим.
  final bool replaceable;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: shopItemName(context.l10n, item.id),
      child: _ShapeHit(
        mask: shape,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // Ни FittedBox, ни отступов: прямоугольник уже посчитан по
          // пропорциям самой картинки, и вещь занимает его целиком.
          child: replaceable
              ? CustomPaint(
                  foregroundPainter: _DashedFrame(fill: false),
                  child: _picture(),
                )
              : _picture(),
        ),
      ),
    );
  }
}

/// Нажимается только сама вещь: точка вне [mask] — прозрачное или тень —
/// уходит к тому, что лежит под вещью.
///
/// Заказчик 09.10: нажатие по комоду, ковру и полу у ног мишки открывало
/// кресло — прямоугольник его слоя вместе с тенью накрывал полкомнаты.
class _ShapeHit extends SingleChildRenderObjectWidget {
  const _ShapeHit({required this.mask, required super.child});

  final HitMask? mask;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderShapeHit(mask);

  @override
  void updateRenderObject(BuildContext context, _RenderShapeHit renderObject) {
    renderObject.mask = mask;
  }
}

class _RenderShapeHit extends RenderProxyBox {
  _RenderShapeHit(this.mask);

  HitMask? mask;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final shape = mask;
    if (shape != null &&
        !shape.contains(position.dx / size.width, position.dy / size.height)) {
      return false;
    }
    return super.hitTest(result, position: position);
  }
}

/// Подсвеченное свободное место: пунктир и плюс.
class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.slot, required this.onTap});

  final RoomSlot slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Нажимается вся рамка, а не «плюс» в её середине. Без этого палец
      // попадал в подсвеченное место и не попадал никуда: у рамки ковра
      // отзывались полтора сантиметра посередине.
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedFrame(),
        child: const Center(
          child: Icon(
            Icons.add_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Свободное место без подсветки: только площадь для касания.
class _QuietSlot extends StatelessWidget {
  const _QuietSlot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: const SizedBox.expand(),
    );
  }
}

/// Пунктирная рамка со скруглением.
///
/// Пунктир, а не сплошная линия и не заливка: сплошная читается как готовый
/// предмет, заливка — как пятно на полу. Прерывистая рамка во всех
/// интерфейсах означает одно — «здесь пусто, можно положить».
class _DashedFrame extends CustomPainter {
  _DashedFrame({this.fill = true});

  /// Подложка внутри рамки. У пустого места она нужна — рамка читается как
  /// свободное пятно; поверх стоящей вещи её нет, иначе вещь выцветает.
  final bool fill;

  static const double _dash = 5;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height).deflate(1),
      const Radius.circular(10),
    );

    if (fill) {
      canvas.drawRRect(
        rrect,
        Paint()..color = AppColors.surface.withValues(alpha: 0.35),
      );
    }

    final paint = Paint()
      ..color = AppColors.textSecondary.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    // Идём по контуру и выкладываем штрихи: рисовать пунктир по сторонам
    // прямоугольника нельзя — он сломается на скруглениях.
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + _dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedFrame old) => old.fill != fill;
}
