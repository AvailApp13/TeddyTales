// Свайп по комнатам (заказчик 12.12, список по TestFlight, п. 10): порядок
// как у колец, остановка на крайних комнатах (ответ заказчика 12.12), и кто
// забирает жест — лента, дуга блюд, поглаживание мишка или сама комната.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/room_swipe.dart';

void main() {
  group('Порядок и края', () {
    test('порядок — как у колец: игровая → кухня → ванная → спальня', () {
      expect(kRoomSwipeOrder, [
        RoomKind.nursery,
        RoomKind.kitchen,
        RoomKind.bath,
        RoomKind.bedroom,
      ]);
      expect(kRoomSwipeOrder.toSet(), RoomKind.values.toSet());
    });

    test('влево — следующая, вправо — предыдущая', () {
      expect(swipeRoom(RoomKind.nursery, next: true), RoomKind.kitchen);
      expect(swipeRoom(RoomKind.kitchen, next: true), RoomKind.bath);
      expect(swipeRoom(RoomKind.bath, next: true), RoomKind.bedroom);
      expect(swipeRoom(RoomKind.bedroom, next: false), RoomKind.bath);
      expect(swipeRoom(RoomKind.bath, next: false), RoomKind.kitchen);
      expect(swipeRoom(RoomKind.kitchen, next: false), RoomKind.nursery);
    });

    test('заказчик 12.12: с остановкой на краях, не по кругу', () {
      expect(kRoomSwipeWraps, isFalse);
      // с игровой вправо и со спальни влево — ничего
      expect(swipeRoom(RoomKind.nursery, next: false), isNull);
      expect(swipeRoom(RoomKind.bedroom, next: true), isNull);
    });

    test('по кругу — одной константой, если заказчик передумает', () {
      expect(
        swipeRoom(RoomKind.bedroom, next: true, wraps: true),
        RoomKind.nursery,
      );
      expect(
        swipeRoom(RoomKind.nursery, next: false, wraps: true),
        RoomKind.bedroom,
      );
    });
  });

  group('Что считается свайпом', () {
    test('длинный сдвиг вбок — свайп, влево — следующая', () {
      expect(RoomSwipe.direction(const Offset(-80, 10), 0), isTrue);
      expect(RoomSwipe.direction(const Offset(80, -10), 0), isFalse);
    });

    test('короткий, но быстрый бросок — свайп', () {
      expect(RoomSwipe.direction(const Offset(-35, 0), -900), isTrue);
      expect(RoomSwipe.direction(const Offset(35, 0), 900), isFalse);
    });

    test('короткий медленный — не свайп', () {
      expect(RoomSwipe.direction(const Offset(-40, 0), -100), isNull);
      expect(RoomSwipe.direction(const Offset(-20, 0), -2000), isNull);
    });

    test('палец шёл больше вверх-вниз — не свайп', () {
      expect(RoomSwipe.direction(const Offset(-70, 90), -900), isNull);
      expect(RoomSwipe.direction(const Offset(0, 200), 0), isNull);
    });
  });

  group('Кто забирает жест', () {
    late List<bool> swiped;
    late int pans;
    late int taps;
    late int listScrolled;

    Future<void> pump(
      WidgetTester tester, {
      bool enabled = true,
      bool withList = false,
      bool withPan = false,
    }) async {
      swiped = [];
      pans = 0;
      taps = 0;
      listScrolled = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: RoomSwipe(
            enabled: enabled,
            onSwipe: swiped.add,
            child: Stack(
              children: [
                const Positioned.fill(child: ColoredBox(color: Colors.white)),
                // «вещь» — только тап
                Positioned(
                  left: 20,
                  top: 20,
                  width: 120,
                  height: 120,
                  child: GestureDetector(
                    key: const ValueKey('item'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                  ),
                ),
                // «мишка» — тап и поглаживание (как `RiveBearTrial`)
                if (withPan)
                  Positioned(
                    left: 100,
                    top: 200,
                    width: 250,
                    height: 250,
                    child: GestureDetector(
                      key: const ValueKey('bear'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      onPanUpdate: (_) => pans++,
                    ),
                  ),
                // «лента эмоций» — листается сама
                if (withList)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 40,
                    height: 80,
                    child: NotificationListener<ScrollUpdateNotification>(
                      onNotification: (_) {
                        listScrolled++;
                        return false;
                      },
                      child: ListView(
                        key: const ValueKey('strip'),
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < 30; i++)
                            const SizedBox(width: 70, height: 80),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('по пустому месту и по вещи — листает', (tester) async {
      await pump(tester);
      await tester.dragFrom(const Offset(300, 400), const Offset(-150, 0));
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(60, 60), const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(swiped, [true, false]);
      expect(taps, 0, reason: 'вещь не нажалась');
    });

    testWidgets('тап по вещи — как раньше', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('item')));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(swiped, isEmpty);
    });

    testWidgets('лента эмоций листается сама, комната — нет', (tester) async {
      await pump(tester, withList: true);
      final strip = tester.getCenter(find.byKey(const ValueKey('strip')));
      await tester.dragFrom(strip, const Offset(-200, 0));
      await tester.pumpAndSettle();
      // и быстрым броском
      await tester.flingFrom(strip, const Offset(-150, 0), 2000);
      await tester.pumpAndSettle();
      expect(listScrolled, greaterThan(0));
      expect(swiped, isEmpty);
    });

    testWidgets('медленное поглаживание мишка — мишку, комната стоит', (
      tester,
    ) async {
      await pump(tester, withPan: true);
      await tester.timedDragFrom(
        const Offset(225, 325),
        const Offset(-150, 0),
        const Duration(milliseconds: 900),
      );
      await tester.pumpAndSettle();
      expect(pans, greaterThan(0));
      expect(swiped, isEmpty);
    });

    testWidgets('быстрый бросок поверх мишка — комната', (tester) async {
      await pump(tester, withPan: true);
      await tester.flingFrom(
        const Offset(300, 325),
        const Offset(-160, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(swiped, [true]);
      expect(pans, 0, reason: 'не погладили');
    });

    testWidgets('тап по мишку — как раньше', (tester) async {
      await pump(tester, withPan: true);
      await tester.tap(find.byKey(const ValueKey('bear')));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(swiped, isEmpty);
    });

    testWidgets('вертикальный сдвиг — не свайп', (tester) async {
      await pump(tester);
      await tester.dragFrom(const Offset(300, 300), const Offset(-30, 250));
      await tester.pumpAndSettle();
      expect(swiped, isEmpty);
    });

    testWidgets('выключен (сцена, обустройство, окно) — не листает', (
      tester,
    ) async {
      await pump(tester, enabled: false);
      await tester.dragFrom(const Offset(300, 400), const Offset(-200, 0));
      await tester.flingFrom(
        const Offset(300, 400),
        const Offset(-200, 0),
        2000,
      );
      await tester.pumpAndSettle();
      expect(swiped, isEmpty);
      // распознавателя нет вовсе — ни с кем не спорит за жест
      expect(
        tester
            .widget<RawGestureDetector>(
              find
                  .descendant(
                    of: find.byType(RoomSwipe),
                    matching: find.byType(RawGestureDetector),
                  )
                  .first,
            )
            .gestures,
        isEmpty,
      );
    });

    testWidgets('мышью (веб, планшет с мышью) — тоже листает', (tester) async {
      await pump(tester);
      final gesture = await tester.startGesture(
        const Offset(300, 400),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-15, 0));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(swiped, [true]);
    });
  });
}
