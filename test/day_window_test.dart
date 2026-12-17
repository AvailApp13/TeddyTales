import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/day_window.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Вид за окном игровой — «Двор» (заказчик 08.12): слои на месте, окно в
/// кадре на всех экранах стенда, вне стекла не рисует, «уменьшить движение»
/// — статичный кадр без часов.
void main() {
  // Экраны стенда пользовательского теста.
  const screens = [
    Size(375, 667),
    Size(430, 932),
    Size(820, 1180),
    Size(360, 800),
  ];

  test('все слои есть и подключены в pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- ${DayWindow.dir}/'));
    expect(DayWindow.layers, hasLength(7));
    for (final path in DayWindow.layers) {
      expect(File(path).existsSync(), isTrue, reason: path);
      expect(File(path).lengthSync(), lessThan(200 * 1024), reason: path);
    }
    // Лимит артефакта — 511 файлов: в папке ровно семь слоёв.
    final files = Directory(DayWindow.dir).listSync().whereType<File>();
    expect(files, hasLength(DayWindow.layers.length));
  });

  test('стекло внутри рамки слоёв с запасом на качание дерева', () {
    final r = DayWindow.layerRect;
    const sway = DayWindow.treeAmp + 0.45;
    for (final p in DayWindow.glass) {
      expect(p.dx - r.left, greaterThan(sway), reason: '$p');
      expect(r.right - p.dx, greaterThan(sway), reason: '$p');
      expect(p.dy, inInclusiveRange(r.top, r.bottom));
    }
    expect(DayWindow.cloudTop, greaterThanOrEqualTo(r.top));
    expect(DayWindow.cloudBottom, lessThanOrEqualTo(r.bottom));
  });

  test('дерево качается от ствола, забор стоит, ореол 0,64…1', () {
    for (var t = 0.0; t < 8; t += 0.05) {
      expect(DayWindow.treeShift(200, DayWindow.treePivot.dy, t), 0);
      expect(
        DayWindow.treeShift(200, DayWindow.treeTop, t).abs(),
        lessThanOrEqualTo(DayWindow.treeAmp + 0.45 + 1e-9),
      );
      expect(DayWindow.bushShift(150, 720, t), 0);
      expect(DayWindow.bushShift(150, 640, t).abs(), lessThan(0.3));
      final g = DayWindow.glowAt(t);
      expect(g, inInclusiveRange(DayWindow.glowMin - 1e-9, 1 + 1e-9));
    }
    // Период дерева — 3,6 с.
    expect(
      DayWindow.treeShift(200, 400, 0.9),
      closeTo(DayWindow.treeShift(200, 400, 0.9 + DayWindow.treePeriod), 1e-9),
    );
  });

  for (final screen in screens) {
    test('окно целиком на экране $screen', () {
      final tablet = screen.shortestSide >= 600;
      final frame = RoomFrame.of(screen, RoomKind.nursery, tablet: tablet);
      final s = frame.rect.width / DayWindow.frameWidth;
      for (final p in DayWindow.glass) {
        final x = frame.rect.left + p.dx * s;
        final y = frame.rect.top + p.dy * s;
        expect(x, inInclusiveRange(0, screen.width), reason: '$p');
        expect(y, inInclusiveRange(0, screen.height), reason: '$p');
      }
    });
  }

  Future<ui.Image> paintWindow(
    WidgetTester tester,
    Size screen, {
    bool still = false,
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final frame = RoomFrame.of(
      screen,
      RoomKind.nursery,
      tablet: screen.shortestSide >= 600,
    );
    final key = GlobalKey();
    await tester.runAsync(() async {
      for (final p in DayWindow.layers) {
        final bytes = File(p).readAsBytesSync();
        // Слои — настоящие картинки нужного размера.
        final codec = await ui.instantiateImageCodec(bytes);
        final img = (await codec.getNextFrame()).image;
        expect(img.width, greaterThan(0), reason: p);
        img.dispose();
      }
    });
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: screen, disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: frame.rect,
                  child: const DayWindow(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Картинки грузятся по-настоящему, вне подменных часов теста.
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(DayWindow),
          matching: find.byType(CustomPaint),
        ),
      );
      if (paint.painter != null) break;
    }
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(DayWindow),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(paint.painter, isNotNull, reason: 'слои не загрузились');
    final box = tester.renderObject<RenderBox>(find.byType(DayWindow));
    expect(box.localToGlobal(Offset.zero), frame.rect.topLeft);
    expect(box.size, frame.rect.size);
    late ui.Image image;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      image = await boundary.toImage();
    });
    return image;
  }

  Future<int> alphaAt(WidgetTester tester, ui.Image img, Offset p) async {
    late int a;
    await tester.runAsync(() async {
      final data = (await img.toByteData())!;
      final i = (p.dy.round() * img.width + p.dx.round()) * 4;
      a = data.getUint8(i + 3);
    });
    return a;
  }

  for (final screen in screens) {
    testWidgets('рисует только в стекле, $screen', (tester) async {
      final frame = RoomFrame.of(
        screen,
        RoomKind.nursery,
        tablet: screen.shortestSide >= 600,
      );
      final s = frame.rect.width / DayWindow.frameWidth;
      Offset at(double u, double v) =>
          frame.rect.topLeft + Offset(u * s, v * s);
      final img = await paintWindow(tester, screen);
      // Середина нижней левой створки — улица.
      expect(await alphaAt(tester, img, at(135, 600)), 255);
      // Переплёт (средник u 169) и стена левее окна — пусто.
      expect(await alphaAt(tester, img, at(169.2, 620)), lessThan(40));
      expect(await alphaAt(tester, img, at(102, 450)), 0);
      // Выше стекла — пусто.
      expect(await alphaAt(tester, img, at(150, 172)), 0);
      img.dispose();
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('«уменьшить движение» — статичный кадр, часы стоят', (
    tester,
  ) async {
    final img = await paintWindow(tester, const Size(430, 932), still: true);
    img.dispose();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('с движением часы идут', (tester) async {
    final img = await paintWindow(tester, const Size(430, 932));
    img.dispose();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
