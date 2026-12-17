import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../bear/rive_bear_trial.dart';

/// Комната над листом обучения (U-33, макет 06.12, вариант А «Лист ниже,
/// мишка виден»).
///
/// Лист обучения встаёт под подбородок «ребёнка» — так на макете, и
/// комната тогда стоит на месте. Но голова новорождённого и малыша ниже
/// (лежит, сидит на полу), в ванной и в кровати — своя, и лист закрывал
/// их до кончика капюшона: радость за верный ответ было не увидеть
/// (проверка 06.12). Поэтому, пока лист открыт, комната приподнимается
/// ровно настолько, чтобы голова мишки — до подбородка — была над листом,
/// как над лентой обустройства (`furnishLift`); подъём плавный, 300 мс.
///
/// Голову ищем на самой сцене, а не считаем по комнате: в каждой комнате
/// и на каждой стадии мишка — тот же риг ([RiveBearTrial]) в своей рамке,
/// у новорождённого — повёрнутый. Рамку рига переводим в точки сцены со
/// всеми поворотами по пути — подъём верен в любой комнате без своих мер.
///
/// Выше [topReserve] голова не уходит (шапка и кольца ухода): если на
/// всё высоты не хватает, верх важнее — под шапкой голову не видно вовсе.
class LessonLift extends StatefulWidget {
  const LessonLift({
    super.key,
    required this.sheet,
    required this.topReserve,
    required this.child,
  });

  /// Высота листа обучения от низа сцены; 0 — листа нет, комната на месте.
  final ValueListenable<double> sheet;

  /// Ниже этой линии сцены должна остаться макушка мишки.
  final double topReserve;

  /// Сцена комнаты: от верха экрана до низа, как и лист.
  final Widget child;

  /// Голова мишки в артборде рига (1024 × 1024 — один у «ребёнка», у
  /// малыша и у головы без тела): по x — уши, по y — от острия капюшона до
  /// подбородка. Подбородок — 540: на макете U-33 верх листа ровно под
  /// ним (375×667: подбородок «ребёнка» на 376, верх листа — 377).
  static const Rect head = Rect.fromLTRB(250, 20, 780, 540);

  /// На сколько приподнять комнату, чтобы голова [headOnScene] (без
  /// подъёма) была над листом с верхом [sheetTop], но не выше
  /// [topReserve]. Только вверх, никогда не вниз.
  static double liftFor(
    Rect headOnScene, {
    required double sheetTop,
    required double topReserve,
  }) => (headOnScene.bottom - sheetTop).clamp(
    0.0,
    math.max(0.0, headOnScene.top - topReserve),
  );

  /// Голова мишки, нарисованного в рамке [bear] (рамка [RiveBearTrial]),
  /// в точках [scene]. Риг вписан в рамку целиком и стоит на её низу.
  static Rect headIn(RenderBox bear, RenderBox scene) {
    final size = bear.size;
    final side = math.min(size.width, size.height);
    final k = side / 1024;
    final local = Rect.fromLTWH(
      (size.width - side) / 2 + head.left * k,
      size.height - side + head.top * k,
      head.width * k,
      head.height * k,
    );
    // у новорождённого голова повёрнута — берём рамку повёрнутой головы
    return MatrixUtils.transformRect(bear.getTransformTo(scene), local);
  }

  @override
  State<LessonLift> createState() => _LessonLiftState();
}

class _LessonLiftState extends State<LessonLift> {
  final GlobalKey _scene = GlobalKey();
  double _lift = 0;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    widget.sheet.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(LessonLift oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sheet != widget.sheet) {
      oldWidget.sheet.removeListener(_schedule);
      widget.sheet.addListener(_schedule);
    }
    // Сцена перестроилась (выросли, сменилась комната) — мишка мог встать
    // иначе: перемерить, пока лист открыт.
    if (widget.sheet.value > 0 || _lift > 0) _schedule();
  }

  @override
  void dispose() {
    widget.sheet.removeListener(_schedule);
    super.dispose();
  }

  /// Мерить после раскладки кадра: рамки мишки к этому времени на местах.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _scheduled = false;
        if (mounted) _measure();
      })
      ..ensureVisualUpdate();
  }

  void _measure() {
    final sheet = widget.sheet.value;
    var lift = 0.0;
    final scene = _scene.currentContext?.findRenderObject();
    if (sheet > 0 && scene is RenderBox && scene.hasSize) {
      final head = _head(scene);
      if (head != null) {
        lift = LessonLift.liftFor(
          head,
          sheetTop: scene.size.height - sheet,
          topReserve: widget.topReserve,
        );
      }
    }
    if ((lift - _lift).abs() < 0.5) return;
    setState(() => _lift = lift);
  }

  /// Все головы на сцене вместе: пока одна стадия гаснет, а другая
  /// проявляется, видны обе.
  Rect? _head(RenderBox scene) {
    Rect? head;
    void visit(Element element) {
      final box = element.renderObject;
      if (element.widget is RiveBearTrial) {
        if (box is RenderBox && box.hasSize && box.attached) {
          final one = LessonLift.headIn(box, scene);
          head = head?.expandToInclude(one) ?? one;
        }
        return;
      }
      element.visitChildren(visit);
    }

    _scene.currentContext?.visitChildElements(visit);
    return head;
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: _lift),
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
    builder: (context, dy, child) => _LiftScope(
      dy: dy,
      child: Transform.translate(offset: Offset(0, -dy), child: child),
    ),
    child: KeyedSubtree(key: _scene, child: widget.child),
  );
}

/// Сколько точек комната приподнята в этом кадре — для [LessonLiftSteady].
class _LiftScope extends InheritedWidget {
  const _LiftScope({required this.dy, required super.child});

  final double dy;

  @override
  bool updateShouldNotify(_LiftScope old) => old.dy != dy;
}

/// То, что лежит на сцене, но принадлежит экрану, а не комнате, —
/// проверочная лента эмоций над лапой: пока комната поднимается над листом
/// обучения ([LessonLift]), оно остаётся на своём месте экрана.
///
/// Иначе лента ехала бы вверх вместе с комнатой быстрее, чем выезжает лист,
/// и первые 0,1–0,25 с урока у новорождённого и малыша была видна над его
/// краем поверх комнаты (проверка 06.12, второй круг). Теперь она гаснет на
/// месте, а лист её накрывает — как у «ребёнка», где подъёма нет.
///
/// Сдвиг возвращается в каждом кадре подъёма, а обёртка всегда одна и та
/// же — состояние ленты (прокрутка, нажатая плитка) не теряется.
class LessonLiftSteady extends StatelessWidget {
  const LessonLiftSteady({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dy = context.dependOnInheritedWidgetOfExactType<_LiftScope>()?.dy;
    return Transform.translate(offset: Offset(0, dy ?? 0), child: child);
  }
}
