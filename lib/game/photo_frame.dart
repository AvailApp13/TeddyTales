import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Своё фото в рамке «мишка с сердцем» (заказчик 16.12, п. 24
/// `docs/plan-2026-12-12.md`; макет `24-1-photo-frame-mock.jpg`): игрок
/// снимает фото камерой или берёт из галереи, подгоняет по сетке
/// ([PhotoFrameCropScreen]), и фото встаёт в окно рамки с фильтром
/// «Тёплый пастельный»; рамка не меняется и фото её не закрывает.
///
/// Решения заказчика 16.12: делаем до выпуска; фильтр — «Тёплый
/// пастельный»; фото хранится **только на телефоне** (исключение из правила
/// 14.12 «выбор сохраняется на сервере»: фото детей в Китае — личные данные
/// несовершеннолетних, PIPL); только рамка «мишка с сердцем», на каком бы
/// месте стены она ни висела. Сверх ТЗ — `docs/irina-wishes.md`, №41.
abstract final class PhotoFrame {
  /// Вещь, в которую вставляется фото.
  static const String itemId = 'pic_heart';

  /// Рамка без картинки, окно прозрачное (из картинки магазина
  /// `assets/shop/items/pic_heart.webp`, ×2) — для экрана подгонки.
  static const String frameAsset =
      'assets/rooms/nursery/photo_frame_heart.webp';

  /// Окно рамки в долях её картинки (388 × 512: x 42…346, y 42…470 — замер
  /// по внутреннему краю дерева) и скругление окна (доля ширины картинки).
  static const Rect window = Rect.fromLTRB(
    42 / 388,
    42 / 512,
    346 / 388,
    470 / 512,
  );
  static const double windowRadius = 14 / 388;

  /// Пропорция окна (ширина / высота): 304 / 428 ≈ 0,71.
  static const double aspect = 304 / 428;

  /// Окно рамки в слое вещи на месте игровой (доли слоя) и скругление (доля
  /// ширины слоя) — по паспорту `assets_src/rooms/nursery3d/measure.json`:
  /// рамка вещи в кадре (`item_bbox_px`) × окно [window], относительно слоя
  /// (`layer_rect_px`), с 16.12 (картины ниже на 0,34 м).
  static const Map<String, (Rect, double)> layerWindow = {
    'nursery.wall_pic_right': (
      Rect.fromLTRB(0.1349, 0.1394, 0.7916, 0.8606),
      0.0302,
    ),
    'nursery.wall_pic_left': (
      Rect.fromLTRB(0.3686, 0.1344, 0.8648, 0.8598),
      0.0229,
    ),
    'nursery.wall_shelf': (Rect.fromLTRB(0.1319, 0.1394, 0.7745, 0.8606), 0.0296),
  };

  /// Размер сохраняемого фото, px: окно рамки ×2.
  static const Size outputSize = Size(608, 856);

  /// Фильтр «Тёплый пастельный» (макет `24-2-photo-filters.jpg`): светлее
  /// (×1,10 + 3 %), цвет и контраст мягче (×0,9), теплее (R ×1,03,
  /// B ×0,95), молочные тени (15 % кремового). Края уводит в кремовый
  /// [PhotoFramePicture].
  static const List<double> warmPastel = [
    0.8090, 0.0289, 0.0289, 0, 54.87, //
    0.0281, 0.7854, 0.0281, 0, 53.22, //
    0.0266, 0.0266, 0.7461, 0, 50.47, //
    0, 0, 0, 1, 0, //
  ];

  /// Кремовый цвет комнаты — к нему уходят края фото.
  static const Color cream = Color(0xFFFBF3E7);

  /// Фото в рамке сейчас; `null` — в рамке своя картинка.
  static final ValueNotifier<File?> photo = ValueNotifier<File?>(null);

  static String _owner = '';

  static String _key(String owner) => 'photo_frame.$owner';

  /// Чей мишка: фото помнится для каждого мишки на этом телефоне отдельно.
  static Future<void> load(String owner) async {
    if (owner.isEmpty || owner == _owner) return;
    _owner = owner;
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_key(owner));
      if (owner != _owner) return;
      final file = path == null ? null : File(path);
      photo.value = file != null && file.existsSync() ? file : null;
    } catch (_) {
      photo.value = null;
    }
  }

  /// Положить фото в рамку (PNG [bytes] размером [outputSize]). Каждое
  /// новое фото — новый файл: иначе картинка в комнате взялась бы из кеша.
  static Future<void> save(Uint8List bytes) async {
    final dir = await getApplicationDocumentsDirectory();
    final name = 'photo_frame_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    final old = photo.value;
    photo.value = file;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(_owner), file.path);
    if (old != null && old.path != file.path) {
      try {
        await old.delete();
      } catch (_) {}
    }
  }

  /// Вернуть в рамку её картинку.
  static Future<void> clear() async {
    final old = photo.value;
    photo.value = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(_owner));
    if (old != null) {
      try {
        await old.delete();
      } catch (_) {}
    }
  }

  /// Для тестов: забыть, чей мишка.
  @visibleForTesting
  static void reset() {
    _owner = '';
    photo.value = null;
  }
}
