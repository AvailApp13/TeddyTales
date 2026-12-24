import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/item_groups.dart';
import 'package:teddy_tales/game/item_metrics.dart';
import 'package:teddy_tales/game/shop_items.dart';

/// Размеры вещей (задача заказчика 20.09 «расстановка должна быть правильной»).
///
/// Таблица размеров говорит, какой ширины вещь в метрах и какой она формы.
/// Форма — не выдумка, а свойство картинки: комната считает по ней высоту.
/// Разъедутся таблица и картинка — вещь встанет растянутой или сплюснутой, и
/// заметить это на глаз будет тем труднее, чем меньше вещь.
void main() {
  test('у каждой вещи с картинкой есть размер', () {
    for (final item in ItemCatalog.all) {
      // Стены и пол — не вещь в слоте, а слой на всю комнату: размера нет.
      if (!item.photo || item.isSurface) continue;
      expect(metricsOf(item.id), isNotNull, reason: 'нет размера у ${item.id}');
    }
  });

  test('в таблице нет размеров от несуществующих вещей', () {
    final ids = {for (final item in ItemCatalog.all) item.id};
    for (final id in itemMetrics.keys) {
      expect(ids, contains(id));
    }
  });

  group('Размер задаёт подкатегория', () {
    test('все ковры одного размера, и это размер подкатегории', () {
      // Главная просьба заказчика 21.09: «последующие добавленные ковры
      // должны быть ровно такого же размера, чтобы они ложились всегда и мы
      // их каждый раз не подгоняли». Ковёр, которому размер подогнали руками,
      // — это возвращение к тому, с чего начали.
      final rugs = [
        for (final item in ItemCatalog.all)
          if (item.group == ItemGroup.rugs && metricsOf(item.id) != null) item,
      ];

      expect(rugs, isNotEmpty);
      for (final rug in rugs) {
        expect(
          metricsOf(rug.id)!.metres,
          ItemGroup.rugs.metres,
          reason: '${rug.id} подогнан руками',
        );
        expect(metricsOf(rug.id)!.fit, ItemFit.rug, reason: rug.id);
      }
    });

    test('новая вещь получает размер своего рода', () {
      // Проверка обещания целиком: у всех вещей, кроме считанных исключений,
      // ширина — это ширина подкатегории. Значит, прислали картинку, завели
      // строку в каталоге — и вещь уже нужного размера.
      final own = [
        for (final item in ItemCatalog.all)
          if (metricsOf(item.id) != null &&
              metricsOf(item.id)!.metres != item.group.metres)
            item.id,
      ];

      expect(own..sort(), [
        'armchair_bean',
        'armchair_wing',
        'plant',
        'shelf_house',
      ]);
    });

    test('у каждой подкатегории, куда что-то ставят, есть размер', () {
      for (final group in ItemGroup.values) {
        expect(
          group.metres != null,
          group.placeable,
          reason: 'у ${group.name} размер и повадка разошлись',
        );
      }
    });

    test('вещи из одной подкатегории держатся одинаково', () {
      // Иначе подкатегория перестаёт что-либо обещать: «ковёр» — это вещь,
      // которая лежит, а не иногда лежит, а иногда висит.
      for (final item in ItemCatalog.all) {
        final size = metricsOf(item.id);
        if (size == null) continue;
        expect(size.fit, item.group.fit, reason: item.id);
      }
    });
  });

  test('пропорция в таблице — это пропорция картинки', () async {
    for (final entry in itemMetrics.entries) {
      final file = File('assets/shop/items/${entry.key}.webp');
      expect(file.existsSync(), isTrue, reason: 'нет картинки ${entry.key}');

      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      final aspect = frame.image.height / frame.image.width;
      frame.image.dispose();
      codec.dispose();

      expect(
        entry.value.aspect,
        closeTo(aspect, 0.005),
        reason:
            'у ${entry.key} в таблице ${entry.value.aspect}, '
            'а картинка ${aspect.toStringAsFixed(3)}',
      );
    }
  });

  test('картинка обрезана впритык к вещи', () async {
    // Поле вокруг вещи ломает размер: комната меряет вещь по краям файла, и
    // лишние пустые точки превращаются в лишние сантиметры. До 21.09 поле
    // было у каждой вещи своё — отсюда и разнобой на экране заказчика.
    //
    // Одно поле — нарочно: у «Растения» (24.12, `tool/cut_plant.py`) справа
    // место заняли длинные листья, слева оставлено столько же пустого, чтобы
    // кашпо осталось там, где было. Ширина вещи считается вместе с ним.
    const emptyLeft = {'plant': 42};
    for (final id in itemMetrics.keys) {
      final codec = await ui.instantiateImageCodec(
        await File('assets/shop/items/$id.webp').readAsBytes(),
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = (await image.toByteData())!;

      var left = image.width, right = -1, top = image.height, bottom = -1;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          final alpha = data.getUint8((y * image.width + x) * 4 + 3);
          if (alpha <= 8) continue;
          if (x < left) left = x;
          if (x > right) right = x;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
      image.dispose();
      codec.dispose();

      final pad = emptyLeft[id] ?? 0;
      expect(left, inInclusiveRange(pad, pad + 1), reason: '$id: поле слева');
      expect(top, lessThanOrEqualTo(1), reason: '$id: поле сверху');
      expect(
        right,
        greaterThanOrEqualTo(image.width - 2),
        reason: '$id: поле справа',
      );
      expect(
        bottom,
        greaterThanOrEqualTo(image.height - 2),
        reason: '$id: поле снизу',
      );
    }
  });

  test('кашпо «Растения» — прежнего размера и на прежнем месте', () async {
    // Заказчик 24.12: дорисовать кончики листьев, остальное не трогать.
    // Картинка стала шире (279 → 369 точек), и вместе с ней — ширина в метрах
    // и поля по бокам. Кашпо должно остаться той же ширины и так же далеко
    // от середины картинки — на неё вещь и ставится.
    final codec = await ui.instantiateImageCodec(
      await File('assets/shop/items/plant.webp').readAsBytes(),
    );
    final image = (await codec.getNextFrame()).image;
    final data = (await image.toByteData())!;
    final size = metricsOf('plant')!;
    final metre = image.width / size.metres;
    // Самое широкое место кашпо — 380-я строка из 438.
    final row = (image.height * 380 / 438).round();
    var left = image.width, right = -1;
    for (var x = 0; x < image.width; x++) {
      if (data.getUint8((row * image.width + x) * 4 + 3) <= 128) continue;
      if (x < left) left = x;
      if (x > right) right = x;
    }
    // До 24.12: 0,45 м на 279 точек, кашпо — точки 79…227, пропорция 1,570.
    const before = 0.45 / 279;
    expect((right + 1 - left) / metre, closeTo(149 * before, 0.002));
    expect(
      ((left + right + 1) / 2 - image.width / 2) / metre,
      closeTo((153.5 - 279 / 2) * before, 0.002),
    );
    expect(size.heightMetres, closeTo(0.45 * 1.570, 0.002));
    image.dispose();
    codec.dispose();
  });
}
