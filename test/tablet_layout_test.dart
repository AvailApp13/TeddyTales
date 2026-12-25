import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/bedroom_scene.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/widgets/room_slot_layer.dart';
import 'package:teddy_tales/widgets/sign_out_dialog.dart';
import 'package:teddy_tales/widgets/sleep_zzz.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';
import 'package:teddy_tales/widgets/top_toast.dart';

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

  /// Низ шапки главного экрана во внутренних точках: статус-бар (24 у iPad
  /// и Android) + отступ 8 + строка шапки, увеличенная [TabletBoost].
  double headerBottomOf(Size screen) {
    final scene = inside(screen);
    return 24 / TabletScale.scaleFor(screen) +
        8 +
        PetHeader.height *
            TabletBoost.factor(
              scene.width - 32,
              minWidth: TabletBoost.headerMinWidth,
            );
  }

  /// Кадр комнаты на планшете — так же, как его строит главный экран.
  RoomFrame tabletFrame(Size screen, RoomKind room) => RoomFrame.of(
    inside(screen),
    room,
    tablet: true,
    topReserve: headerBottomOf(screen) + 6,
  );

  /// Низ шапки с запасом для любого из планшетов: статус-бар 24 без
  /// уменьшения + отступ 8 + строка шапки 40 × 1,2.
  const headerBottom = 24 + 8 + 40 * 1.2;

  group('Телефоны — как были', () {
    test('кадр каждой комнаты прижат к низу, мишка — половина экрана', () {
      // Второй осмотр 01.12: и в состояниях, где сцена шире обычного, — над
      // комнатой открыта клавиатура (390 × 508), старый Android 320 × 533,
      // разделённый экран. Планшет решает TabletScale, а не пропорция.
      for (final scene in [
        ...phones,
        const Size(390, 508),
        const Size(320, 533),
        const Size(430, 500),
      ]) {
        for (final room in RoomKind.values) {
          final camera = cameraOf(room);
          final frame = RoomFrame.of(scene, room);
          // Спальня и ванная на длинном экране (п. 28, заказчик 16.12) — по
          // ширине, мишка от высоты кадра; остальное — как было.
          final scale = frame.fitted
              ? scene.width / camera.artWidth
              : [
                  scene.width / camera.artWidth,
                  scene.height / camera.artHeight,
                ].reduce((a, b) => a > b ? a : b);
          expect(
            frame.rect.bottom,
            closeTo(scene.height, 1e-9),
            reason: '$scene $room',
          );
          expect(
            frame.rect.height,
            closeTo(camera.artHeight * scale, 1e-9),
            reason: '$scene $room',
          );
          expect(
            frame.bearHeight,
            closeTo(
              (frame.fitted ? frame.rect.height : scene.height) *
                  bearScreenHeight,
              1e-9,
            ),
          );
        }
      }
    });
  });

  group('Планшеты', () {
    test('мишка игровой того же роста, что мишки кухни и спальни', () {
      // Заказчик: «при переключении очень заметно, что меняется размер,
      // этого не должно быть». Мишки кухни и спальни — доли своего кадра.
      for (final MapEntry(:key, :value) in tablets.entries) {
        final nursery = tabletFrame(value, RoomKind.nursery);
        for (final room in [RoomKind.kitchen, RoomKind.bedroom]) {
          final frame = tabletFrame(value, room);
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
        final frame = tabletFrame(value, RoomKind.nursery);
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
      const bear = BedroomScene.bear;
      final cloudTop = bear.top - 0.95 * bear.height;
      // Пол спальни срезается до той линии, что ведёт облако и буквы.
      final keep = cameraOf(RoomKind.bedroom).tabletTopKeep!;
      expect(keep, lessThanOrEqualTo(cloudTop));
      expect(keep, lessThanOrEqualTo(SleepZzz.to.dy));
      for (final MapEntry(:key, :value) in tablets.entries) {
        final frame = tabletFrame(value, RoomKind.bedroom).rect;
        final header = headerBottomOf(value);
        expect(
          frame.top + cloudTop * frame.height,
          greaterThan(header),
          reason: key,
        );
        expect(
          frame.top + SleepZzz.to.dy * frame.height,
          greaterThan(header),
          reason: key,
        );
      }
    });

    test('спальня: «Уложить спать» стоит на круглом ковре', () {
      // Заказчик 22.09 обвёл место кнопки на ковре; при срезе на весь предел
      // от ковра оставалась полоска над краем экрана (второй осмотр 01.12).
      // Кнопка — 44 над отступом 34; ковёр — ниже 0,88 кадра. Допуск 2 —
      // как на 375 × 667, где верх кнопки и есть край ковра.
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        final frame = tabletFrame(value, RoomKind.bedroom).rect;
        expect(
          scene.height - 34 - 44,
          greaterThanOrEqualTo(frame.top + 0.88 * frame.height - 2),
          reason: key,
        );
      }
    });

    test('ванная: ноги стоящего мишки — над рядом «Искупаться»', () {
      // Новая ванная (01.12): мишка стоит на мордочке коврика. Кнопки — 44
      // над отступом 34 (на Android с кнопками навигации ряд поднят вместе
      // с ногами — сцена та же). Видимые стопы — на 0,03 роста выше линии
      // пола (подошва рига).
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        final frame = tabletFrame(value, RoomKind.bath);
        expect(
          frame.standY - 0.03 * frame.bearHeight,
          lessThanOrEqualTo(scene.height - 34 - 44),
          reason: key,
        );
      }
    });

    test('ванная: мишка в ванне — ниже шапки и колец', () {
      // Голова в ванне — верх капюшона ≈40 ед. артборда коробки
      // [BathScene] (масштаб 0,5 → 20 px кадра под верхом коробки). Шапка
      // и свёрнутый круг колец кончаются на ~140 точках (с подписью %).
      for (final MapEntry(:key, :value) in tablets.entries) {
        final frame = tabletFrame(value, RoomKind.bath).rect;
        final hood =
            frame.top +
            BathScene.tubTop * frame.height +
            40 / 1024 * BathScene.tubSide * frame.width;
        expect(hood, greaterThan(headerBottomOf(value) + 100), reason: key);
      }
      // И на телефонах.
      for (final scene in phones) {
        final frame = RoomFrame.of(scene, RoomKind.bath).rect;
        final hood =
            frame.top +
            BathScene.tubTop * frame.height +
            40 / 1024 * BathScene.tubSide * frame.width;
        expect(hood, greaterThan(150), reason: '$scene');
      }
    });

    test('кухня: ряд продуктов готовки на прежнем месте кадра', () {
      for (final MapEntry(:key, :value) in tablets.entries) {
        final scene = inside(value);
        expect(
          tabletFrame(value, RoomKind.kitchen).rect.bottom,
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
        final frame = tabletFrame(value, RoomKind.nursery).rect;
        final slots = [
          for (final slot in slotsOf(RoomKind.nursery))
            if (slot.takes(held)) slot,
        ];
        final lift = furnishLift(
          boxes: [for (final slot in slots) slotBoxIn(game, slot)],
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

    test('комнату не опускают, даже если места выше статус-бара', () {
      // Второй осмотр 01.12: сцена обрезана по своим границам, и сдвинутая
      // вниз комната открыла бы над собой пустую полосу. Кадр здесь срезан
      // сверху сильнее любого нынешнего: картины за краем.
      const scene = Size(800, 1000);
      final frame = Rect.fromLTWH(0, -400, 800, 800 * 1672 / 941);
      for (final held in [null, ItemCatalog.byId('pic_bear')]) {
        final lift = furnishLift(
          boxes: [
            for (final slot in slotsOf(RoomKind.nursery))
              if (held == null || slot.takes(held)) slotBoxIn(game, slot),
          ],
          frame: frame,
          barTop: scene.height - 200,
          topInset: 20,
        );
        expect(lift, 0, reason: '$held');
      }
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

  group('Уведомление и окна на планшете', () {
    late BuildContext ctx;

    Future<void> pumpApp(WidgetTester tester, Size screen) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => TabletScale(child: child!),
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      );
    }

    testWidgets('плашка сверху закрывает крупную шапку целиком', (
      tester,
    ) async {
      // Второй осмотр 01.12: узкая плашка обычного размера закрывала шапку,
      // увеличенную в 1,2 раза, не целиком.
      for (final screen in [...tablets.values, ...phones]) {
        await pumpApp(tester, screen);
        showTopToast(ctx, 'Горшок ещё в работе — скоро научим');
        await tester.pumpAndSettle();
        final plate = tester.getRect(
          find
              .ancestor(
                of: find.text('Горшок ещё в работе — скоро научим'),
                matching: find.byType(ClipRRect),
              )
              .first,
        );
        final k = TabletScale.scaleFor(screen);
        final scene = inside(screen);
        // Шапка — во всю ширину за вычетом отступов 16, строкой 40 × boost.
        final headerWidth = (scene.width - 32) * k;
        final boost = TabletBoost.factor(
          scene.width - 32,
          minWidth: TabletBoost.headerMinWidth,
        );
        expect(
          plate.width,
          greaterThanOrEqualTo(headerWidth),
          reason: '$screen',
        );
        expect(plate.top, lessThanOrEqualTo(8 * k), reason: '$screen');
        if (k > 1) {
          expect(
            plate.bottom,
            greaterThanOrEqualTo((8 + PetHeader.height * boost) * k),
            reason: '$screen',
          );
        }
        await tester.pump(TopToasts.defaultDuration);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('окно выхода гостя: «на этом планшете» и «на этом телефоне»', (
      tester,
    ) async {
      for (final (screen, word) in [
        (const Size(820, 1180), 'планшете'),
        (const Size(390, 844), 'телефоне'),
      ]) {
        await pumpApp(tester, screen);
        final done = confirmSignOut(ctx, () {}, guest: true);
        await tester.pumpAndSettle();
        expect(find.textContaining('на этом $word'), findsOneWidget);
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();
        await done;
      }
    });
  });
}
