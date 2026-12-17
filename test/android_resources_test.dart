import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/notifications/notification_service.dart';

/// Android к встрече (12.12, КП 17.2): иконка из иконки App Store, белый
/// значок уведомлений, заставка Android 12+, имя на трёх языках, подпись
/// только ключом Codemagic. Android SDK в среде тестов нет — проверяются
/// сами файлы проекта (`tool/android_icon.py`, `docs/release-android.md`).
void main() {
  const res = 'android/app/src/main/res';
  String read(String path) => File(path).readAsStringSync();

  /// Ширина и высота PNG — из заголовка IHDR.
  (int, int) pngSize(String path) {
    final b = File(path).readAsBytesSync();
    int be(int o) =>
        (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    return (be(16), be(20));
  }

  const densities = {
    'mdpi': 1.0,
    'hdpi': 1.5,
    'xhdpi': 2.0,
    'xxhdpi': 3.0,
    'xxxhdpi': 4.0,
  };

  test('значок уведомлений — свой белый вектор, релиз его не выбрасывает', () {
    final icon = File('$res/drawable/${NotificationService.statusIcon}.xml');
    expect(icon.existsSync(), isTrue, reason: 'нет ${icon.path}');
    final xml = icon.readAsStringSync();
    expect(xml, contains('<vector'));
    expect(xml, contains('android:width="24dp"'));
    // Строка состояния берёт только прозрачность: всё — белым.
    final colors = RegExp(
      r'fillColor="([^"]+)"',
    ).allMatches(xml).map((m) => m[1]);
    expect(colors, everyElement('#FFFFFFFF'));
    // Не фото-иконка: '@mipmap/ic_launcher' была бы белым квадратом.
    expect(NotificationService.statusIcon, isNot(contains('mipmap')));
    expect(
      read('$res/raw/keep.xml'),
      contains('@drawable/${NotificationService.statusIcon}'),
    );
    expect(
      read('lib/notifications/notification_service.dart'),
      isNot(contains("AndroidInitializationSettings('@mipmap/ic_launcher')")),
    );
  });

  test('адаптивная иконка: фон, передний план, монохромный слой', () {
    for (final name in ['ic_launcher', 'ic_launcher_round']) {
      final xml = read('$res/mipmap-anydpi-v26/$name.xml');
      expect(xml, contains('@mipmap/ic_launcher_background'));
      expect(xml, contains('@mipmap/ic_launcher_foreground'));
      expect(xml, contains('@drawable/ic_launcher_monochrome'));
    }
    expect(
      File('$res/drawable/ic_launcher_monochrome.xml').existsSync(),
      isTrue,
    );
  });

  test('иконка во всех плотностях нужного размера', () {
    densities.forEach((name, px) {
      final dir = '$res/mipmap-$name';
      for (final layer in [
        'ic_launcher_foreground',
        'ic_launcher_background',
      ]) {
        final side = (108 * px).round();
        expect(pngSize('$dir/$layer.png'), (side, side), reason: '$dir/$layer');
      }
      for (final legacy in ['ic_launcher', 'ic_launcher_round']) {
        final side = (48 * px).round();
        expect(pngSize('$dir/$legacy.png'), (
          side,
          side,
        ), reason: '$dir/$legacy');
      }
    });
    expect(pngSize('docs/release/google-play-icon-512.png'), (512, 512));
  });

  test('манифест: имя из строк на трёх языках, круглая иконка', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:label="@string/app_name"'));
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    expect(manifest, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
    for (final values in ['values', 'values-ru', 'values-zh']) {
      expect(
        read('$res/$values/strings.xml'),
        contains('<string name="app_name">Teddy Tales</string>'),
        reason: values,
      );
    }
  });

  test('заставка Android 12+ — цвет ковра, как сцена загрузки', () {
    final carpet = RegExp(
      r'android:color="(#[0-9A-Fa-f]{8})"',
    ).firstMatch(read('$res/drawable/launch_background.xml'))![1]!;
    for (final values in ['values-v31', 'values-night-v31']) {
      final xml = read('$res/$values/styles.xml');
      expect(
        xml,
        contains(
          '<item name="android:windowSplashScreenBackground">$carpet</item>',
        ),
        reason: values,
      );
    }
  });

  test('подпись: ключ только из Codemagic, AAB без ключа не собирается', () {
    final gradle = read('android/app/build.gradle.kts');
    expect(gradle, contains('System.getenv("CM_KEYSTORE_PATH")'));
    expect(gradle, contains('AAB для Google Play без ключа подписи не'));
    expect(gradle, isNot(contains('key.properties')));
    // Файлов ключей в проекте нет.
    final keys = Directory('android')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.jks') || f.path.endsWith('.keystore'));
    expect(keys, isEmpty);

    final yaml = read('codemagic.yaml');
    final apk = yaml.substring(
      yaml.indexOf('  android-apk:'),
      yaml.indexOf('  android-apk-preview:'),
    );
    expect(apk, contains('android_signing:'));
    expect(apk, contains('- teddytales_upload'));
  });
}
