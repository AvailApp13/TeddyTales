/// Фон комнаты: две стены углом, пол с глубиной, окно и расставленные вещи.
///
/// Это габаритная сборка («блокаут») для утверждения размерного ряда:
/// каждый размещённый предмет рисуется эмодзи-заглушкой ровно того размера,
/// который задан в `room_layout.dart`, с поправкой на план глубины. Дизайнер
/// интерьера смотрит на эту сцену и на `docs/room-design-v1.md` и отрисовывает
/// предметы в тех же габаритах — тогда готовый арт встанет на место заглушек
/// без переразметки.
///
/// Комната показана углом со смещением влево: левая стена уходит под углом,
/// задняя ровная, пол уходит вглубь. Так устроен кадр в `room-design-v1.md`,
/// и так он держит три плана глубины — без них комната не вмещает каталог.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/room_camera.dart';
import '../game/room_kind.dart';
import '../game/room_layout.dart';

/// Где на экране лежит кадр комнаты и всё, что к нему привязано.
///
/// Появился, когда комната поехала на весь экран телефона (задача заказчика
/// 20.09). До этого сцена была карточкой примерно той же формы, что и кадр
/// фона, и доли кадра совпадали с долями сцены. На телефоне они не совпадают,
/// и все числа — линия пола, точка схода, рост мишки — остались долями
/// **кадра**, а не экрана. Иначе мишка менял бы размер от модели телефона.
///
/// Как кадр ложится на экран, зависит от того, нарисован ли на нём потолок
/// ([RoomCamera.hasCeiling]).
class RoomFrame {
  const RoomFrame._(
    this.scene,
    this.rect,
    this.camera,
    this.tablet, {
    this.fitted = false,
  });

  /// Вся сцена — весь экран.
  final Size scene;

  /// Кадр комнаты внутри неё.
  final Rect rect;

  /// Чем снята эта комната.
  final RoomCamera camera;

  /// Планшет (`TabletScale.isTablet`): срез пола и рост мишки — свои.
  final bool tablet;

  /// Кадр вписан по ширине длинного экрана ([RoomCamera.fitWidth], п. 28):
  /// над ним полоса [topStretch], мишка — от высоты кадра.
  final bool fitted;

  /// Кадр комнаты [room] на сцене [scene].
  ///
  /// [tablet] — экран планшета (`TabletScale.isTablet`). Только тогда кадр
  /// срезается сначала снизу ([RoomCamera.tabletFloorCrop]) и мишка растёт по
  /// кадру ([bearHeight]); на телефоне всё прежнее в любом состоянии — и
  /// когда над комнатой открыта клавиатура, и в разделённом экране (второй
  /// осмотр 01.12: раньше это решала пропорция сцены). [topReserve] — низ
  /// шапки на сцене: под него выводится [RoomCamera.tabletTopKeep].
  ///
  /// [focusX] — доля ширины кадра, которую поставить посередине экрана, когда
  /// кадр шире экрана (телефон): спальня новорождённого сдвигает кадр, чтобы
  /// колыбель не срезалась справа (02.12). Кадр по-прежнему закрывает экран
  /// целиком; `null` — посередине, как всегда.
  factory RoomFrame.of(
    Size scene,
    RoomKind room, {
    bool tablet = false,
    double topReserve = 0,
    double? focusX,
  }) {
    final camera = cameraOf(room);

    // Спальня и ванная на экране длиннее 9:16 (п. 28, заказчик 16.12,
    // вариант А): вся ширина картинки, кадр прижат к низу; полосу сверху
    // занимает продолжение верха картинки ([topStretch]). Колыбели сдвиг
    // ([focusX]) больше не нужен — кадр не срезан по бокам.
    if (camera.fitWidth &&
        !tablet &&
        scene.width / scene.height <
            fitWidthBelow * camera.artWidth / camera.artHeight) {
      final height = scene.width * camera.artHeight / camera.artWidth;
      return RoomFrame._(
        scene,
        Rect.fromLTWH(0, scene.height - height, scene.width, height),
        camera,
        tablet,
        fitted: true,
      );
    }

    if (camera.hasCeiling) {
      // Потолок нарисован — кадр закрывает экран целиком, лишнее уходит за
      // края. Прижат к низу: срезать можно потолок, но не пол, иначе мишка
      // встанет ниже края экрана.
      final size = _cover(scene, camera);
      // Планшет (01.12): лишняя высота уходит сначала вниз, за край — там
      // пол, — и лишь остаток срезает верх ([RoomCamera.tabletFloorCrop]).
      // Где верху хватает и меньшего среза ([RoomCamera.tabletTopKeep]), пол
      // срезается ровно на столько. На телефоне сдвига нет.
      var drop = 0.0;
      if (tablet) {
        drop = math.min(
          math.max(0.0, size.height - scene.height),
          camera.tabletFloorCrop * size.height,
        );
        final keep = camera.tabletTopKeep;
        if (keep != null) {
          final top = scene.height - size.height + keep * size.height;
          drop = math.min(drop, math.max(0.0, topReserve - top));
        }
      }
      final left = focusX == null
          ? (scene.width - size.width) / 2
          : (scene.width / 2 - focusX * size.width).clamp(
              scene.width - size.width,
              0.0,
            );
      return RoomFrame._(
        scene,
        Rect.fromLTWH(
          left,
          scene.height - size.height + drop,
          size.width,
          size.height,
        ),
        camera,
        tablet,
      );
    }

    // Потолка на картинке нет: кадр вписывается по ширине и прижимается к
    // низу, а полосу сверху занимает нарисованный потолок.
    final height = scene.width * camera.artHeight / camera.artWidth;
    return RoomFrame._(
      scene,
      Rect.fromLTWH(0, scene.height - height, scene.width, height),
      camera,
      tablet,
    );
  }

  /// Экран уже кадра больше чем на 2 % — тогда [RoomCamera.fitWidth]
  /// вписывает кадр по ширине; телефоны 16:9 (375 × 667: срез 0,4 px) — как
  /// раньше.
  static const double fitWidthBelow = 0.98;

  /// Кадр [camera], закрывающий сцену целиком: по большей из сторон.
  static Size _cover(Size scene, RoomCamera camera) {
    final scale = math.max(
      scene.width / camera.artWidth,
      scene.height / camera.artHeight,
    );
    return Size(camera.artWidth * scale, camera.artHeight * scale);
  }

  /// Полоса под нарисованный потолок. Ноль, если он есть на самой картинке
  /// или полосу занимает продолжение картинки ([topStretch]).
  double get ceilingHeight => fitted ? 0 : math.max(0, rect.top);

  /// Полоса над кадром, вписанным по ширине ([fitted]): её занимает верх
  /// картинки, растянутый по высоте ([RoomTopStretch]). Ноль — полосы нет.
  double get topStretch => fitted ? math.max(0, rect.top) : 0;

  /// Точка схода в координатах сцены: по ней сходятся и линии пола на
  /// картинке, и стыки нарисованного потолка.
  double get vanishingY => rect.top + camera.eyeLine * rect.height;

  /// Линия пола, на которой стоит мишка.
  double get standY => rect.top + camera.standLine * rect.height;

  /// Рост мишки в пикселях.
  ///
  /// Считается от высоты **экрана**, а не кадра: кадры у комнат разной
  /// формы, и одна и та же доля кадра давала на экране разный размер —
  /// заказчик замечал это при каждом переключении.
  ///
  /// Планшеты, 01.12: экран там ниже кадра 9:16, вписанного по ширине, а
  /// мишки кухни и спальни — доли своих кадров. От высоты экрана мишка
  /// игровой выходил на 11–33 % мельче их и рос при переходе. Поэтому на
  /// планшете «экран» здесь — кадр кухни на этой сцене: мишка везде того же
  /// роста, что за столом. Согласовано заказчиком 01.12: мишка игровой на
  /// планшете крупнее прежнего (0,56–0,67 высоты экрана вместо 0,5). На
  /// телефоне — прежняя высота экрана.
  ///
  /// Кадр по ширине длинного экрана ([fitted], п. 28): от высоты кадра —
  /// мишка мельче вместе с комнатой, на кровати и на коврике как прежде.
  double get bearHeight =>
      (tablet
          ? _cover(scene, cameraOf(RoomKind.kitchen)).height
          : fitted
          ? rect.height
          : scene.height) *
      bearScreenHeight;

  /// Какую долю кадра он при этом занимает. Нужно, чтобы посчитать, каким
  /// ростом он читается в метрах.
  double get bearFrameFraction => bearHeight / rect.height;

  /// Верх мишки.
  double get bearTop => standY - bearHeight;

  /// Рост взрослого мишка («ребёнок») в игровой и стоя в ванной:
  /// [bearHeight] × [scale] — доля по стадии ([grownBearScale]: 0,80 /
  /// 0,88 / 0,95 — мальчик с 08.12, девочка с 12.12; до 12.12 девочка 0,85).
  /// Кухня, спальня и малыш берут прежний [bearHeight].
  ///
  /// Ванная на длинном экране ([RoomCamera.fittedStandLine], п. 33): рост — от
  /// высоты экрана, как в игровой, а не от кадра; стопы — на своей линии.
  double grownBearHeight(double scale) => _grownBase * scale;

  /// Рост «ребёнка» при доле 1: как [bearHeight] или, в ванной на длинном
  /// экране (п. 33), от высоты экрана — как в игровой.
  double get _grownBase =>
      _grownLikeNursery ? scene.height * bearScreenHeight : bearHeight;

  /// Линия пола «ребёнка»: [standY] или своя линия ванной на длинном экране.
  double get _grownStandY => _grownLikeNursery
      ? rect.top + camera.fittedStandLine! * rect.height
      : standY;

  bool get _grownLikeNursery => fitted && camera.fittedStandLine != null;

  /// Верх взрослого мишка ростом [scale]: уменьшен вокруг стоп — подошвы
  /// ([grownBearFeet] роста от верха) на той же линии, что при полном росте,
  /// при любой доле.
  double grownBearTop(double scale) =>
      _grownStandY -
      _grownBase +
      grownBearFeet * (_grownBase - grownBearHeight(scale));

  /// Коробка Rive-мишка «ребёнок» ростом [scale] в игровой и стоя в ванной:
  /// ширина 1,2 роста, артборд вписан по высоте и прижат к низу.
  Rect grownBearBox(double scale) {
    final h = grownBearHeight(scale);
    return Rect.fromLTWH(
      bearCenterX - h * 0.6,
      grownBearTop(scale),
      h * 1.2,
      h,
    );
  }

  /// Полосы, в которых мишку видно, сверху вниз.
  ///
  /// Обычно одна — он весь на виду. В комнате с мебелью переднего плана их
  /// две: над мебелью и в просвете под ней. Мебель нарисована на самом
  /// фоне, то есть лежит под мишкой, и без этих полос его ноги оказались
  /// бы поверх столешницы, а сам он выглядел бы приклеенным к столу.
  List<({double top, double bottom})> get bearSlices {
    // Мишка нарисован на самой картинке — живого поверх неё не надо.
    if (camera.bearInArt) return const [];

    final front = camera.frontLine;
    if (front == null) return [(top: bearTop, bottom: standY)];

    final frontTop = rect.top + front * rect.height;
    final slices = <({double top, double bottom})>[];

    if (frontTop > bearTop) {
      slices.add((top: bearTop, bottom: math.min(frontTop, standY)));
    }

    final bottom = camera.frontBottom;
    if (bottom != null) {
      final frontBottom = rect.top + bottom * rect.height;
      if (standY > frontBottom) {
        slices.add((top: math.max(frontBottom, bearTop), bottom: standY));
      }
    }
    return slices;
  }

  /// Куда смотрит камера по горизонтали.
  double get centerX => rect.center.dx;

  /// Вертикаль, на которой стоит мишка.
  ///
  /// Не по центру: заказчик просил сдвинуть примерно на 10% правее, со
  /// стороны зрителя.
  double get bearCenterX => rect.left + rect.width * (0.5 + camera.bearOffsetX);

  /// Сдвиг мишки вправо от центра, в долях ширины.
  static const double bearOffsetX = 0.10;
}

/// Полоса над кадром, вписанным по ширине длинного экрана (п. 28, заказчик
/// 16.12, вариант А): верх кадра [child] — фон со слоями стен, — растянутый
/// по высоте на всю полосу. Верх картинок спальни и ванной — ровная стена и
/// потолок, растянутые они читаются продолжением комнаты.
class RoomTopStretch extends StatelessWidget {
  const RoomTopStretch({super.key, required this.frame, required this.child});

  /// Кадр комнаты на сцене; полоса — над ним, той же ширины.
  final Rect frame;

  /// Фон кадра в коробке размером с кадр.
  final Widget child;

  /// Какая доля верха кадра тянется: 0,55 % — 9 px картинки 941 × 1672, над
  /// лампой ванной (её верх — 20 px).
  static const double band = 0.0055;

  @override
  Widget build(BuildContext context) {
    final k = frame.top / (band * frame.height);
    return IgnorePointer(
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: frame.width,
          maxWidth: frame.width,
          minHeight: frame.height,
          maxHeight: frame.height,
          child: Transform(
            alignment: Alignment.topLeft,
            transform: Matrix4.diagonal3Values(1, k, 1),
            child: child,
          ),
        ),
      ),
    );
  }
}

class RoomSceneBackdrop extends StatelessWidget {
  const RoomSceneBackdrop({
    super.key,
    this.room = RoomKind.nursery,
    this.asset,
  });

  /// Какая комната показана.
  final RoomKind room;

  /// Своя картинка вместо [RoomKind.asset] того же кадра — спальня
  /// новорождённого с колыбелью (`CradleScene.backdrop`, 02.12).
  final String? asset;

  /// Рост мишки в долях высоты сцены — модуль, в котором меряются места.
  static const double defaultBearModule = 0.45;

  /// Вертикаль угла между левой и задней стеной, доля ширины.
  ///
  /// Нужна только запасному рисованному фону: у настоящих картинок угол свой.
  static const double cornerX = 0.27;

  @override
  Widget build(BuildContext context) {
    // Фон — картинка; нарисованные стены остались запасным вариантом на
    // случай, если ассет не загрузится.
    //
    // BoxFit.fill здесь ничего не растягивает: с 20.09 виджету отдают
    // прямоугольник ровно тех же пропорций, что и у картинки
    // ([RoomFrame]). Раньше кадр 4:5 растягивался под форму карточки, и
    // линия горизонта — та, по которой размечены все места, — зависела от
    // высоты экрана.
    return ClipRect(
      child: Image.asset(
        asset ?? room.asset,
        fit: BoxFit.fill,
        errorBuilder: (context, _, _) =>
            CustomPaint(painter: _RoomPainter(const {})),
      ),
    );
  }
}

/// Угол комнаты: две стены, пол с глубиной, плинтус и окно на левой стене.
/// Стык стены с полом у запасного рисованного фона.
const double _fallbackHorizon = 0.564;

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.placed);

  final Set<String> placed;

  (int, int) _surface(String prefix, String fallback) {
    for (final id in placed) {
      if (id.startsWith(prefix)) {
        final colors = roomSurfaces[id];
        if (colors != null) return colors;
      }
    }
    return roomSurfaces[fallback]!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wall = _surface('wall_', 'wall_rose');
    final floor = _surface('floor_', 'floor_wood');

    final horizon = _fallbackHorizon * size.height;
    final corner = RoomSceneBackdrop.cornerX * size.width;

    // Задняя стена — от угла вправо. Левая стена уходит к зрителю, поэтому
    // её нижняя граница опускается: пол у левого края ближе, чем у угла.
    final leftFloorY = size.height * 0.74;

    canvas.drawRect(
      Rect.fromLTWH(corner, 0, size.width - corner, horizon),
      Paint()..color = Color(wall.$1),
    );

    // Левая стена — трапеция: вверху уходит за кадр, внизу спускается к
    // переднему краю пола. Тон чуть темнее задней: свет падает из окна,
    // которое на ней же и прорезано, поэтому сама стена в полутени.
    final leftWall = Path()
      ..moveTo(0, 0)
      ..lineTo(corner, 0)
      ..lineTo(corner, horizon)
      ..lineTo(0, leftFloorY)
      ..close();
    canvas.drawPath(leftWall, Paint()..color = Color(wall.$2));

    // Пол: от линии горизонта вниз, с уходящим влево краем.
    final floorPath = Path()
      ..moveTo(0, leftFloorY)
      ..lineTo(corner, horizon)
      ..lineTo(size.width, horizon)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(floorPath, Paint()..color = Color(floor.$1));

    // Плинтус вдоль обеих стен — одна ломаная линия.
    final skirting = Paint()
      ..color = Color(floor.$2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawPath(
      Path()
        ..moveTo(0, leftFloorY)
        ..lineTo(corner, horizon)
        ..lineTo(size.width, horizon),
      skirting,
    );

    // Доски пола сходятся к точке схода — это и создаёт глубину. Точка
    // схода лежит за углом комнаты, на линии горизонта.
    final vanishing = Offset(corner + (size.width - corner) * 0.42, horizon);
    final boards = Paint()
      ..color = Color(floor.$2).withValues(alpha: 0.45)
      ..strokeWidth = 1.5;
    for (var i = 0; i <= 6; i++) {
      final x = size.width * i / 6;
      canvas.drawLine(Offset(x, size.height), vanishing, boards);
    }
    // Поперечные линии: ближе к зрителю реже, у горизонта чаще.
    for (var i = 1; i <= 4; i++) {
      final t = i / 5;
      final y = horizon + (size.height - horizon) * t * t;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), boards);
    }

    _paintWindow(canvas, size, wall, horizon, corner, leftFloorY);
  }

  /// Окно на левой стене: рама, небо, переплёт, подоконник, занавеска.
  ///
  /// Окно именно слева и именно на боковой стене — так вся задняя стена
  /// остаётся свободной под картины, часы и полки, то есть под то, что
  /// продаётся (КП 10.3).
  void _paintWindow(
    Canvas canvas,
    Size size,
    (int, int) wall,
    double horizon,
    double corner,
    double leftFloorY,
  ) {
    // Окно вписано в трапецию левой стены: у угла оно выше, у края ниже —
    // ровный прямоугольник на наклонной стене читался бы как наклейка.
    final top = size.height * 0.16;
    final bottom = size.height * 0.50;
    final near = corner * 0.10;
    final far = corner * 0.86;

    double slope(double x, double y) =>
        y + (leftFloorY - horizon) * (1 - x / corner) * 0.30;

    final glass = Path()
      ..moveTo(near, slope(near, top))
      ..lineTo(far, slope(far, top))
      ..lineTo(far, slope(far, bottom))
      ..lineTo(near, slope(near, bottom))
      ..close();

    canvas.drawPath(
      glass,
      Paint()
        ..color = Color(wall.$1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.03,
    );
    canvas.drawPath(glass, Paint()..color = const Color(0xFFCFE6EF));

    // Облако-намёк.
    canvas.save();
    canvas.clipPath(glass);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset((near + far) / 2, slope((near + far) / 2, top) + 40),
        width: (far - near) * 0.6,
        height: (bottom - top) * 0.18,
      ),
      Paint()..color = const Color(0xFFF3FAFD),
    );
    canvas.restore();

    // Переплёт: одна вертикаль и одна горизонталь, тоже по наклону стены.
    final mullion = Paint()
      ..color = Color(wall.$1)
      ..strokeWidth = 3;
    final midX = (near + far) / 2;
    canvas.drawLine(
      Offset(midX, slope(midX, top)),
      Offset(midX, slope(midX, bottom)),
      mullion,
    );
    final midY = (top + bottom) / 2;
    canvas.drawLine(
      Offset(near, slope(near, midY)),
      Offset(far, slope(far, midY)),
      mullion,
    );

    // Занавеска у дальнего края окна — она же прикрывает стык со стеной.
    final curtain = Path()
      ..moveTo(far, slope(far, top) - size.height * 0.02)
      ..quadraticBezierTo(
        far + size.width * 0.04,
        slope(far, (top + bottom) / 2),
        far + size.width * 0.01,
        slope(far, bottom) + size.height * 0.03,
      )
      ..lineTo(far + size.width * 0.06, slope(far, bottom) + size.height * 0.03)
      ..quadraticBezierTo(
        far + size.width * 0.06,
        slope(far, (top + bottom) / 2.2),
        far + size.width * 0.045,
        slope(far, top) - size.height * 0.02,
      )
      ..close();
    canvas.drawPath(curtain, Paint()..color = const Color(0xFFF2CFC4));
  }

  @override
  bool shouldRepaint(_RoomPainter old) => old.placed != placed;
}
