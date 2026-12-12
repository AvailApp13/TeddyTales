import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/widgets/cradle_canopy_follow.dart';
import 'package:teddy_tales/widgets/cradle_scene.dart';

/// Спальня новорождённого (02.12): числа сцены — из вывода
/// `tool/rooms/cut_cradle_room.py`; перерезали слои — числа должны совпасть.
void main() {
  final geo =
      jsonDecode(
            File(
              'assets_src/rooms/bedroom_cradle/geometry.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  List<double> nums(String key) =>
      (geo[key] as List).map((v) => (v as num).toDouble()).toList();

  test('рамки слоёв и голова — как нарезал инструмент', () {
    final c = nums('cradle');
    expect(CradleScene.cradle.left, closeTo(c[0], 1e-5));
    expect(CradleScene.cradle.top, closeTo(c[1], 1e-5));
    expect(CradleScene.cradle.width, closeTo(c[2], 1e-5));
    expect(CradleScene.cradle.height, closeTo(c[3], 1e-5));
    final k = nums('canopy');
    expect(CradleScene.canopy.left, closeTo(k[0], 1e-5));
    expect(CradleScene.canopy.top, closeTo(k[1], 1e-5));
    expect(CradleScene.canopy.width, closeTo(k[2], 1e-5));
    expect(CradleScene.canopy.height, closeTo(k[3], 1e-5));
    final toy = nums('toy');
    expect(CradleScene.toy.left, closeTo(toy[0], 1e-5));
    expect(CradleScene.toy.top, closeTo(toy[1], 1e-5));
    expect(CradleScene.toy.width, closeTo(toy[2], 1e-5));
    expect(CradleScene.toy.height, closeTo(toy[3], 1e-5));
    final h = nums('head_box');
    expect(CradleScene.headAt.dx, closeTo(h[0], 1e-5));
    expect(CradleScene.headAt.dy, closeTo(h[1], 1e-5));
    expect(CradleScene.headSide, closeTo(h[2], 1e-5));
    final n = nums('neck_in_box');
    expect(CradleScene.neck.dx, closeTo(n[0], 1e-5));
    expect(CradleScene.neck.dy, closeTo(n[1], 1e-5));
    final m = nums('mouth_in_cradle');
    expect(CradleScene.mouth.dx, closeTo(m[0], 1e-5));
    expect(CradleScene.mouth.dy, closeTo(m[1], 1e-5));
    final p = nums('pivot');
    expect(CradleScene.pivot.dx, closeTo(p[0], 1e-5));
    expect(CradleScene.pivot.dy, closeTo(p[1], 1e-5));
    expect(CradleScene.crownBottom, closeTo(geo['crown_bottom'] as num, 1e-5));
    expect(
      -CradleScene.headAngle * 180 / 3.141592653589793,
      closeTo(geo['head_angle_deg'] as num, 1e-6),
    );
  });

  // Заказчик 02.12 (IMG_3338): при зевке рот виден целиком. Отворот под
  // ртом опущен складкой; на вдохе край у рта не поднимается (подбородок не
  // дышит), грудка — как была.
  test('у рта одеяльце не дышит, грудка дышит', () {
    final atMouth = CradleScene.breathBump(
      CradleScene.mouth.dx,
      CradleScene.mouth.dy,
    );
    final atChest = CradleScene.breathBump(
      CradleScene.chest.dx,
      CradleScene.chest.dy,
    );
    final px = CradleScene.chestRise * CradleScene.cradle.height * 1672;
    expect(atMouth * px * 1.5, lessThan(0.5)); // меньше полпикселя кадра
    expect(atChest, greaterThan(0.9));
  });

  test('качание: с места, не больше 2,5°, тихо затухает', () {
    expect(CradleScene.rockAt(0).angle, 0);
    var peak = 0.0;
    for (var t = 0.0; t < CradleScene.rockTotal; t += 0.01) {
      final r = CradleScene.rockAt(t);
      peak = r.angle.abs() > peak ? r.angle.abs() : peak;
      expect(r.angle.abs(), lessThanOrEqualTo(CradleScene.rockAngle + 1e-9));
      expect(r.sway.abs(), lessThanOrEqualTo(CradleScene.swaySpan + 1e-9));
    }
    expect(peak, greaterThan(CradleScene.rockAngle * 0.95));
    final end = CradleScene.rockAt(CradleScene.rockTotal + 0.01);
    expect(end.angle, 0);
    expect(end.sway, 0);
    // Без рывков: за кадр 1/60 с наклон меняется плавно.
    for (var t = 0.0; t < CradleScene.rockTotal; t += 1 / 60) {
      final d =
          (CradleScene.rockAt(t + 1 / 60).angle - CradleScene.rockAt(t).angle)
              .abs();
      expect(d, lessThan(0.003));
    }
  });

  // Облако сна закрывает углы ролика самой сценой: колыбель там наклонена
  // так же, как на экране (проверка 02.12 — была «заплатка» голой стены).
  testWidgets('заплатка облака сна качается вместе с колыбелью', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 400, height: 711, child: CradleScene.wall()),
      ),
    );
    CradleScene.rockNow.value = (angle: 0.04, time: 1.0, fade: 1.0);
    await tester.pump();
    final m = tester.widget<Transform>(find.byType(Transform).first).transform;
    expect(math.atan2(m.entry(1, 0), m.entry(0, 0)), closeTo(0.04, 1e-9));
    CradleScene.rockNow.value = CradleScene.still;
    await tester.pump();
    final rest = tester
        .widget<Transform>(find.byType(Transform).first)
        .transform;
    expect(rest.entry(1, 0), closeTo(0, 1e-12));
  });

  // Малышка девочки в той же колыбели (заказчик 12.12: «Вариант №1»;
  // «колыбель — голубая, как сейчас»): голова рига — девочки, держится до
  // конца затухания (ключ на главном экране — с героем).
  // Метка «rive»: тест грузит настоящий риг через rive_native — на Mac-машине
  // Codemagic движка нет (librive_native.dylib), тест там падал (сборка 12.12);
  // идёт здесь, на Linux, перед отправкой (dart_test.yaml).
  for (final skin in BearSkin.values) {
    testWidgets('в колыбели голова рига героя: $skin', tags: 'rive', (
      tester,
    ) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      Widget scene({bool asleep = false}) => MediaQuery(
        data: const MediaQueryData(size: Size(400, 711)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 711,
            child: CradleScene(cue: cue, skin: skin, asleep: asleep),
          ),
        ),
      );
      await tester.pumpWidget(scene());
      // уложили — колыбель качается (тикер сцены заведён: без него сцена
      // при снятии заводит его в dispose — так было и до малышки девочки)
      await tester.pumpWidget(scene(asleep: true));
      await tester.pump(const Duration(milliseconds: 100));
      final rig = tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));
      expect(rig.skin, skin);
      expect(rig.keepSkin, isTrue);
      expect(rig.headOnly, isTrue);
    });
  }

  // Левое полотнище висит перед стойкой изголовья: у колыбели ткань идёт
  // вместе с ней, у короны — своим колыханием (заказчик 02.12: полотнище
  // не должно отрываться от колыбели).
  test('полотнище у изголовья идёт за колыбелью, у короны — нет', () {
    const cols = kCanopyCols + 1;
    expect(kCanopyFollow.length, cols * (kCanopyRows + 1));
    expect(kCanopyFollow.every((v) => v >= 0 && v <= 1), isTrue);
    const k = CradleScene.canopy;
    int node(double x, double y) {
      final c = ((x / 941 - k.left) / k.width * kCanopyCols).round();
      final r = ((y / 1672 - k.top) / k.height * kCanopyRows).round();
      return r * cols + c;
    }

    // Стойка изголовья под полотнищем и угол с огоньками — целиком с ней.
    expect(kCanopyFollow[node(190, 1000)], 1);
    expect(kCanopyFollow[node(205, 860)], 1);
    // Корона и ткань за колыбелью справа — своим ходом.
    final crownRow =
        ((CradleScene.crownBottom - k.top) / k.height * kCanopyRows).floor();
    for (var c = 0; c < cols; c++) {
      expect(kCanopyFollow[crownRow * cols + c], 0);
    }
    expect(kCanopyFollow[node(600, 800)], 0);
    // У пола ткань лежит: вес гаснет.
    expect(kCanopyFollow[node(120, 1255)], 0);
  });
}
