// Мишка за кухонным столом (список по TestFlight 12.12, пункты 5 и 7).
// Грузит виджеты с настоящим ригом (rive_native) — метка «rive», см.
// dart_test.yaml.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/widgets/bedroom_scene.dart';
import 'package:teddy_tales/widgets/kitchen_baby.dart';
import 'package:teddy_tales/widgets/kitchen_bear.dart';

/// Кадр кухни, px.
const double _w = 941;
const double _h = 1672;

/// Середина и низ рамки (px кадра).
double _cx(Rect r) => (r.left + r.width / 2) * _w;
double _bottom(Rect r) => (r.top + r.height) * _h;

void main() {
  late BearFaceCue cue;
  setUp(() => cue = BearFaceCue());
  tearDown(() => cue.dispose());

  RiveBearTrial bear(WidgetTester tester) =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));

  Widget frame(Widget child) =>
      MaterialApp(home: SizedBox(width: 400, height: 711, child: child));

  // П. 5: тело рига за столом спрятано, а низ капюшона пришит к горловине
  // весами кофты рига, у плеч — и весами рук: невидимые руки тянули углы
  // капюшона шипами и «крыльями» поверх прежней кофты. За столом руки,
  // бока и ключицы рига стоят в покое.
  group('за столом руки рига в покое (капюшон не рвётся)', () {
    for (final skin in BearSkin.values) {
      testWidgets('«ребёнок» — ${skin.name}', (tester) async {
        await tester.pumpWidget(
          frame(
            KitchenBear(
              cue: cue,
              mood: BearMood.normal,
              trait: BearTrait.calm,
              skin: skin,
            ),
          ),
        );
        expect(bear(tester).headOnly, isTrue);
        expect(bear(tester).armsAtRest, isTrue);
      });

      testWidgets('малыш — ${skin.name}', (tester) async {
        for (final newborn in [true, false]) {
          await tester.pumpWidget(
            frame(
              KitchenBaby(
                key: ValueKey(newborn),
                cue: cue,
                mood: BearMood.normal,
                trait: BearTrait.calm,
                skin: skin,
                newborn: newborn,
              ),
            ),
          );
          expect(bear(tester).headOnly, isTrue);
          expect(bear(tester).armsAtRest, isTrue, reason: 'newborn $newborn');
        }
      });
    }

    testWidgets('в других сценах руки ведут клипы, как было', (tester) async {
      await tester.pumpWidget(frame(RiveBearTrial(cue: cue)));
      expect(bear(tester).armsAtRest, isFalse);
      await tester.pumpWidget(
        frame(
          BedroomScene(
            cue: cue,
            mood: BearMood.normal,
            trait: BearTrait.calm,
            asleep: false,
          ),
        ),
      );
      expect(bear(tester).armsAtRest, isFalse);
    });
  });

  // П. 7 (решение заказчика 12.12: «за основу посадки взять мальчика»):
  // лапы девочки — на той же высоте, на том же расстоянии от тела и того же
  // размера, что у мальчика. До 12.12 её лапы лежали у самых краёв (центры
  // на 161 px от середины головы против 109–117 у мальчика), рукава
  // торчали в стороны.
  group('лапы девочки за столом — как у мальчика', () {
    test('на той же высоте: низ лапы на линии лап мальчика', () {
      expect(
        _bottom(KitchenBear.girlPawLeft),
        closeTo(_bottom(KitchenBear.pawLeft), 3),
      );
      expect(
        _bottom(KitchenBear.girlPawRight),
        closeTo(_bottom(KitchenBear.pawRight), 3),
      );
    });

    test('на том же расстоянии от тела', () {
      // середина головы «ребёнка» — x 466 кадра
      const head = 466.0;
      final boyL = head - _cx(KitchenBear.pawLeft);
      final boyR = _cx(KitchenBear.pawRight) - head;
      final girlL = head - _cx(KitchenBear.girlPawLeft);
      final girlR = _cx(KitchenBear.girlPawRight) - head;
      expect(girlL, closeTo(boyL, 8));
      expect(girlR, closeTo(boyR, 12));
      // и ближе к телу, чем было (центры лап — 161 px от середины)
      expect(girlL, lessThan(130));
      expect(girlR, lessThan(130));
    });

    test('того же размера и в ширину кофты мальчика', () {
      expect(
        KitchenBear.girlPawLeft.width,
        closeTo(KitchenBear.pawLeft.width, KitchenBear.pawLeft.width * 0.15),
      );
      expect(
        KitchenBear.girlPawRight.width,
        closeTo(KitchenBear.pawRight.width, KitchenBear.pawRight.width * 0.15),
      );
      // рукава не торчат в стороны: рамка кофточки с рукавами — в ширину
      // кофты мальчика (до 12.12 — на 19 % шире)
      expect(
        KitchenBear.girlBody.width,
        closeTo(KitchenBear.body.width, KitchenBear.body.width * 0.03),
      );
      expect(_cx(KitchenBear.girlBody), closeTo(_cx(KitchenBear.body), 6));
    });
  });
}
