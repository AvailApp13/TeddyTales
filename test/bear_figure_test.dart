import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/bear_figure.dart';
import 'package:teddy_tales/game/hit_mask.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/figure_hit.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Мишка ловит нажатие только по своей фигуре (заказчик 06.12, U-22).
///
/// Было: «ребёнок» ловил касание во всём квадрате 1,2 × рост — комод
/// справа, растение в углу, подлокотник кресла и пустая стена отвечали
/// репликой мишка, окно вещи не открывалось. У лежащего новорождённого —
/// так же: голова рига ловила касание во всём своём квадрате.
void main() {
  // Точки артборда 1024 (мишка вписан по меньшей стороне, стопы внизу).
  bool hit(HitMask m, double x, double y) => m.contains(x / 1024, y / 1024);

  group('Фигура «ребёнка»', () {
    for (final (name, figure) in [
      ('мальчик', childBoyFigure),
      ('девочка', childGirlFigure),
    ]) {
      test('$name: голова, животик и стопы — да; рядом с ним — нет', () {
        expect(hit(figure, 512, 400), isTrue, reason: 'лицо');
        expect(hit(figure, 512, 680), isTrue, reason: 'животик');
        expect(hit(figure, 420, 940), isTrue, reason: 'стопа');
        // Квадрат мишка шире его самого: по бокам — мебель и стена.
        expect(hit(figure, 60, 600), isFalse, reason: 'слева, у кресла');
        expect(hit(figure, 980, 600), isFalse, reason: 'справа, у комода');
        expect(hit(figure, 120, 150), isFalse, reason: 'стена над плечом');
        expect(hit(figure, 900, 980), isFalse, reason: 'пол у ног');
      });
    }
  });

  test('мальчик: уши по игрушке (08.12) — ухо ловит касание', () {
    // середина видимой части нового уха (мир рига, `tool/rive/boy_ears.py`)
    expect(hit(childBoyFigure, 356, 265), isTrue, reason: 'левое ухо');
    expect(hit(childBoyFigure, 662, 263), isTrue, reason: 'правое ухо');
    // над кончиком уха — стена
    expect(hit(childBoyFigure, 300, 170), isFalse, reason: 'над левым ухом');
    expect(hit(childBoyFigure, 730, 170), isFalse, reason: 'над правым ухом');
  });

  test('малыш: голова и тело — по себе', () {
    expect(hit(babyHeadFigure, 512, 420), isTrue);
    expect(hit(babyHeadFigure, 100, 900), isFalse);
    // Тело — доли своей картинки: середина — да, углы — нет.
    expect(babySitFigure.contains(0.02, 0.02), isFalse);
    expect(babySitFigure.contains(0.98, 0.98), isFalse);
    expect(babySitFigure.contains(0.4, 0.6), isTrue);
  });

  testWidgets('мимо фигуры касание уходит к тому, что под мишком', (
    tester,
  ) async {
    var bear = 0;
    var under = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => under++,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: 400,
              height: 400,
              child: FigureHit.mask(
                mask: childBoyFigure,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => bear++,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.tapAt(const Offset(200, 265)); // животик
    expect((bear, under), (1, 0));
    await tester.tapAt(const Offset(20, 230)); // сбоку, где мебель
    expect((bear, under), (1, 1));
  });

  testWidgets('новорождённый: тап по телу — «погладить», мимо — нет', (
    tester,
  ) async {
    const size = Size(430, 932);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final frame = RoomFrame.of(size, RoomKind.nursery);
    final cue = BearFaceCue();
    addTearDown(cue.dispose);
    var pets = 0;
    var under = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => under++,
              ),
            ),
            Positioned.fill(
              child: NurseryBaby(
                look: BabyLook.newborn,
                frame: frame,
                cue: cue,
                mood: BearMood.normal,
                trait: BearTrait.active,
                onTap: () => pets++,
              ),
            ),
          ],
        ),
      ),
    );
    final u = NurseryBaby.unit(frame);
    final o = NurseryBaby.origin(frame);
    final body = BabyBody.place(o, u, BabyBody.sitBox);
    // Середина тела (под головой) — малыш.
    await tester.tapAt(
      Offset(body.left + 0.4 * body.width, body.top + 0.6 * body.height),
    );
    expect((pets, under), (1, 0));
    // Угол прямоугольника тела — пустой пол.
    final corner = Offset(body.left + 4, body.bottom - 4);
    await tester.tapAt(corner);
    expect((pets, under), (1, 1));
  }, tags: ['rive']);
}
