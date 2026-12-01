import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/item_metrics.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/game/room_renders.dart';
import 'package:teddy_tales/game/room_slots.dart';
import 'package:teddy_tales/game/shop_items.dart';
import 'package:teddy_tales/widgets/bedroom_scene.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/widgets/room_slot_layer.dart';
import 'package:teddy_tales/widgets/sleep_zzz.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';

/// Планшеты, 01.12: комнаты, мишка и всё, что прижато к краям.
///
/// Телефоны при этом не меняются ни на точку — это проверяется первым.
void main() {
  const phones = [
    Size(375, 667),
    Size(390, 844),
    Size(393, 852),
    Size(430, 932),
  ];
  const tablets = {
    'iPad mini': Size(744, 1133),
    'iPad 10,9': Size(820, 1180),
    'iPad Pro 11': Size(834, 1194),
    'iPad Pro 13': Size(1032, 1376),
    'Android 10': Size(800, 1280),
    'Android 8': Size(600, 960),
  };

  /// Экран, на котором раскладывается приложение внутри [TabletScale].
  Size inside(Size screen) => screen / TabletScale.scaleFor(screen);

  /// Низ шапки главного экрана во внутренних точках, с запасом: статус-бар
  /// iPad (24) + отступ 8 + строка шапки 40 × 1,2.
  const headerBottom = 24 + 8 + 40 * 1.2;

  group('Телефоны — как были', () {
    test('кадр каждой комнаты прижат к низу, мишка — половина экрана', () {
      for (final scene in phones) {
        expect(RoomFrame.isWide(scene), isFalse, reason: '$scene');
        for (final room in RoomKind.values) {
          final camera = cameraOf(room);
          final frame = RoomFrame.of(scene, room);
          final scale = [
            scene.width / camera.artWidth,
            scene.height / camera.artHeight,
          ].reduce((a, b) => a > b ? a : b);
          expect(frame.rect.bottom, scene.height, reason: '$scene $room');
          expect(
            frame.rect.height,
            closeTo(camera.artHeight * scale, 1e-9),
            reason: '$scene $room',
          );
          expect(frame.bearHeight, scene.height * bearScreenHeight);
        }
      }
    });
  });

  group('Планшеты', () {
    test('мишка игровой того же роста, что мишки кухни и спальни', () {
      // Заказчик: «при переключении очень заметно, что меняется размер,
      // этого не должно быть». Мишки кухни и спальни — доли своего кадра.
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        expect(RoomFrame.isWide(scene), isTrue, reason: key);
        final nursery = RoomFrame.of(scene, RoomKind.nursery);
        for (final room in [RoomKind.kitchen, RoomKind.bedroom]) {
          final frame = RoomFrame.of(scene, room);
          expect(
            nursery.bearHeight,
            closeTo(frame.rect.height * bearScreenHeight, 1e-6),
            reason: '$key ${room.name}',
          );
        }
        // Как на телефоне: макушка — по низу картин (0,30 кадра).
        expect(
          (nursery.bearTop - nursery.rect.top) / nursery.rect.height,
          closeTo(0.30, 1e-6),
          reason: key,
        );
      }
    });

    test('картины и полка — ниже шапки, ноги мишки — на экране', () {
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        final frame = RoomFrame.of(scene, RoomKind.nursery);
        for (final slot in slotsOf(RoomKind.nursery)) {
          if (slot.fit != ItemFit.wall) continue;
          // Верх самого высокого слоя вещи на этом месте.
          final top = [
            boxOfHint(slot).top,
            for (final e in roomRenders.entries)
              if (e.key.startsWith('${slot.id}/')) e.value.top,
          ].reduce((a, b) => a < b ? a : b);
          expect(
            frame.rect.top + top * frame.rect.height,
            greaterThan(headerBottom),
            reason: '$key ${slot.id}',
          );
        }
        expect(frame.standY, lessThan(scene.height - 60), reason: key);
      }
    });

    test('облако сна и буквы z — ниже шапки', () {
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        final frame = RoomFrame.of(scene, RoomKind.bedroom).rect;
        const bear = BedroomScene.bear;
        final cloudTop = bear.top - 0.95 * bear.height;
        expect(
          frame.top + cloudTop * frame.height,
          greaterThan(headerBottom),
          reason: key,
        );
        expect(
          frame.top + SleepZzz.to.dy * frame.height,
          greaterThan(headerBottom),
          reason: key,
        );
      }
    });

    test('ванная: срезан сначала пол под ковриком', () {
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        final frame = RoomFrame.of(scene, RoomKind.bath).rect;
        // Коврик (до 0,889 кадра) — на экране.
        expect(
          frame.top + 0.889 * frame.height,
          lessThanOrEqualTo(scene.height + 1e-6),
          reason: key,
        );
      }
    });

    test('кухня: ряд продуктов готовки на прежнем месте кадра', () {
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        expect(
          RoomFrame.of(scene, RoomKind.kitchen).rect.bottom,
          scene.height,
          reason: key,
        );
      }
    });
  });

  group('Обставить на планшете', () {
    late BearController bear;
    late GameState game;

    setUp(() {
      bear = BearController();
      game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
        owned: {'rug', 'pic_bear', 'shelf'},
        placed: const {},
      );
      game.placeInSlot('nursery.wall_pic_left', 'pic_bear');
      game.placeInSlot('nursery.wall_shelf', 'shelf');
    });

    tearDown(() {
      game.dispose();
      bear.dispose();
    });

    test('картина в руках: места на стене целиком на экране', () {
      final held = ItemCatalog.byId('pic_bear');
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        const topInset = 20.0;
        final frame = RoomFrame.of(scene, RoomKind.nursery).rect;
        final slots = [
          for (final slot in slotsOf(RoomKind.nursery))
            if (slot.takes(held)) slot,
        ];
        final lift = furnishLift(
          game: game,
          slots: slots,
          frame: frame,
          barTop: scene.height - 200,
          topInset: topInset,
        );
        for (final slot in slots) {
          final box = slotBoxIn(game, slot);
          expect(
            frame.top + box.top * frame.height - lift,
            greaterThan(topInset),
            reason: '$key ${slot.id}',
          );
        }
      }
    });

    test('места выше статус-бара — комната опускается, без полосы сверху', () {
      // Кадр, срезанный сверху сильнее, чем любой нынешний: картины за краем.
      const scene = Size(800, 1000);
      final frame = Rect.fromLTWH(0, -400, 800, 800 * 1672 / 941);
      final lift = furnishLift(
        game: game,
        slots: [
          for (final slot in slotsOf(RoomKind.nursery))
            if (slot.fit == ItemFit.wall) slot,
        ],
        frame: frame,
        barTop: scene.height - 200,
        topInset: 20,
      );
      expect(lift, lessThan(0));
      expect(frame.top - lift, lessThanOrEqualTo(0));
    });
  });

  group('Шапка и нижний край', () {
    test('шапка Android 8" раскладывается не уже 460', () {
      final scene = inside(const Size(600, 960));
      final avail = scene.width - 32;
      final k = TabletBoost.factor(avail, minWidth: TabletBoost.headerMinWidth);
      expect(
        avail / k,
        greaterThanOrEqualTo(TabletBoost.headerMinWidth - 1e-6),
      );
      expect(k, greaterThanOrEqualTo(1));
      // На iPad — прежние 1,2.
      final ipad = inside(const Size(820, 1180)).width - 32;
      expect(
        TabletBoost.factor(ipad, minWidth: TabletBoost.headerMinWidth),
        closeTo(TabletBoost.standard, 1e-9),
      );
    });

    Future<double> liftOn(
      WidgetTester tester,
      Size screen,
      double navBar,
    ) async {
      late double lift;
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(bottom: navBar);
      tester.view.viewPadding = FakeViewPadding(bottom: navBar);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery.fromView(
          view: tester.view,
          child: TabletScale(
            child: Builder(
              builder: (context) {
                lift = TabletScale.bottomLift(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return lift;
    }

    testWidgets('лапа и кнопки — над панелью навигации Android-планшета', (
      tester,
    ) async {
      // Кнопки навигации 48 dp: поднять ровно над ними.
      const tablet = Size(800, 1280);
      final k = TabletScale.scaleFor(tablet);
      expect(await liftOn(tester, tablet, 48), closeTo(48 / k - 20, 1e-6));
      // iPad — полоса «домой» 20: ничего не меняется.
      expect(await liftOn(tester, const Size(820, 1180), 20), 0);
      // Телефон — ничего не меняется, даже с кнопками навигации.
      expect(await liftOn(tester, const Size(390, 844), 48), 0);
    });
  });
}
