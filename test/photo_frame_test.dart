import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/photo_frame.dart';
import 'package:teddy_tales/game/room_render.dart';
import 'package:teddy_tales/game/room_renders.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/photo_frame_crop.dart';

/// Своё фото в рамке «мишка с сердцем» (п. 24, 16.12).
void main() {
  // Кадр игровой: 941 × 1672 px.
  const frameW = 941.0;
  const frameH = 1672.0;

  test('окно рамки — внутри картинки, пропорция 304 : 428', () {
    const w = PhotoFrame.window;
    expect(w.left, greaterThan(0));
    expect(w.top, greaterThan(0));
    expect(w.right, lessThan(1));
    expect(w.bottom, lessThan(1));
    final aspect = (w.width * 388) / (w.height * 512);
    expect(aspect, closeTo(PhotoFrame.aspect, 0.001));
    expect(
      PhotoFrame.outputSize.width / PhotoFrame.outputSize.height,
      closeTo(PhotoFrame.aspect, 0.005),
    );
    expect(File(PhotoFrame.frameAsset).existsSync(), isTrue);
  });

  test('окно в слое на каждом месте — внутри слоя и той же пропорции', () {
    expect(PhotoFrame.layerWindow, isNotEmpty);
    for (final MapEntry(key: slot, value: (rect, radius))
        in PhotoFrame.layerWindow.entries) {
      final render = roomRenders['$slot/${PhotoFrame.itemId}'];
      expect(render, isNotNull, reason: '$slot: нет слоя рамки');
      render as RoomRender;
      expect(rect.left, greaterThanOrEqualTo(0), reason: slot);
      expect(rect.top, greaterThanOrEqualTo(0), reason: slot);
      expect(rect.right, lessThanOrEqualTo(1), reason: slot);
      expect(rect.bottom, lessThanOrEqualTo(1), reason: slot);
      expect(radius, inInclusiveRange(0.0, 0.1), reason: slot);
      final aspect =
          (rect.width * render.width * frameW) /
          (rect.height * render.height * frameH);
      expect(aspect, closeTo(PhotoFrame.aspect, 0.03), reason: slot);
      expect(
        File(roomRenderAsset(slot, PhotoFrame.itemId)).existsSync(),
        isTrue,
        reason: slot,
      );
    }
  });

  group('сетка подгонки', () {
    const screen = Size(390, 844);
    final win = PhotoFrameCropScreen.windowRect(screen);
    const image = Size(3000, 2000);

    test('окно — внутри рамки, рамка — на экране', () {
      final frame = PhotoFrameCropScreen.frameRect(screen);
      expect(frame.left, greaterThan(0));
      expect(frame.right, lessThan(screen.width));
      expect(frame.top, greaterThan(0));
      expect(frame.bottom, lessThan(screen.height));
      expect(frame.contains(win.topLeft), isTrue);
      expect(frame.contains(win.bottomRight - const Offset(1, 1)), isTrue);
      expect(win.width / win.height, closeTo(PhotoFrame.aspect, 0.001));
    });

    test('наименьший масштаб закрывает окно целиком', () {
      final s = PhotoFrameCropScreen.coverScale(image, win);
      expect(image.width * s, greaterThanOrEqualTo(win.width - 1e-6));
      expect(image.height * s, greaterThanOrEqualTo(win.height - 1e-6));
      // и не больше нужного: одна сторона — впритык
      expect(
        (image.width * s - win.width).abs() < 1e-6 ||
            (image.height * s - win.height).abs() < 1e-6,
        isTrue,
      );
    });

    test('фото нельзя увести так, чтобы в рамке был пустой край', () {
      final s = PhotoFrameCropScreen.coverScale(image, win) * 1.5;
      for (final o in const [
        Offset(-10000, -10000),
        Offset(10000, 10000),
        Offset(10000, -10000),
        Offset(0, 0),
      ]) {
        final c = PhotoFrameCropScreen.clampOffset(o, s, image, win);
        final src = PhotoFrameCropScreen.sourceRect(c, s, win);
        expect(src.left, greaterThanOrEqualTo(-1e-6), reason: '$o');
        expect(src.top, greaterThanOrEqualTo(-1e-6), reason: '$o');
        expect(src.right, lessThanOrEqualTo(image.width + 1e-6), reason: '$o');
        expect(
          src.bottom,
          lessThanOrEqualTo(image.height + 1e-6),
          reason: '$o',
        );
        expect(
          src.width / src.height,
          closeTo(PhotoFrame.aspect, 0.001),
          reason: '$o',
        );
      }
    });
  });

  testWidgets('экран подгонки: сетка, «Переснять» и «Готово»', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final png = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 0, 300, 200),
        Paint()..color = const Color(0xFF7FA0C8),
      );
      final img = await recorder.endRecording().toImage(300, 200);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });

    PhotoCropResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<PhotoCropResult>(
                MaterialPageRoute(
                  builder: (_) =>
                      PhotoFrameCropScreen(bytes: Uint8List.fromList(png!)),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // пока фото расшифровывается, крутится колесо — pumpAndSettle не ждать;
    // расшифровка идёт не в тестовом времени
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(find.text('Двигай и увеличивай фото пальцами'), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-crop-area')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-crop-done')), findsOneWidget);

    // двигаем фото — окно остаётся закрытым
    await tester.drag(
      find.byKey(const ValueKey('photo-crop-area')),
      const Offset(400, 300),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('photo-crop-retake')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.retake, isTrue);
  });
}
