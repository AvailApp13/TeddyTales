import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rive/rive.dart' show File, Artboard;
import 'package:teddy_tales/bear/baby_idle.dart';
import 'package:teddy_tales/bear/bear_file_cache.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/kitchen_baby.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

import 'support/rig_sim.dart';

/// Список по TestFlight 12.12, п. 13. Заказчик 13.12: «Нажимаю на
/// „Любовь“ — сердце, что было ранее, у неё не светится, и у мальчика оно
/// пропало».
///
/// Оба героя на его счетах — новорождённые: в игровой сидит малыш стадий
/// 1–2 (`NurseryBaby`), от рига — только голова, тело — картинка. Сердце на
/// груди, его ореол и отсвет на подбородке гасли вместе с телом рига (поза
/// `pose_body_off`): у малыша «Любовь» шла без сердца — у девочки с 12.12
/// («Вариант №1»; до того на стадии 1 она стояла «ребёнком» с сердцем).
/// Теперь у малыша тело гасит `pose_body_off_heart` — сердце не трогает
/// (`tool/rive/heart_body.py`, [RiveBearTrial.heartOnBody]).
///
/// Здесь — настоящий художник мишка на ключах рига
/// (`test/fixtures/rig_keys_<герой>.json`, `tool/rive/rig_keys.py`) со
/// всеми смесями приложения: покой, петли настроения, выбор вида глаза, рты,
/// поза тела. Сердце должно загореться во всю силу у «ребёнка» и у малыша в
/// игровой и погаснуть к концу «Любви»; на кухне и в кровати (тело закрыто
/// столом и одеялом) — не гореть.
void main() {
  const heart = [
    'face_heart_img',
    'face_heart_glow_img',
    'face_heart_bounce_img',
  ];

  for (final hero in const ['boy', 'girl']) {
    group(hero == 'boy' ? 'мальчик' : 'девочка', () {
      RigKeys? loaded;
      RigKeys keys() =>
          loaded ??= RigKeys.load('test/fixtures/rig_keys_$hero.json');

      /// Наибольшая прозрачность слоёв сердца за «Любовь» и в конце.
      (Map<String, double>, Map<String, double>) love({
        BabyIdle? baby,
        bool headOnly = false,
        bool heartOnBody = false,
        String mood = 'mood_normal',
      }) {
        final b = SimArtboard(keys());
        final p = bearPainterProbe()..attach(b);
        p
          ..holdStill = true
          ..seated = baby != null || headOnly
          ..headOnly = headOnly
          ..heartOnBody = heartOnBody;
        if (baby != null) p.baby = baby;
        p.setMood(mood);
        for (var i = 0; i < 60; i++) {
          p.advance(1 / 60);
        }
        p.play(BearFace.tenderness);
        final top = {for (final n in heart) n: 0.0};
        for (var i = 0; i < 60 * 5; i++) {
          p.advance(1 / 60);
          for (final n in heart) {
            final o = b.renderOpacity(n);
            if (o > top[n]!) top[n] = o;
          }
        }
        final end = {for (final n in heart) n: b.renderOpacity(n)};
        p.dispose();
        return (top, end);
      }

      test('в выгрузке рига — сердце и поза тела без сердца', () {
        final names = {for (final o in keys().objects) o['name']};
        for (final n in heart) {
          expect(names, contains(n), reason: 'python3 tool/rive/rig_keys.py');
        }
        expect(keys().animations, contains('pose_body_off_heart'));
      });

      test('«ребёнок»: в «Любви» сердце загорается и гаснет', () {
        for (final mood in const ['mood_normal', 'mood_happy', 'mood_sleepy']) {
          final (top, end) = love(mood: mood);
          for (final n in heart) {
            expect(top[n], greaterThan(0.95), reason: '$mood: $n');
            expect(end[n], lessThan(0.01), reason: '$mood: $n в конце');
          }
        }
      });

      test('малыш в игровой (тело — картинка): сердце загорается', () {
        for (final baby in const [BabyIdle.newbornRoom, BabyIdle.sittingRoom]) {
          for (final mood in const ['mood_normal', 'mood_happy']) {
            final (top, end) = love(
              baby: baby,
              headOnly: true,
              heartOnBody: true,
              mood: mood,
            );
            final who = baby.newborn ? 'новорождённый' : 'малыш';
            for (final n in heart) {
              expect(top[n], greaterThan(0.95), reason: '$who, $mood: $n');
              expect(end[n], lessThan(0.01), reason: '$who, $mood: $n в конце');
            }
          }
        }
      });

      test('кухня и кровать (тело закрыто): сердце не горит', () {
        for (final baby in const [null, BabyIdle.newbornTable]) {
          final (top, _) = love(baby: baby, headOnly: true);
          for (final n in heart) {
            expect(top[n], lessThan(0.01), reason: '${baby?.newborn}: $n');
          }
        }
      });
    });
  }

  group('кто показывает сердце на теле-картинке', () {
    const size = Size(393, 852);

    // Проверяются только настройки головы, файл мишка не нужен. Настоящий
    // `.riv` здесь не грузится: на Mac Codemagic нативный Rive в тестах не
    // поднимается, и тест без метки «rive» с настоящим файлом падал
    // (сборка 13.12, «Failed to open dynamic library»).
    late RiveFileCache<File> saved;
    setUp(() {
      saved = bearFiles;
      bearFiles = RiveFileCache<File>(
        load: (asset) async => _FakeFile(),
        free: (f) => f.dispose(),
      );
    });
    tearDown(() => bearFiles = saved);

    Future<RiveBearTrial> head(WidgetTester tester, Widget child) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(children: [Positioned.fill(child: child)]),
        ),
      );
      return tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));
    }

    testWidgets('малыш в игровой — да', (tester) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      for (final skin in BearSkin.values) {
        for (final look in const [BabyLook.newborn, BabyLook.sitting]) {
          final trial = await head(
            tester,
            NurseryBaby(
              key: ValueKey('$skin $look'),
              look: look,
              skin: skin,
              frame: RoomFrame.of(size, RoomKind.nursery),
              cue: cue,
              mood: BearMood.normal,
              trait: BearTrait.active,
            ),
          );
          expect(trial.headOnly, isTrue);
          expect(trial.heartOnBody, isTrue, reason: '$skin $look');
        }
      }
    });

    testWidgets('малыш за столом — нет (тело закрыто столом)', (tester) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      final trial = await head(
        tester,
        KitchenBaby(
          cue: cue,
          mood: BearMood.normal,
          trait: BearTrait.active,
          newborn: true,
        ),
      );
      expect(trial.headOnly, isTrue);
      expect(trial.heartOnBody, isFalse);
    });
  });
}

/// Файл мишка без нативного Rive: артбордов нет, мишка не рисуется.
class _FakeFile extends Fake implements File {
  @override
  Artboard? artboard(String name, {bool frameOrigin = true}) => null;

  @override
  Artboard? defaultArtboard({bool frameOrigin = true}) => null;

  @override
  void dispose() {}
}
