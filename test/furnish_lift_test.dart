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
/// ковра всё ещё под лентой, рамка ковра — под рамками игрушек.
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

  ({double lift, Map<RoomSlot, SlotBox> boxes, Set<RoomSlot> framed}) lifted(
    Size screen,
    ShopItem? held, {
    double topInset = 0,
  }) {
    final framed = framedSlots(
      game,
      RoomKind.nursery,
      hint: true,
      picked: held,
    );
    final boxes = shownSlotBoxes(game, RoomKind.nursery, framed: framed);
    final frame = RoomFrame.of(
      screen,
      RoomKind.nursery,
      tablet: screen.width >= 600,
    ).rect;
    final lift = furnishLift(
      boxes: [
        for (final MapEntry(key: slot, value: box) in boxes.entries)
          if (held == null || slot.takes(held)) box,
      ],
      frame: frame,
      barTop: screen.height - bar,
      topInset: topInset,
    );
    return (lift: lift, boxes: boxes, framed: framed);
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

  test('без вещи в руках: верх целиком, низ — сколько поместится', () {
    for (final screen in screens) {
      final it = lifted(screen, null);
      final frame = RoomFrame.of(
        screen,
        RoomKind.nursery,
        tablet: screen.width >= 600,
      ).rect;
      final barTop = screen.height - bar;
      // Все девять рамок вместе выше свободного места над лентой на
      // маленьком телефоне и планшете — верх важнее (заказчик 10.10):
      // картины и полку снизу не достать, а нижняя рамка ковра всё равно
      // видна больше чем наполовину. На большом телефоне — целиком.
      final fits = screen == const Size(430, 932);
      for (final slot in it.framed) {
        final r = onScreen(it.boxes[slot]!, frame, it.lift);
        expect(r.top, greaterThanOrEqualTo(0), reason: '$screen ${slot.id}');
        if (fits) {
          expect(
            r.bottom,
            lessThanOrEqualTo(barTop),
            reason: '$screen ${slot.id}',
          );
        } else {
          expect(
            r.top + r.height / 2,
            lessThanOrEqualTo(barTop),
            reason: '$screen ${slot.id}: видна хотя бы половина',
          );
        }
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
      final boxes = shownSlotBoxes(game, RoomKind.nursery, framed: framed);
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
}
