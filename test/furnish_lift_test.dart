import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/item_metrics.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/game/room_slots.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/widgets/room_slot_layer.dart';

/// Обустройство: комната приподнимается над лентой (заказчик 10.10), место
/// видно целиком, рамки мест не налезают друг на друга (06.12, U-51).
///
/// На iPhone место ковра лежало под лентой обустройства — ни рамки, ни
/// самого ковра не видно, заменить ковёр было нечем; 06.12 — нижняя треть
/// ковра всё ещё под лентой, рамка ковра — под рамками игрушек. Проверка
/// исправления: пока вещь не выбрана, на 375×667 и 820×1180 рамка ковра
/// всё ещё на треть-половину под лентой — все девять мест сразу не
/// помещаются, и рамки пустых мест теперь уступают ленте.
void main() {
  late BearController bear;
  late GameState game;

  // Экраны стенда пользовательского теста (06.12): высота ленты
  // обустройства — 236 (две строки названий, U-49; `furnish_bar_test`).
  const screens = [Size(375, 667), Size(430, 932), Size(820, 1180)];
  const bar = 236.0;

  setUp(() {
    bear = BearController();
    game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
      owned: {'rug', 'rug_cloud', 'pic_bear', 'cubes', 'teddy'},
      placed: const {},
    );
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  Rect onScreen(SlotBox b, Rect frame, double lift) => Rect.fromLTWH(
    frame.left + b.left * frame.width,
    frame.top + b.top * frame.height - lift,
    b.width * frame.width,
    b.height * frame.height,
  );

  /// Как считает главный экран: подъём — по рамкам без ленты, затем рамки
  /// пустых мест уступают ленте ([furnishVisibleBottom]).
  ({double lift, Map<RoomSlot, SlotBox> boxes, Set<RoomSlot> framed}) lifted(
    Size screen,
    ShopItem? held, {
    double topInset = 0,
    double barHeight = bar,
  }) {
    final framed = framedSlots(
      game,
      RoomKind.nursery,
      hint: true,
      picked: held,
    );
    final raw = shownSlotBoxes(game, RoomKind.nursery, framed: framed);
    final frame = RoomFrame.of(
      screen,
      RoomKind.nursery,
      tablet: screen.width >= 600,
    ).rect;
    final barTop = screen.height - barHeight;
    final lift = furnishLift(
      boxes: [
        for (final MapEntry(key: slot, value: box) in raw.entries)
          if (held == null || slot.takes(held)) box,
      ],
      frame: frame,
      barTop: barTop,
      topInset: topInset,
    );
    final boxes = shownSlotBoxes(
      game,
      RoomKind.nursery,
      framed: framed,
      visibleBottom: furnishVisibleBottom(
        frame: frame,
        barTop: barTop,
        lift: lift,
      ),
    );
    return (lift: lift, boxes: boxes, framed: framed);
  }

  void noOverlaps(
    Map<RoomSlot, SlotBox> boxes,
    Set<RoomSlot> framed,
    String what,
  ) {
    final list = framed.toList();
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        final a = boxes[list[i]]!;
        final b = boxes[list[j]]!;
        final overlap =
            a.left < b.left + b.width &&
            b.left < a.left + a.width &&
            a.top < b.top + b.height &&
            b.top < a.top + a.height;
        expect(
          overlap,
          isFalse,
          reason: '$what: ${list[i].id} и ${list[j].id}',
        );
      }
    }
  }

  test('ковёр в руках: место ковра видно целиком над лентой', () {
    for (final screen in screens) {
      final it = lifted(screen, ItemCatalog.byId('rug_cloud'));
      final frame = RoomFrame.of(
        screen,
        RoomKind.nursery,
        tablet: screen.width >= 600,
      ).rect;
      final rug = slotById('nursery.rug')!;
      final r = onScreen(it.boxes[rug]!, frame, it.lift);
      expect(
        r.bottom,
        lessThanOrEqualTo(screen.height - bar),
        reason: '$screen',
      );
      expect(r.top, greaterThanOrEqualTo(0), reason: '$screen');
    }
  });

  test('картина в руках: комната стоит на месте', () {
    for (final screen in screens) {
      expect(lifted(screen, ItemCatalog.byId('pic_bear')).lift, 0);
    }
  });

  test('без вещи в руках: все рамки целиком между верхом и лентой', () {
    // Все девять мест сразу выше свободного места над лентой на маленьком
    // телефоне и планшете: комната поднята, насколько пускает верх
    // (заказчик 10.10: «верх важнее»), а рамки пустых мест укорачиваются
    // до части над лентой (U-51). Ленты: 224 — стенд 06.12 на телефоне,
    // 236 — две строки названий, 266 — планшет; статус-бар 0 и 20.
    for (final screen in screens) {
      for (final barHeight in const [224.0, 236.0, 266.0]) {
        if (screen.width < 600 && barHeight > 236) continue;
        for (final topInset in const [0.0, 20.0]) {
          final it = lifted(
            screen,
            null,
            topInset: topInset,
            barHeight: barHeight,
          );
          final frame = RoomFrame.of(
            screen,
            RoomKind.nursery,
            tablet: screen.width >= 600,
          ).rect;
          final barTop = screen.height - barHeight;
          final where = '$screen лента $barHeight статус-бар $topInset';
          expect(it.framed.length, slotsOf(RoomKind.nursery).length);
          for (final slot in it.framed) {
            final r = onScreen(it.boxes[slot]!, frame, it.lift);
            expect(
              r.top,
              greaterThanOrEqualTo(topInset),
              reason: '$where ${slot.id}',
            );
            expect(
              r.bottom,
              lessThanOrEqualTo(barTop + 1e-6),
              reason: '$where ${slot.id}: под лентой',
            );
            // Рамка не превращается в полоску: в неё попадает палец.
            expect(
              r.height,
              greaterThanOrEqualTo(44),
              reason: '$where ${slot.id}: высота',
            );
            expect(
              r.width,
              greaterThanOrEqualTo(44),
              reason: '$where ${slot.id}: ширина',
            );
          }
          noOverlaps(it.boxes, it.framed, where);
        }
      }
    }
  });

  test('ковёр убрали из обставленной комнаты: его рамка над лентой', () {
    // Новым игрокам сервер ставит вещи сразу (06.12) — пустые рамки
    // появляются, когда вещи убирают.
    game
      ..placeInSlot('nursery.toy_left', 'cubes')
      ..placeInSlot('nursery.toy_right', 'teddy')
      ..placeInSlot('nursery.wall_pic_left', 'pic_bear');
    for (final screen in screens) {
      for (final topInset in const [0.0, 20.0]) {
        final it = lifted(screen, null, topInset: topInset);
        final frame = RoomFrame.of(
          screen,
          RoomKind.nursery,
          tablet: screen.width >= 600,
        ).rect;
        final rug = slotById('nursery.rug')!;
        expect(it.framed, contains(rug));
        expect(it.framed, isNot(contains(slotById('nursery.toy_left'))));
        final r = onScreen(it.boxes[rug]!, frame, it.lift);
        expect(
          r.bottom,
          lessThanOrEqualTo(screen.height - bar + 1e-6),
          reason: '$screen $topInset',
        );
        expect(r.height, greaterThanOrEqualTo(44), reason: '$screen $topInset');
        noOverlaps(it.boxes, it.framed, '$screen $topInset');
      }
    }
  });

  test('рамки мест не налезают друг на друга (U-51)', () {
    void check(String what) {
      final framed = framedSlots(
        game,
        RoomKind.nursery,
        hint: true,
        picked: null,
      );
      noOverlaps(
        shownSlotBoxes(game, RoomKind.nursery, framed: framed),
        framed,
        what,
      );
      for (final screen in screens) {
        final it = lifted(screen, null);
        noOverlaps(it.boxes, it.framed, '$what, $screen над лентой');
      }
    }

    // Новый игрок: все девять мест пусты.
    expect(
      framedSlots(game, RoomKind.nursery, hint: true).length,
      slotsOf(RoomKind.nursery).length,
    );
    check('пустая комната');
    // Игрушки на месте — рамка ковра не ложится и на них.
    game
      ..placeInSlot('nursery.toy_left', 'cubes')
      ..placeInSlot('nursery.toy_right', 'teddy');
    check('игрушки стоят');
  });

  test('рамка ковра уступает игрушкам, но остаётся широкой', () {
    final framed = framedSlots(game, RoomKind.nursery, hint: true);
    final boxes = shownSlotBoxes(game, RoomKind.nursery, framed: framed);
    final rug = boxes[slotById('nursery.rug')!]!;
    final hint = boxOfHint(slotById('nursery.rug')!);
    expect(rug.width, moreOrLessEquals(hint.width, epsilon: 1e-9));
    expect(rug.height, greaterThan(0.3 * hint.height));
    // Рамка стоящей вещи — низом на линии пола.
    for (final slot in framed.where((s) => s.fit == ItemFit.floor)) {
      final b = boxes[slot]!;
      final h = boxOfHint(slot);
      expect(
        b.top + b.height,
        greaterThanOrEqualTo(h.top + h.height - 0.15 * h.height - 1e-9),
        reason: slot.id,
      );
    }
  });

  test('без обустройства рамки не режутся', () {
    final boxes = shownSlotBoxes(game, RoomKind.nursery);
    for (final slot in slotsOf(RoomKind.nursery)) {
      expect(boxes[slot], boxOfHint(slot), reason: slot.id);
    }
  });

  test('всё помещается — лента рамки не трогает', () {
    // Большой телефон: все девять мест над лентой целиком, рамки — те же,
    // что без ленты.
    const screen = Size(430, 932);
    final it = lifted(screen, null);
    final framed = framedSlots(game, RoomKind.nursery, hint: true);
    final free = shownSlotBoxes(game, RoomKind.nursery, framed: framed);
    for (final slot in framed) {
      expect(it.boxes[slot], free[slot], reason: slot.id);
    }
  });
}
