// Картинки внутри ригов — WebP без потерь (заказчик 12.12, вес сборки:
// −2,46 МБ у мальчика, −1,38 МБ у девочки). Риг, собранный без шага
// `tool/rive/riv_webp.py` (другая ветка, старый скрипт), снова несёт PNG —
// тест напоминает перевести. Читает только байты файла, без rive_native.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Сколько раз [needle] встречается в [hay].
int count(Uint8List hay, List<int> needle) {
  var n = 0;
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var k = 0; k < needle.length; k++) {
      if (hay[i + k] != needle[k]) continue outer;
    }
    n++;
  }
  return n;
}

void main() {
  const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  const webp = [0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x4C]; // WEBPVP8L

  for (final rig in [kBoyFaceV2Asset, kGirlFaceV2Asset]) {
    test('$rig: картинки — WebP без потерь, PNG нет', () {
      final bytes = File(rig).readAsBytesSync();
      expect(
        count(bytes, png),
        0,
        reason: 'в риге остались PNG — python3 tool/rive/riv_webp.py',
      );
      expect(count(bytes, webp), greaterThan(0));
    });
  }
}
