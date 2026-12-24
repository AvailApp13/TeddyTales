import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/item_groups.dart';
import 'package:teddy_tales/game/item_metrics.dart';
import 'package:teddy_tales/game/item_shapes.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/game/room_render.dart';
import 'package:teddy_tales/game/room_renders.dart';
import 'package:teddy_tales/game/room_slots.dart';
import 'package:teddy_tales/game/shop_items.dart';

/// Места в комнате (решение заказчика 18.09).
///
/// Проверяется обещание, которое слоты дают игроку: вещь не вылезает за
/// отведённое ей место, не стоит в двух местах разом и не пропадает, когда
/// её сменили другой.
void main() {
  late BearController bear;
  late GameState game;

  setUp(() {
    bear = BearController();
    game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
      owned: {'bed', 'armchair', 'rug', 'ball', 'pic_bear'},
      placed: const {},
    );
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  group('Разметка', () {
    test('у каждого места свой ключ', () {
      final ids = roomSlots.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test('обставляется одна детская', () {
      // Заказчик 21.09: «кухня и ванна остаются без таких решений, они
      // статичны; на кухне будет меняться только еда на столе при покупке,
      // спальня будет меняться от возраста». Расстановка — это про детскую,
      // остальные комнаты меняются сами и не игроком.
      final furnished = [
        for (final room in RoomKind.values)
          if (slotsOf(room).isNotEmpty) room,
      ];

      expect(furnished, [RoomKind.nursery]);
    });

    test('ни одна вещь не вылезает за видимую полосу кадра', () {
      // Кадр шире экрана: телефон вытянут сильнее картинки, и по краям она
      // срезается. Самый вытянутый ходовой экран (19.5:9) оставляет от кадра
      // 0.09–0.91 по ширине — за этой полосой вещь начнёт обрезаться.
      // Заказчик 20.09 поймал это первым: кресло-цветок ушло за левый край.
      //
      // Это про картинки-наклейки на плоской детской. В 3D-комнате вещь
      // ставится готовым слоем (room_render.dart) — его проверка ниже;
      // наклейки там — временно, до перевода вещи в 3D.
      for (final slot in nurseryFlatSlots) {
        for (final item in ItemCatalog.all.where(slot.takes)) {
          final box = boxOf(slot, item);
          expect(box.left, greaterThan(0.085), reason: '${slot.id}/${item.id}');
          expect(
            box.left + box.width,
            lessThan(0.915),
            reason: '${slot.id}/${item.id}',
          );
          expect(box.top, greaterThan(0.0), reason: '${slot.id}/${item.id}');
          expect(
            box.top + box.height,
            lessThan(1.0),
            reason: '${slot.id}/${item.id}',
          );
        }
      }
    });

    test('в 3D-комнате места и готовые слои — в кадре телефона', () {
      // Места размечены в 3D (docs/room-furniture-plan.md) так, чтобы вещи
      // стояли вокруг мишки и были видны на iPhone и Android.
      for (final slot in nursery3dSlots) {
        expect(slot.x, inInclusiveRange(0.09, 0.91), reason: slot.id);
        expect(slot.y, inInclusiveRange(0.15, 0.80), reason: slot.id);
      }
      for (final entry in roomRenders.entries) {
        final r = entry.value;
        expect(r.left, greaterThanOrEqualTo(0.0), reason: entry.key);
        expect(r.top, greaterThanOrEqualTo(0.0), reason: entry.key);
        expect(r.left + r.width, lessThanOrEqualTo(1.0), reason: entry.key);
        expect(r.top + r.height, lessThanOrEqualTo(1.0), reason: entry.key);
      }
    });

    test('место у окна — проекция 3D-места на глубине 3,40 м', () {
      // Заказчик 06.12 (U-24, U-54; макет 06.12, вариант А): кресла у окна
      // по росту мишки, место глубже — 3,30 → 3,40 м (tool/nursery3d/items.py,
      // SPOTS). Точка места — пол на этой глубине под серединой кресел
      // (x −1,434 м): u = 757 + 1300·x / y, v = 715 + 1300·0,7252 / y
      // (docs/nursery3d.md, разделы 1 и 4). До 06.12 точка стояла на 2,71 м
      // — ниже кресел на 25–48 px кадра.
      final slot = slotById('nursery.floor_left')!;
      expect(slot.x * 941, closeTo(757 + 1300 * -1.434 / 3.40, 1.5));
      expect(slot.y * 1672, closeTo(715 + 1300 * 0.7252 / 3.40, 1.5));
      // Позади мишки: линия места выше линии его ног.
      expect(slot.y, lessThan(cameraOf(RoomKind.nursery).standLine));
    });

    test('сетка размеров 07.12 (вариант А): точки мест — проекция 3D-мест', () {
      // Заказчик 07.12: игрушки — вглубь, на 2,00 м (позади мишки, у
      // ковра), полка левее, картины разведены, место у задней стены
      // правее (tool/nursery3d/items.py, SPOTS; docs/nursery3d.md, раздел 4).
      // u = 757 + 1300·x / y, v = 715 + 1300·(0,7252 − z) / y; задняя стена
      // — y 5,326 м.
      const back = 5.326;
      double u(double x, double y) => (757 + 1300 * x / y) / 941;
      double v(double y, [double z = 0]) =>
          (715 + 1300 * (0.7252 - z) / y) / 1672;
      const eps = 0.0015;
      final toyL = slotById('nursery.toy_left')!;
      final toyR = slotById('nursery.toy_right')!;
      expect(toyL.x, closeTo(u(-0.90, 2.0), eps));
      expect(toyL.y, closeTo(v(2.0), eps));
      expect(toyR.x, closeTo(u(0.03, 2.0), eps));
      expect(toyR.y, closeTo(v(2.0), eps));
      expect(slotById('nursery.wall_shelf')!.x, closeTo(u(-0.20, back), eps));
      expect(slotById('nursery.wall_shelf')!.y, closeTo(v(back, 1.77), eps));
      expect(slotById('nursery.wall_pic_left')!.x, closeTo(u(-1.52, back), eps));
      expect(slotById('nursery.wall_pic_right')!.x, closeTo(u(-0.95, back), eps));
      // Место у задней стены: точка — перед вещи, а не корень у стены
      // (расхождение записано в паспорте); сдвиг — та же проекция 7 см.
      expect(
        slotById('nursery.floor_right')!.x,
        closeTo(0.720 + u(-0.26, back) - u(-0.33, back), eps),
      );
      // Игрушки на этих местах — 0,70 размера: ожидаемая ширина 0,36 → 0,25,
      // а принимаются те же шесть игрушек, что и раньше.
      for (final slot in [toyL, toyR]) {
        expect(slot.metres, closeTo(0.25, 0.001));
        expect(slot.y, lessThan(cameraOf(RoomKind.nursery).standLine));
        expect(
          ItemCatalog.all.where(slot.takes).map((i) => i.id).toSet(),
          {'teddy', 'teddy_cream', 'bunny', 'bunny_pink', 'cubes', 'pyramid'},
        );
      }
    });

    test('сетка размеров 07.12: игрушки у ног меньше, полки во всю ширину', () {
      // Слой той же игрушки на месте у ковра — 0,70 размера на глубине
      // 2,00 м (было 1,62): на экране ~0,57 прежнего. Полки на wall_shelf —
      // 0,90 м: шире картин (0,47 м) почти вдвое.
      double w(String key) => roomRenders[key]!.width;
      for (final toy in ['teddy', 'bunny', 'cubes', 'pyramid']) {
        for (final side in ['toy_left', 'toy_right']) {
          final key = 'nursery.$side/$toy';
          expect(roomRenders.containsKey(key), isTrue, reason: key);
        }
      }
      for (final shelf in ['shelf', 'shelf_house', 'shelf_moon']) {
        expect(
          w('nursery.wall_shelf/$shelf'),
          greaterThan(w('nursery.wall_shelf/pic_heart') * 1.5),
          reason: shelf,
        );
      }
    });

    test('в 3D-комнате картинки вещей не выходят за край экрана', () {
      // Проверка 09.10: справа столик, корзины, растения срезались краем
      // экрана на 12–36 %, комод — на 19–28 %. Самый вытянутый ходовой
      // экран (iPhone 19,5:9) оставляет от кадра 0.09–0.91 по ширине.
      // Кроме места у окна: кресло там стоит у самой стены, куда его
      // поставил заказчик 09.10 («поставь его сюда»).
      for (final slot in nursery3dSlots) {
        if (slot.id == 'nursery.floor_left') continue;
        for (final item in ItemCatalog.all.where(slot.takes)) {
          if (roomRenderOf(slot.id, item.id) != null) continue;
          final box = boxOf(slot, item);
          final key = '${slot.id}/${item.id}';
          expect(box.left, greaterThanOrEqualTo(0.09), reason: key);
          expect(box.left + box.width, lessThanOrEqualTo(0.91), reason: key);
        }
      }
    });

    test('нажимается только сама вещь, а не её тень', () {
      // Проверка 09.10: нажатие по комоду, ковру и полу у ног мишки
      // открывало кресло — прямоугольник его слоя с тенью накрывал
      // полкомнаты. У каждого слоя и каждой картинки — сетка нажатия.
      for (final entry in roomRenders.entries) {
        expect(entry.value.hit, isNotNull, reason: entry.key);
      }
      for (final item in ItemCatalog.all) {
        if (metricsOf(item.id) == null) continue;
        expect(itemShapes[item.id], isNotNull, reason: item.id);
      }
      // Кресло: середина — нажимается, тень на полу справа внизу — нет.
      final chair = roomRenders['nursery.floor_left/armchair']!;
      bool at(double u, double v) => chair.hit!.contains(
        (u / 941 - chair.left) / chair.width,
        (v / 1672 - chair.top) / chair.height,
      );
      expect(at(230, 880), isTrue);
      expect(at(700, 1150), isFalse);
    });

    test('у каждого готового слоя есть файл, место и вещь', () {
      expect(roomRenders, isNotEmpty);
      for (final key in roomRenders.keys) {
        final [slotId, itemId] = key.split('/');
        final slot = slotById(slotId);
        expect(slot, isNotNull, reason: key);
        expect(slot!.takes(ItemCatalog.byId(itemId)), isTrue, reason: key);
        expect(
          File(roomRenderAsset(slotId, itemId)).existsSync(),
          isTrue,
          reason: key,
        );
      }
    });

    test('к каждому месту подходит хоть одна вещь каталога', () {
      for (final slot in roomSlots) {
        expect(
          ItemCatalog.all.any(slot.takes),
          isTrue,
          reason: 'в ${slot.id} нечего поставить',
        );
      }
    });
  });

  group('Размер вещи задаёт её величина и глубина', () {
    test('кресло встаёт тем же размером, каким оно на готовом фоне', () {
      // Сверка с картинкой, которую заказчик прислал обставленной: кресло на
      // ней занимает 0.34 ширины кадра и стоит на линии 0.598. Это и есть
      // «ровно так, как смотрелось, когда фон уже был готовый с мебелью».
      // Про плоскую детскую: в 3D-комнате кресло — готовый слой.
      final box = boxOf(
        nurseryFlatSlots.firstWhere((s) => s.id == 'nursery.floor_left'),
        ItemCatalog.byId('armchair'),
      );

      expect(box.width, closeTo(0.34, 0.03));
      expect(box.top + box.height, closeTo(0.60, 0.001));
    });

    test('пропорции вещи — её собственные', () {
      final camera = cameraOf(RoomKind.nursery);
      final box = boxOf(
        slotById('nursery.floor_right')!,
        ItemCatalog.byId('bed'),
      );

      // Картинка обрезана впритык к вещи, поэтому её пропорция и есть
      // пропорция кроватки. Растянутая, она перестала бы быть кроваткой.
      final aspect = itemMetrics['bed']!.aspect;
      final inPixels =
          box.height * camera.artHeight / (box.width * camera.artWidth);
      expect(inPixels, closeTo(aspect, 0.001));
    });

    test('дальше — мельче: одна и та же вещь в разной глубине', () {
      final far = boxOf(
        slotById('nursery.corner_right')!,
        ItemCatalog.byId('teddy'),
      );
      final near = boxOf(
        slotById('nursery.toy_right')!,
        ItemCatalog.byId('teddy'),
      );

      // Тот же мишка-игрушка в углу у задней стены и у ног мишки. Без
      // перспективы они выходили одинаковыми, и комната читалась плоской.
      expect(near.width, greaterThan(far.width * 1.3));
    });

    test('мишка выше кресла и ниже стены', () {
      final camera = cameraOf(RoomKind.nursery);

      // Мишка — 1.15 м (полэкрана на линии 0.80), кресло — 0.64 м, стена —
      // 2.5 м. Если размерный ряд врёт, врёт он прежде всего здесь.
      final chair = itemMetrics['armchair']!;
      expect(chair.heightMetres, inInclusiveRange(0.55, 0.75));
      expect(camera.cameraMetres, closeTo(0.97, 0.05));
    });

    test('кроватка больше не занимает полкадра', () {
      final box = boxOf(
        slotById('nursery.floor_right')!,
        ItemCatalog.byId('bed'),
      );

      // Ровно та жалоба заказчика, с которой всё началось: «поставил туда
      // какую-то кровать большую». У задней стены полутораметровая кроватка
      // занимает меньше половины ширины кадра — как и положено.
      expect(box.width, lessThan(0.45));
    });

    test('картина висит на стене, а не стоит на полу', () {
      final box = boxOf(
        slotById('nursery.wall_pic_left')!,
        ItemCatalog.byId('pic_bear'),
      );
      final slot = slotById('nursery.wall_pic_left')!;

      // Центр картинки — на линии места, а не её низ: висящая вещь держится
      // серединой.
      expect(box.top + box.height / 2, closeTo(slot.y, 0.001));
      // И она выше стыка стены с полом.
      expect(
        box.top + box.height,
        lessThan(cameraOf(RoomKind.nursery).floorLine),
      );
    });

    test('вещь не всюду помещается', () {
      // Место — это не только «где», но и «сколько тут места». Кроватку в
      // полтора метра некуда ставить в угол под растение.
      final corner = slotById('nursery.corner_right')!;
      expect(corner.takes(ItemCatalog.byId('bed')), isFalse);
      expect(corner.takes(ItemCatalog.byId('plant')), isTrue);
    });

    test('в угол встают те же 16 вещей', () {
      // 24.12: вместимость угла 0,52 → 0,60 м — ради картинки «Растения» с
      // целыми кончиками листьев (0,595). Ничего крупнее прежнего вместе с
      // ней пройти не должно: слои посчитаны ровно для этих вещей.
      expect(
        ItemCatalog.all
            .where(slotById('nursery.corner_right')!.takes)
            .map((i) => i.id)
            .toSet(),
        {
          'table',
          'basket',
          'basket_star',
          'pillow_star',
          'plant',
          'plant_ivy',
          'plant_bear',
          'flowers_daisy',
          'flowers_orchid',
          'flowers_euc',
          'teddy',
          'teddy_cream',
          'bunny',
          'bunny_pink',
          'cubes',
          'pyramid',
        },
      );
    });

    test('у задней стены справа — ни кресла, ни кроватки', () {
      // Заказчик 09.10: «там максимум должны становиться тумбочки, которые
      // у нас есть, какие-то шкафчики, цветы, пальмы».
      // Домики — тоже сюда (ответ заказчика на проверку 09.10).
      final right = slotById('nursery.floor_right')!;
      for (final id in ['armchair', 'armchair_bean', 'swing', 'bed']) {
        expect(right.takes(ItemCatalog.byId(id)), isFalse, reason: id);
      }
      for (final id in [
        'dresser',
        'table',
        'plant',
        'flowers_daisy',
        'dollhouse',
        'house_felt',
      ]) {
        expect(right.takes(ItemCatalog.byId(id)), isTrue, reason: id);
      }
    });

    test('у мишки — только игрушки', () {
      // Заказчик 09.10: цветы в вазах — у задней стены и справа, а не на
      // полу рядом с мишкой.
      for (final id in ['nursery.toy_left', 'nursery.toy_right']) {
        final slot = slotById(id)!;
        for (final toy in ['teddy', 'bunny', 'cubes', 'pyramid']) {
          expect(slot.takes(ItemCatalog.byId(toy)), isTrue, reason: '$id/$toy');
        }
        for (final other in ['flowers_daisy', 'flowers_orchid', 'plant']) {
          expect(
            slot.takes(ItemCatalog.byId(other)),
            isFalse,
            reason: '$id/$other',
          );
        }
      }
    });

    test('каждой вещи с картинкой есть место', () {
      // Купленное должно куда-то вставать — иначе вещь в «Интерьере» есть,
      // а поставить некуда. Кроватка была исключением (заказчик 09.10:
      // «мы её заменим»); 06.12 (U-21) её сняли из игровой и магазина.
      final homeless = [
        for (final item in ItemCatalog.all)
          if (item.onSale &&
              item.group.placeable &&
              metricsOf(item.id) != null &&
              !roomSlots.any((s) => s.takes(item)))
            item.id,
      ];
      expect(homeless, isEmpty);
    });

    test('кроватки нет ни в магазине, ни в игровой (U-21)', () {
      final bed = ItemCatalog.byId('bed');
      expect(bed.withdrawn, isTrue);
      expect(bed.onSale, isFalse);
      for (final slot in [...nursery3dSlots, ...nurseryFlatSlots]) {
        expect(slot.takes(bed), isFalse, reason: slot.id);
      }
      expect(slotForBought(bed, (_) => null), isNull);
      // Других кроваток в продаже нет.
      expect([
        for (final item in ItemCatalog.all)
          if (item.onSale && item.group == ItemGroup.beds) item.id,
      ], isEmpty);
    });

    test('у кого кроватка в инвентаре и в сохранении — ничего не ломается', () {
      // Сервер пока выдаёт кроватку в бесплатном наборе (starting_items —
      // после макета набора новичка), у старых игроков она могла стоять.
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
        owned: {'bed', 'rug', 'wall_rose', 'floor_wood'},
        placed: {'bed', 'wall_rose', 'floor_wood'},
        slots: {'nursery.floor_right': 'bed', 'nursery.floor_left': 'bed'},
      );
      addTearDown(() {
        game.dispose();
        bear.dispose();
      });
      expect(game.slotOf('bed'), isNull, reason: 'места ей нет');
      expect(game.itemInSlot('nursery.floor_right'), isNull);
      // Стены и пол меняются, как раньше: кроватка среди выставленного не
      // мешает.
      game.togglePlaced('wall_rose');
      expect(game.isPlaced('wall_rose'), isTrue);
    });

    test('на месте у окна — только сидячие места', () {
      // Заказчик 09.10: «там только кресла — подвесное, не подвесное».
      final left = slotById('nursery.floor_left')!;
      for (final id in [
        'armchair',
        'armchair_bean',
        'armchair_wing',
        'swing',
      ]) {
        expect(left.takes(ItemCatalog.byId(id)), isTrue, reason: id);
      }
      for (final id in ['table', 'plant', 'teddy', 'pic_bear', 'dollhouse']) {
        expect(left.takes(ItemCatalog.byId(id)), isFalse, reason: id);
      }
    });

    test('вещь без картинки в комнату не ставится', () {
      // Рисовать нечем: до 20.09 такие вещи были эмодзи, а эмодзи заказчик
      // попросил убрать совсем.
      for (final slot in roomSlots) {
        expect(slot.takes(ItemCatalog.byId('wardrobe')), isFalse);
        expect(slot.takes(ItemCatalog.byId('ball')), isFalse);
      }
    });
  });

  group('Что где стоит', () {
    test('вещь встаёт в место', () {
      game.placeInSlot('nursery.floor_left', 'bed');

      expect(game.itemInSlot('nursery.floor_left'), 'bed');
      expect(game.isPlaced('bed'), isTrue);
      expect(game.slotOf('bed'), 'nursery.floor_left');
    });

    test('новая вещь вытесняет прежнюю', () {
      game.placeInSlot('nursery.floor_left', 'bed');
      game.placeInSlot('nursery.floor_left', 'armchair');

      expect(game.itemInSlot('nursery.floor_left'), 'armchair');
      // Кроватка вернулась в инвентарь, а не растворилась.
      expect(game.isOwned('bed'), isTrue);
      expect(game.isPlaced('bed'), isFalse);
    });

    test('вещь не стоит в двух местах разом', () {
      game.placeInSlot('nursery.floor_left', 'bed');
      game.placeInSlot('nursery.floor_right', 'bed');

      expect(game.itemInSlot('nursery.floor_left'), isNull);
      expect(game.itemInSlot('nursery.floor_right'), 'bed');
    });

    test('некупленное поставить нельзя', () {
      game.placeInSlot('nursery.floor_left', 'wardrobe');

      expect(game.itemInSlot('nursery.floor_left'), isNull);
    });

    test('место освобождается', () {
      game.placeInSlot('nursery.floor_left', 'bed');
      game.clearSlot('nursery.floor_left');

      expect(game.itemInSlot('nursery.floor_left'), isNull);
      expect(game.isPlaced('bed'), isFalse);
      expect(game.isOwned('bed'), isTrue);
    });

    test('сервер узнаёт про обе половины замены', () {
      final events = <(String, bool)>[];
      game.onPlace = (id, {required placed, slot}) => events.add((id, placed));

      game.placeInSlot('nursery.floor_left', 'bed');
      game.placeInSlot('nursery.floor_left', 'armchair');

      // Без первой записи на сервере остались бы стоять обе вещи разом.
      expect(events, [('bed', true), ('bed', false), ('armchair', true)]);
    });

    test('сервер узнаёт место вещи (проверка 17.11)', () {
      final slots = <String?>[];
      game.onPlace = (id, {required placed, slot}) => slots.add(slot);

      game.placeInSlot('nursery.floor_left', 'armchair');

      expect(slots, ['nursery.floor_left']);
    });

    test('после перезапуска вещь встаёт на своё место', () {
      final restored = GameState(
        bear: BearController(),
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
        owned: {'armchair', 'rug', 'ball'},
        placed: const {'armchair', 'rug'},
        slots: const {
          'nursery.floor_left': 'armchair',
          // не выставлена — ждёт в ленте
          'nursery.toy_left': 'ball',
          // такого места нет
          'nursery.attic': 'rug',
        },
      );

      expect(restored.itemInSlot('nursery.floor_left'), 'armchair');
      expect(restored.itemInSlot('nursery.toy_left'), isNull);
      expect(restored.slotOf('rug'), isNull);
    });
  });
}
