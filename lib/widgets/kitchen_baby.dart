import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import 'baby_body.dart';
import 'kitchen_bear.dart';
import 'kitchen_scene.dart' show KitchenMeal, KitchenMood, KitchenScene;

/// Малыш за кухонным столом (заказчик 01.12: «бутылка с малышом тоже
/// нужна… создавать… анимировать»). Тот же приём, что у «ребёнка»
/// ([KitchenBear]): голова — Rive-мишка без тела, под ней — тело малыша из
/// листа D ([BabyBody], сидит анфас); стол закрывает всё ниже кромки.
/// Малыш меньше «ребёнка» ([BabyBody.headScale]) и сидит ниже: над столом
/// голова и плечи.
///
/// Стадия 2 — как «ребёнок»: блюда, «Жуёт» → реакция по настроению (лап
/// малыша за столом не видно — похлопываний нет). Стадия 1
/// ([newborn]) — бутылочка (ТЗ: «кормление из бутылочки», `act_eat`
/// стадий 1–2), сценарий [bottle]:
///
/// 1. бутылочка мягко появляется на столе ([bottleAppear], 300 мс);
/// 2. лапки выходят из-за кромки стола и берут её ([bottleGrab], 200 мс);
/// 3. подносят ко рту и наклоняют ([bottleLift], 600 мс, плавно);
/// 4. пьёт [drinkTime]: соска закрывает рот (второго рта нет), бутылочка
///    мерно «посасывается» — чуть подаётся ко рту и обратно ([suckDepth],
///    [suckRate]) — и понемногу задирается выше ([drinkTilt]), как пустеет;
///    глаза довольно прикрыты — сонный покой рига (опускается только
///    верхнее веко). Клип «Жуёт» здесь не ставим: он открывает глаза
///    поверх сонного покоя (проверено по кадрам 01.12). Пока бутылочка в
///    лапках, голова своих движений не начинает и касаний не ловит
///    ([RiveBearTrial.holdStill]) — рот остаётся у соски;
/// 5. опускает к столу ([bottleLower], 400 мс), лапки уходят за кромку,
///    бутылочка тает ([bottleFade], 300 мс) — в этот момент [onBottleAway]
///    (пузырь «+N» в кружок «Еда»);
/// 6. довольная реакция характера на угощение («Вкусно») — и
///    [onBottleDone].
///
/// Подход, питьё и уход — свои анимации (идут по кадрам); реакция — по
/// настоящему концу клипа ([RiveBearTrial.onDone]), не по настенным
/// таймерам (урок кухни 29.11); таймер — только запас, если клип так и не
/// доиграл.
class KitchenBaby extends StatefulWidget {
  const KitchenBaby({
    super.key,
    required this.cue,
    required this.mood,
    required this.trait,
    this.newborn = false,
    this.meal,
    this.pet = 0,
    this.refuse = 0,
    this.bottle = 0,
    this.onTap,
    this.onBottleAway,
    this.onBottleDone,
    this.probe = '',
  });

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Стадия 1: глаза чаще прикрыты, кормят бутылочкой.
  final bool newborn;
  final KitchenMeal? meal;

  /// Счётчик касаний мимо малыша: вырос — реакция на касание.
  final int pet;

  /// Счётчик «не то положили»: вырос — мотает головой.
  final int refuse;

  /// Счётчик «Бутылочка»: вырос — кормление (повторные нажатия, пока оно
  /// идёт, ничего не делают).
  final int bottle;

  final VoidCallback? onTap;

  /// Бутылочка ушла от рта — пора выпускать пузырь сытости.
  final VoidCallback? onBottleAway;

  /// Кормление кончилось: малыш доиграл реакцию.
  final VoidCallback? onBottleDone;

  /// Съёмка (`kBabyProbe` = `check`): пурпурный фон вместо кухни.
  final String probe;

  /// Голова — доли кадра кухни 941 × 1672: масштаб [BabyBody.headScale] от
  /// «ребёнка» (0,625 → 0,5 px кадра на единицу артборда, квадрат 512 px);
  /// по x — та же середина, что у «ребёнка» (466); глаза на y 910 —
  /// подбородок около y 975, в 40 px над дальней кромкой стола (1014).
  static const double left = 210 / 941;
  static const double top = 702 / 1672;
  static const double side = 512 / 941;

  // --- Бутылочка (лист B, ячейка 08 «Бутылочка у рта», №2) -----------------
  // Три картинки одной рамки [bottleBox] (ед. артборда головы, начало —
  // соска): лапка слева (за бутылочкой), бутылочка, лапка справа (перед
  // ней) — как держит мишка на листе. ⚠ Сама бутылочка — заглушка листа
  // (без соски), заменят картинкой.

  static const String _dir = 'assets/rooms/kitchen';
  static const String bottleAsset = '$_dir/bottle.png';
  static const String pawLeftAsset = '$_dir/bottle_paw_l.png';
  static const String pawRightAsset = '$_dir/bottle_paw_r.png';
  static const List<String> assets = [bottleAsset, pawLeftAsset, pawRightAsset];

  static const Rect bottleBox = Rect.fromLTRB(-230, -90, 230, 380);

  /// Рот рига в покое — артборд: сюда встаёт соска.
  static const Offset mouth = Offset(513, 502);

  /// Наклон бутылочки на листе от вертикали (соска вверху справа) —
  /// стоя на столе она повёрнута назад на столько же.
  static const double sheetTilt = 22 * math.pi / 180;

  /// От соски до середины донышка и до середины бутылочки (ед., рамка
  /// листа без поворота).
  static const double bottleLength = 197;
  static const Offset bottleMiddle = Offset(-36, 95);

  /// Где стоит на столе: середина донышка — доли кадра (на скатерти у
  /// дальней кромки, чуть правее рта — лапки берут её у самого тела).
  static const Offset tableSpot = Offset(545 / 941, 1060 / 1672);

  /// Насколько бутылочка задирается, пока малыш пьёт (как пустеет).
  static const double drinkTilt = 12 * math.pi / 180;

  /// Лапки спрятаны за кромкой стола — на столько ниже хвата (ед.).
  static const double pawHide = 150;

  static const Duration bottleAppear = Duration(milliseconds: 300);
  static const Duration bottleGrab = Duration(milliseconds: 200);
  static const Duration bottleLift = Duration(milliseconds: 600);
  static const Duration bottleLower = Duration(milliseconds: 400);
  static const Duration bottleFade = Duration(milliseconds: 300);

  /// Сколько пьёт.
  static const Duration drinkTime = Duration(milliseconds: 4500);

  /// Посасывание: бутылочка подаётся ко рту на столько (ед. артборда) и
  /// обратно, столько раз в секунду.
  static const double suckDepth = 7;
  static const double suckRate = 1.6;

  /// Откуда летит пузырь — у рта малыша, в кадре кухни размера [frame].
  static Offset mouthSpot(Size frame) {
    final u = side * frame.width / 1024;
    return Offset(
      left * frame.width + mouth.dx * u,
      top * frame.height + (mouth.dy + 40) * u,
    );
  }

  static Future<void> warmUp(BuildContext context) => Future.wait([
    for (final asset in assets) precacheImage(AssetImage(asset), context),
  ]);

  @override
  State<KitchenBaby> createState() => _KitchenBabyState();
}

/// Где кормление.
enum _Feed { none, coming, drinking, going, reacting }

class _KitchenBabyState extends State<KitchenBaby>
    with TickerProviderStateMixin {
  final List<Timer> _later = [];
  final ValueNotifier<double> _breath = ValueNotifier(0);

  // --- Блюда (стадия 2) — как у «ребёнка» ----------------------------------
  bool _eating = false;
  final List<BearFace> _next = [];

  // --- Бутылочка (стадия 1) -----------------------------------------------
  _Feed _feed = _Feed.none;

  /// Глаза довольно прикрыты: с подноса ко рту (0,8 с) до ухода бутылочки.
  bool _content = false;

  /// Подход: появилась, лапки взяли, поднесли — 0…1 за 1,1 с.
  late final AnimationController _in;

  /// Пьёт: 0…1 за [KitchenBaby.drinkTime].
  late final AnimationController _drink;

  /// Уход: опустил, лапки ушли, бутылочка растаяла — 0…1 за 0,7 с.
  late final AnimationController _out;

  @override
  void initState() {
    super.initState();
    _in = AnimationController(
      vsync: this,
      duration:
          KitchenBaby.bottleAppear +
          KitchenBaby.bottleGrab +
          KitchenBaby.bottleLift,
    )..addStatusListener(_inStatus);
    _drink = AnimationController(vsync: this, duration: KitchenBaby.drinkTime)
      ..addStatusListener(_drinkStatus);
    _out = AnimationController(
      vsync: this,
      duration: KitchenBaby.bottleLower + KitchenBaby.bottleFade,
    )..addStatusListener(_outStatus);
  }

  bool get _busy => _eating || _feed != _Feed.none;

  /// Бутылочка в лапках (подход, питьё, уход): голова не отвлекается
  /// ([RiveBearTrial.holdStill]) — не начинает своих движений, сонная петля
  /// идёт без зевка — и не ловит касаний: «Потянулся», зевок или реакция на
  /// тап увели бы рот от соски (проверка 01.12: зевок сонной петли пришёлся
  /// на уход бутылочки). Тап уходит в слой «погладить» под сценой и до
  /// конца кормления ничего не делает.
  bool get _holding =>
      _feed == _Feed.coming || _feed == _Feed.drinking || _feed == _Feed.going;

  @override
  void didUpdateWidget(KitchenBaby old) {
    super.didUpdateWidget(old);
    if (widget.bottle != old.bottle && widget.newborn && _feed == _Feed.none) {
      _startBottle();
      return;
    }
    final meal = widget.meal;
    if (meal != null && meal.id != old.meal?.id && _feed == _Feed.none) {
      _eat(meal.mood);
      return;
    }
    if (_busy) return;
    if (widget.refuse != old.refuse) {
      widget.cue.show(BearFace.bonusShake);
    } else if (widget.pet != old.pet) {
      widget.cue.show(BearFace.touch);
    }
  }

  void _after(Duration d, VoidCallback run) {
    _later.add(
      Timer(d, () {
        if (mounted) run();
      }),
    );
  }

  void _cancelLater() {
    for (final t in _later) {
      t.cancel();
    }
    _later.clear();
  }

  void _eat(KitchenMood mood) {
    _cancelLater();
    _eating = true;
    _next
      ..clear()
      ..addAll(switch (mood) {
        KitchenMood.love => const [BearFace.tenderness],
        KitchenMood.surprise => const [BearFace.surprised, BearFace.treat],
        KitchenMood.happy => const [BearFace.treat],
      });
    widget.cue.show(BearFace.chew);
    _after(const Duration(seconds: 20), () {
      _next.clear();
      _eating = false;
    });
  }

  void _startBottle() {
    _cancelLater();
    _eating = false;
    _next.clear();
    setState(() => _feed = _Feed.coming);
    _in.forward(from: 0);
    _after(const Duration(milliseconds: 800), () {
      if (_feed == _Feed.coming || _feed == _Feed.drinking) {
        setState(() => _content = true);
      }
    });
  }

  void _inStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _feed != _Feed.coming) return;
    // у рта — пьёт, глаза довольно прикрыты
    setState(() {
      _feed = _Feed.drinking;
      _content = true;
    });
    _drink.forward(from: 0);
  }

  void _drinkStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _stopDrinking();
  }

  void _stopDrinking() {
    if (_feed != _Feed.drinking) return;
    setState(() {
      _feed = _Feed.going;
      _content = false;
    });
    _out.forward(from: 0);
    widget.onBottleAway?.call();
  }

  void _outStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _feed != _Feed.going) return;
    // довольный: реакция характера на угощение («Вкусно»)
    setState(() => _feed = _Feed.reacting);
    widget.cue.show(BearFace.treat);
    _after(const Duration(seconds: 8), _finishBottle);
  }

  void _finishBottle() {
    if (_feed != _Feed.reacting) return;
    _cancelLater();
    setState(() => _feed = _Feed.none);
    widget.onBottleDone?.call();
  }

  /// Малыш доиграл — следующий шаг еды или бутылочки.
  void _done() {
    switch (_feed) {
      case _Feed.reacting:
        _finishBottle();
        return;
      case _Feed.coming || _Feed.drinking || _Feed.going:
        return;
      case _Feed.none:
        break;
    }
    if (!_eating) return;
    if (_next.isEmpty) {
      _eating = false;
      return;
    }
    widget.cue.show(_next.removeAt(0));
  }

  @override
  void dispose() {
    _cancelLater();
    _in.dispose();
    _drink.dispose();
    _out.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// Новорождённый: глаза чаще прикрыты; пока пьёт — довольно прикрыты
  /// (сонный покой: опускается только верхнее веко).
  BearMood get _mood {
    if (_content) return BearMood.sleepy;
    if (widget.newborn &&
        (widget.mood == BearMood.normal || widget.mood == BearMood.happy)) {
      return BearMood.sleepy;
    }
    return widget.mood;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final u = KitchenBaby.side * w / 1024;
        final origin = Offset(KitchenBaby.left * w, KitchenBaby.top * h);
        final tableY = KitchenScene.tableFront.top * h;
        final light = KitchenBear.headLight;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.probe == 'check')
              const Positioned.fill(
                child: ColoredBox(color: Color(0xFFFF00FF)),
              ),
            // Тело — до кромки стола: ниже его закрывает стол.
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  clipper: _Above(tableY),
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: BabyBody.place(origin, u, BabyBody.sitBox),
                        child: ValueListenableBuilder<double>(
                          valueListenable: _breath,
                          builder: (context, b, child) =>
                              BabyBody.sitBody(breath: b, child: child!),
                          child: _tinted(
                            Image.asset(BabyBody.sitAsset, fit: BoxFit.fill),
                            light,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Голова в капюшоне — над кофтой.
            Positioned(
              left: origin.dx,
              top: origin.dy,
              width: 1024 * u,
              height: 1024 * u,
              child: IgnorePointer(
                ignoring: _holding,
                child: ColorFiltered(
                  colorFilter: KitchenBear.warm,
                  child: RiveBearTrial(
                    cue: widget.cue,
                    trait: widget.trait,
                    mood: _mood,
                    skin: BearSkin.boy,
                    seated: true,
                    headOnly: true,
                    holdStill: _holding,
                    breath: _breath,
                    reachBottom: (tableY - origin.dy) / u,
                    onTap: widget.onTap,
                    onDone: _done,
                  ),
                ),
              ),
            ),
            if (_feed != _Feed.none)
              ..._bottleLayers(w, h, u, origin, tableY, light),
          ],
        );
      },
    );
  }

  /// Бутылочка с лапками сейчас: где соска (px кадра), поворот рамки
  /// листа, насколько лапки ниже хвата (px), прозрачность и масштаб
  /// бутылочки.
  ({Offset nipple, double angle, double pawDrop, double fade, double grow})
  _pose(double w, double h, double u, Offset origin) {
    final atMouth = origin + KitchenBaby.mouth * u;
    // стоит на столе: ось вертикальна, соска над донышком
    final atTable = Offset(
      KitchenBaby.tableSpot.dx * w,
      KitchenBaby.tableSpot.dy * h - KitchenBaby.bottleLength * u,
    );
    const upright = -KitchenBaby.sheetTilt;
    final hide = KitchenBaby.pawHide * u;
    double part(double t, double a, double b) =>
        ((t - a) / (b - a)).clamp(0.0, 1.0);
    final appear = KitchenBaby.bottleAppear.inMilliseconds / 1100;
    final grab =
        (KitchenBaby.bottleAppear + KitchenBaby.bottleGrab).inMilliseconds /
        1100;
    switch (_feed) {
      case _Feed.coming:
        final t = _in.value;
        final a = Curves.easeOutCubic.transform(part(t, 0, appear));
        final g = Curves.easeOutCubic.transform(part(t, appear, grab));
        final l = Curves.easeInOutCubic.transform(part(t, grab, 1));
        return (
          nipple: Offset.lerp(atTable, atMouth, l)!,
          angle: upright * (1 - l),
          pawDrop: hide * (1 - g),
          fade: a,
          grow: 0.9 + 0.1 * a,
        );
      case _Feed.drinking:
        final v = _drink.value;
        final d = Curves.easeInOutSine.transform(v);
        // посасывание: к рту и обратно, мягко входит и выходит
        final secs = v * KitchenBaby.drinkTime.inMilliseconds / 1000;
        final ramp = math.min(1.0, math.min(secs, (1 - v) * 4.5) / 0.4);
        final suck =
            KitchenBaby.suckDepth *
            ramp *
            (0.5 - 0.5 * math.cos(2 * math.pi * KitchenBaby.suckRate * secs));
        final angle = KitchenBaby.drinkTilt * d;
        // вдоль бутылочки к соске: от донышка вверх, с её наклоном
        final axis = Offset(
          math.sin(KitchenBaby.sheetTilt + angle),
          -math.cos(KitchenBaby.sheetTilt + angle),
        );
        return (
          nipple: atMouth + axis * (suck * u),
          angle: KitchenBaby.drinkTilt * d,
          pawDrop: 0,
          fade: 1,
          grow: 1,
        );
      case _Feed.going:
        final t = _out.value;
        final lower = KitchenBaby.bottleLower.inMilliseconds / 700;
        final l = Curves.easeInOutCubic.transform(part(t, 0, lower));
        final g = Curves.easeInCubic.transform(
          part(t, lower, lower + 200 / 700),
        );
        final f = Curves.easeIn.transform(part(t, lower, 1));
        final from = KitchenBaby.drinkTilt * _drink.value.clamp(0.0, 1.0);
        return (
          nipple: Offset.lerp(atMouth, atTable, l)!,
          angle: from + (upright - from) * l,
          pawDrop: hide * g,
          fade: 1 - f,
          grow: 1,
        );
      case _Feed.none || _Feed.reacting:
        return (
          nipple: atTable,
          angle: upright,
          pawDrop: hide,
          fade: 0,
          grow: 1,
        );
    }
  }

  List<Widget> _bottleLayers(
    double w,
    double h,
    double u,
    Offset origin,
    double tableY,
    ColorFilter? light,
  ) {
    Widget layer(String asset, {required bool paw}) => Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _drink, _out]),
          builder: (context, _) {
            final p = _pose(w, h, u, origin);
            final box = KitchenBaby.bottleBox;
            final rect = Rect.fromLTWH(
              p.nipple.dx + box.left * u,
              p.nipple.dy + box.top * u,
              box.width * u,
              box.height * u,
            );
            Widget child = _tinted(Image.asset(asset, fit: BoxFit.fill), light);
            if (!paw) {
              child = Opacity(
                opacity: p.fade,
                child: Transform.scale(
                  scale: p.grow,
                  alignment: Alignment.topLeft,
                  origin: (KitchenBaby.bottleMiddle - box.topLeft) * u,
                  child: child,
                ),
              );
            }
            child = Transform.rotate(
              angle: p.angle,
              alignment: Alignment.topLeft,
              origin: -box.topLeft * u,
              child: child,
            );
            final placed = Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fromRect(
                  rect: paw ? rect.shift(Offset(0, p.pawDrop)) : rect,
                  child: child,
                ),
              ],
            );
            // лапки — только над кромкой стола: из-за неё они и выходят
            return paw
                ? ClipRect(clipper: _Above(tableY), child: placed)
                : placed;
          },
        ),
      ),
    );
    return [
      layer(KitchenBaby.pawLeftAsset, paw: true),
      layer(KitchenBaby.bottleAsset, paw: false),
      layer(KitchenBaby.pawRightAsset, paw: true),
    ];
  }

  static Widget _tinted(Widget child, ColorFilter? filter) =>
      filter == null ? child : ColorFiltered(colorFilter: filter, child: child);
}

/// Всё выше линии [y] (кромка стола) — ниже её ничего не видно.
class _Above extends CustomClipper<Rect> {
  const _Above(this.y);

  final double y;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, -size.height, size.width * 2, y);

  @override
  bool shouldReclip(_Above old) => old.y != y;
}
