import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import 'baby_body.dart';
import 'bath_fx.dart';
import 'nursery_baby.dart';
import 'room_scene_backdrop.dart';

/// Шаги смены подгузника ([BathBaby]).
enum DiaperStep {
  /// Сидит на коврике, смены нет.
  idle,

  /// Пар нарастает над телом, голова видна.
  steamIn,

  /// Свёрнутый старый подгузник выходит из пара и улетает вправо-вверх.
  off,

  /// Свежий слетает из-под полки с полотенцами в облако.
  on,

  /// Смена засчитана; пар расходится, искорки, малыш начинает улыбаться.
  steamOut,

  /// Доулыбается — по настоящему концу клипа.
  glad,
}

/// Учёт смены подгузника на главном экране: номер смены для
/// [BathBaby.diaper], занята ли «Подгузник» ([busy]) и засчитана ли смена —
/// ровно один раз ([credit]). Оборвали до того, как свежий лёг на место, —
/// не засчитано; после — уже засчитано, второй раз не считается.
class DiaperTicket {
  /// Сколько раз начинали смену — растёт на каждом [start].
  int run = 0;

  /// Смена идёт (до конца улыбки).
  bool busy = false;

  /// Сколько смен засчитано — по нему главный экран раскрывает ряд колец:
  /// видно, как выросла «Гигиена».
  int changes = 0;

  bool _credited = false;

  /// Нажали «Подгузник»: `true` — смена началась; пока идёт — `false`.
  bool start() {
    if (busy) return false;
    run++;
    busy = true;
    _credited = false;
    return true;
  }

  /// Свежий подгузник на месте ([BathBaby.onDiaperChanged]): `true` —
  /// засчитать. Повторный вызов за ту же смену — `false`.
  bool credit() {
    if (!busy || _credited) return false;
    _credited = true;
    changes++;
    return true;
  }

  /// Малыш доулыбался — кнопка свободна.
  void end() {
    busy = false;
    _credited = false;
  }

  /// Смену оборвали (ушли из ванной, уснул, сцену сняли): `true` — было
  /// что обрывать. Засчитывать здесь нечего: до [credit] смены не было,
  /// после — она уже засчитана.
  bool cancel() {
    if (!busy) return false;
    busy = false;
    _credited = false;
    return true;
  }
}

/// Путь предмета — дуга (квадратичная кривая) на сцене.
typedef DiaperPath = ({Offset from, Offset via, Offset to});

/// Предмет в кадре: середина на сцене, поворот, масштаб, видимость.
typedef DiaperPose = ({Offset at, double angle, double scale, double opacity});

/// Где малыш в ванной и всё, что считается от него: пар, пути предметов —
/// координаты сцены. Новорождённый и малыш стадии 2 сидят одинаково — на
/// линии стоп «ребёнка», там же, где в игровой ([NurseryBaby.origin]).
@immutable
class BathBabyPlace {
  const BathBabyPlace._({
    required this.scene,
    required this.origin,
    required this.unit,
    required this.frameUnit,
    required this.frameOrigin,
    required this.topReserve,
  });

  /// [topReserve] — низ шапки с кольцами ухода: свежий подгузник появляется
  /// не выше него.
  factory BathBabyPlace.of(RoomFrame frame, {double topReserve = 0}) =>
      BathBabyPlace._(
        scene: frame.scene,
        origin: NurseryBaby.origin(frame),
        unit: NurseryBaby.unit(frame),
        frameUnit: frame.rect.width / 941,
        frameOrigin: frame.rect.topLeft,
        topReserve: topReserve,
      );

  final Size scene;

  /// Начало артборда головы малыша на сцене и пикселей на его единицу.
  final Offset origin;
  final double unit;

  /// Пикселей сцены на px кадра ванной 941 × 1672 и его левый верхний угол.
  final double frameUnit;
  final Offset frameOrigin;

  final double topReserve;

  /// Точка малыша (ед. артборда головы) на сцене.
  Offset body(Offset units) => origin + units * unit;

  /// Точка кадра ванной (px 941 × 1672) на сцене.
  Offset frame(Offset px) => frameOrigin + px * frameUnit;

  /// Линия пола под малышом — низ ступней.
  double get floorY => origin.dy + BabyBody.sitFeet * unit;

  /// Бёдра — откуда выходит старый подгузник и куда ложится свежий.
  Offset get hips => body(BathBaby.hips);

  /// Середина и полуоси облака пара на теле.
  Offset get steamCentre => body(BathBaby.steamCentre);
  Size get steamRadii => BathBaby.steamRadii * unit;

  /// Голова с капюшоном и ушками на сцене — туда не заходят ни пар, ни
  /// искорки, ни предметы.
  Rect get faceZone => Rect.fromPoints(
    body(BathBaby.faceZone.topLeft),
    body(BathBaby.faceZone.bottomRight),
  );

  /// Ширина предметов на сцене.
  double get freshWidth => BathBaby.freshWidth * unit;
  double get oldWidth => BathBaby.oldWidth * unit;

  /// Старый: из пара у бёдер дугой вправо — под мордочкой, над унитазом —
  /// и вверх, за правый край экрана.
  DiaperPath get oldPath {
    final from = hips;
    return (
      from: from,
      via: from + BathBaby.oldVia * frameUnit,
      to: Offset(
        scene.width + oldWidth * 0.6,
        from.dy + BathBaby.oldRise * frameUnit,
      ),
    );
  }

  /// Свежий: из-под правого края нижней полки с полотенцами дугой справа
  /// от мордочки, над правым краем ванны — в облако у бёдер. На высоких
  /// планшетах полка уходит под шапку — тогда он появляется сразу под
  /// кольцами ухода (и не левее мордочки с запасом на поворот).
  DiaperPath get freshPath {
    final shelf = frame(BathBaby.shelfSpot);
    // с запасом на поворот: предмет шире, чем выше
    final half = freshWidth * 0.55;
    var from = Offset(shelf.dx, math.max(shelf.dy, topReserve + half));
    final face = faceZone;
    if (from.dy + half > face.top) {
      from = Offset(math.max(from.dx, face.right + freshWidth * 0.7), from.dy);
    }
    final via = frame(BathBaby.freshVia);
    return (
      from: from,
      via: Offset(via.dx, math.max(via.dy, from.dy + 40 * frameUnit)),
      to: hips,
    );
  }

  /// Точка дуги [path] на доле пути [t].
  static Offset along(DiaperPath path, double t) {
    final k = 1 - t;
    return path.from * (k * k) + path.via * (2 * k * t) + path.to * (t * t);
  }
}

/// Малыш в ванной (заказчик 01.12: по ТЗ у новорождённого — сон, бутылочка,
/// смена подгузника; «подгузник — сразу следом за бутылочкой»; приём
/// согласован: предметы рисуем сами, подгузник меняется под облачком пара,
/// малыш радуется).
///
/// Сам малыш — тот же [NurseryBaby], что в игровой (голова Rive-мишка без
/// тела, под ней тело из листа D), того же роста: [BabyBody.headScale] от
/// «ребёнка» этой комнаты. Новорождённый ([BabyLook.newborn]) и малыш
/// стадии 2 ([BabyLook.sitting]) сидят анфас на линии стоп «ребёнка» —
/// там же, где в игровой (заказчик 06.12: мишка не лежит на полу нигде).
/// «Ребёнка» рисует прежняя сцена купания (`BathScene`) — она не меняется.
/// С 12.12 главный экран ставит сюда только новорождённого: малыш стадии 2
/// сидит на том же месте в `BathScene` (`babyLook`) — там его купание
/// (заказчик: «Да, делай купание малыша»).
///
/// «Подгузник» ([diaper] вырос) — около 4,6 с:
///
/// 1. [DiaperStep.steamIn], [steamInTime]: на теле нарастает облачко пара
///    ([BathFx.cloud]) — от кофты до ступней; голова видна и своих движений
///    не начинает
///    ([RiveBearTrial.holdStill]), касаний малыш не ловит;
/// 2. [DiaperStep.off], [offTime]: свёрнутый старый подгузник выходит из
///    пара у бёдер и дугой улетает вправо-вверх за край экрана, под
///    мордочкой ([BathBabyPlace.oldPath]); пар «подкипает»;
/// 3. [DiaperStep.on], [onTime]: свежий появляется под правым краем полки с
///    полотенцами и дугой справа от мордочки слетает в облако
///    ([BathBabyPlace.freshPath]);
/// 4. свежий на месте — [onDiaperChanged]: гигиена, ровно один раз;
/// 5. [DiaperStep.steamOut], [steamOutTime]: пар расходится, по бокам и
///    под телом и по нему вспыхивают искорки чистоты (не на мордочке),
///    через [smileAt] —
///    тихая «Улыбка» (`emo_smile`);
/// 6. [DiaperStep.glad]: доулыбается — по настоящему концу клипа
///    ([RiveBearTrial.onDone]), страховка [gladLimit]; затем
///    [onDiaperDone] — кнопка свободна.
///
/// Шорты малыша остаются жёлтыми: подгузник под ними, смену показывают
/// предметы (⚠ ждёт согласования, `docs/baby-stage.md`). Предметы —
/// нарисованные нами картинки (`tool/rooms/draw_diaper.py`).
///
/// Слои снизу вверх: малыш → предметы → пар и искорки: предметы выходят из
/// пара и уходят в него, а не лежат поверх. Всё это внутри сцены комнаты —
/// под кнопками, под лапой и под шапкой.
///
/// Сцену сняли посреди смены (ушли из комнаты, уснул, сменился вид) —
/// [onDiaperAbort] после кадра. «Убрать анимацию» — без пара, полёта и
/// искорок: свежий подгузник проявляется у бёдер и гаснет на месте, смена
/// засчитывается так же.
class BathBaby extends StatefulWidget {
  const BathBaby({
    super.key,
    required this.look,
    required this.frame,
    required this.cue,
    required this.mood,
    required this.trait,
    this.topReserve = 0,
    this.diaper = 0,
    this.onDiaperChanged,
    this.onDiaperDone,
    this.onDiaperAbort,
    this.onDone,
    this.onStep,
    this.skin = BearSkin.boy,
  }) : assert(look != BabyLook.child);

  /// Чей малыш (заказчик 12.12: малышка девочки, «Вариант №1»). Места
  /// смены — общие: голова девочки с бантом и ушками тоже внутри
  /// [faceZone] (бант — до x 761, верх ушек — y 162 артборда; замер рига
  /// девочки, `assets_src/rive/girl/baby/rig_head_girl.json`).
  final BearSkin skin;

  /// Новорождённый или малыш стадии 2 (оба сидят; подгузник меняют только
  /// новорождённому).
  final BabyLook look;

  /// Кадр ванной на сцене.
  final RoomFrame frame;

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Низ шапки с кольцами ухода — свежий подгузник появляется под ним.
  final double topReserve;

  /// Счётчик «Подгузник»: вырос — смена. Пока она идёт, новые нажатия не
  /// считаются.
  final int diaper;

  /// Свежий подгузник на месте — засчитать гигиену.
  final VoidCallback? onDiaperChanged;

  /// Малыш доулыбался — кнопка свободна.
  final VoidCallback? onDiaperDone;

  /// Сцену сняли, пока смена шла. Приходит после кадра, в котором её
  /// сняли (в самом `dispose` дерево перестраивается).
  final VoidCallback? onDiaperAbort;

  /// Малыш доиграл, пока смены нет ([RiveBearTrial.onDone], `BearLife`).
  final VoidCallback? onDone;

  /// Шаг сменился — для проверок.
  final ValueChanged<DiaperStep>? onStep;

  // --- Смена подгузника -----------------------------------------------------
  // Точки малыша — ед. артборда головы (сидит анфас): голова с капюшоном и
  // ушками — сверху (рот — (513; 502), низ капюшона — y 558–562), кофта —
  // от y 565, шорты — y 760–900, ступни — до y 941.

  /// Бёдра: шорты малыша между ножками.
  static const Offset hips = Offset(515, 835);

  /// Облако пара на теле: середина и полуоси. Плотная часть клубов — ниже
  /// подбородка, прозрачный край — ниже рта; по ширине — обе ножки
  /// (x 290–770), низ — у ступней.
  static const Offset steamCentre = Offset(525, 760);
  static const Size steamRadii = Size(250, 120);

  /// Голова с капюшоном и ушками — туда не заходят ни пар, ни искорки, ни
  /// предметы.
  static const Rect faceZone = Rect.fromLTRB(250, 20, 780, 565);

  /// Ширина предметов (вся картинка с полями ореола), ед.: свежий — в
  /// ширину шортиков лежащего малыша сбоку (размер прежний).
  static const double freshWidth = 207;
  static const double oldWidth = 184;

  /// Картинки предметов (`tool/rooms/draw_diaper.py`).
  static const String freshAsset = 'assets/rooms/bath/diaper_fresh.webp';
  static const String oldAsset = 'assets/rooms/bath/diaper_old.webp';
  static const Size itemSize = Size(286, 238);

  /// Откуда появляется свежий: под правым краем нижней полки с
  /// полотенцами, и через что летит — справа от мордочки, у правого края
  /// ванны (px кадра): голова сидящего — между полкой и бёдрами, дуга её
  /// обходит.
  static const Offset shelfSpot = Offset(720, 575);
  static const Offset freshVia = Offset(940, 1345);

  /// Старый: вершина дуги от бёдер и на сколько выше бёдер он уходит за
  /// край (px кадра). Сначала вправо — под мордочкой (голова сидящего прямо
  /// над бёдрами), потом вверх над унитазом за правый край; белый свёрток
  /// виден на белом по голубому ореолу.
  static const Offset oldVia = Offset(380, -20);
  static const double oldRise = -450;

  /// Шаги, с.
  static const double steamInTime = 0.4;
  static const double offTime = 0.7;
  static const double onTime = 0.8;
  static const double steamOutTime = 0.5;

  /// Смена засчитана на этой секунде сценария.
  static const double creditAt = steamInTime + offTime + onTime;

  /// Через сколько после зачёта малыш начинает улыбаться и с какой секунды
  /// шага вспыхивают искорки.
  static const double smileAt = 0.15;
  static const double sparkFrom = 0.1;

  /// Сколько искорок и за сколько секунд они вспыхивают одна за другой.
  static const int sparks = 11;
  static const double sparkSpan = 1.0;

  /// Страховка улыбки: «Улыбка» — 2,5 с; не доиграла (файл не загрузился)
  /// — смена всё равно кончается.
  static const double gladLimit = 4.0;

  /// Предмет проявляется и тает за столько секунд.
  static const double itemFade = 0.2;

  /// «Убрать анимацию»: свежий проявляется и гаснет на месте за столько.
  static const double stillFade = 0.3;

  /// Старый подгузник на секунде [t] шага [DiaperStep.off]; вне шага —
  /// `null`.
  static DiaperPose? oldPose(double t, DiaperPath path) {
    if (t < 0 || t >= offTime) return null;
    final u = t / offTime;
    final show = Curves.easeOut.transform((t / itemFade).clamp(0.0, 1.0));
    final hide = ((offTime - t) / itemFade).clamp(0.0, 1.0);
    // вылетает из пара быстро и замедляется на голубой стене — там его и
    // видно дольше всего (кадры 01.12: с разгоном он был на виду 0,2 с)
    final along = Curves.easeOut.transform(u);
    return (
      at: BathBabyPlace.along(path, along),
      // кувыркается на лету
      angle: -0.3 - 2.2 * along,
      scale: 0.8 + 0.2 * show,
      opacity: show * Curves.easeOut.transform(hide),
    );
  }

  /// Свежий подгузник на секунде [t] шага [DiaperStep.on]; вне шага —
  /// `null`.
  static DiaperPose? freshPose(double t, DiaperPath path) {
    if (t < 0 || t >= onTime) return null;
    final u = t / onTime;
    final show = Curves.easeOut.transform((t / itemFade).clamp(0.0, 1.0));
    final hide = ((onTime - t) / itemFade).clamp(0.0, 1.0);
    return (
      at: BathBabyPlace.along(path, Curves.easeInOut.transform(u)),
      // слетает, покачиваясь, и ложится ровно
      angle: -0.25 * (1 - u) + 0.14 * math.sin(u * math.pi),
      scale: (0.85 + 0.15 * show) * (0.85 + 0.15 * hide),
      opacity: show * Curves.easeOut.transform(hide),
    );
  }

  /// «Убрать анимацию»: свежий у бёдер на секунде [t] сценария — проявился,
  /// полежал, погас к зачёту.
  static DiaperPose? stillPose(double t, Offset hips) {
    if (t < 0 || t >= creditAt) return null;
    final show = (t / stillFade).clamp(0.0, 1.0);
    final hide = ((creditAt - t) / stillFade).clamp(0.0, 1.0);
    return (
      at: hips,
      angle: 0,
      scale: 1,
      opacity: Curves.easeOut.transform(show) * Curves.easeOut.transform(hide),
    );
  }

  /// Слои для проверок: малыш и предметы.
  static const Key babyKey = ValueKey('bath-baby-place');
  static const Key oldKey = ValueKey('bath-diaper-old');
  static const Key freshKey = ValueKey('bath-diaper-fresh');

  /// Заранее раскодировать предметы — иначе первый подгузник появился бы
  /// с опозданием.
  static Future<void> warmUp(BuildContext context) => Future.wait([
    precacheImage(const AssetImage(freshAsset), context),
    precacheImage(const AssetImage(oldAsset), context),
  ]);

  @override
  State<BathBaby> createState() => BathBabyState();
}

/// Состояние [BathBaby]; открыто для проверок ([fx], [time]).
class BathBabyState extends State<BathBaby>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  DiaperStep _step = DiaperStep.idle;

  /// Сколько идёт текущий шаг и вся смена, с.
  double _stepT = 0;
  double _t = 0;

  /// Малыш начал улыбаться — и доулыбался ([RiveBearTrial.onDone]).
  bool _smiled = false;
  bool _done = false;

  /// Пар и искорки — перерисовка каждый кадр без пересборки сцены.
  final BathFx _fx = BathFx();

  /// Часы смены — по ним перерисовываются предметы.
  final ValueNotifier<double> _clock = ValueNotifier(0);

  bool _still = false;

  /// Частицы сцены — для проверок.
  @visibleForTesting
  BathFx get fx => _fx;

  /// Секунда смены — для проверок.
  @visibleForTesting
  double get time => _t;

  bool get _busy => _step != DiaperStep.idle;

  BathBabyPlace get _place =>
      BathBabyPlace.of(widget.frame, topReserve: widget.topReserve);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(BathBaby oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.diaper != oldWidget.diaper &&
        !_busy &&
        widget.look == BabyLook.newborn) {
      _start();
    }
  }

  @override
  void dispose() {
    // Сцену сняли посреди смены — сказать главному экрану после кадра:
    // сейчас дерево перестраивается.
    final abort = widget.onDiaperAbort;
    if (_busy && abort != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => abort());
    }
    _ticker.dispose();
    _clock.dispose();
    _fx.dispose();
    super.dispose();
  }

  void _start() {
    _t = 0;
    _smiled = false;
    _done = false;
    final place = _place;
    if (!_still) {
      final radii = place.steamRadii;
      _fx.cloud(place.steamCentre, w: radii.width, h: radii.height);
    }
    setState(() => _go(DiaperStep.steamIn));
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _go(DiaperStep step) {
    _step = step;
    _stepT = 0;
    widget.onStep?.call(step);
  }

  void _bearDone() {
    if (!_busy) {
      widget.onDone?.call();
    } else if (_smiled) {
      // до улыбки «доиграть» может только своё движение, которое голова
      // сворачивала в начале смены, — оно не в счёт
      _done = true;
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      0.1,
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
    );
    _last = elapsed;
    if (_busy) {
      _stepT += dt;
      _t += dt;
      _advance();
    }
    _steam();
    _fx.step(dt, !_still);
    _clock.value = _t;
    if (!_busy && _fx.idle) _ticker.stop();
  }

  /// Шаги смены: всё по времени, конец улыбки — по концу клипа.
  void _advance() {
    switch (_step) {
      case DiaperStep.idle:
        break;
      case DiaperStep.steamIn:
        if (_stepT >= BathBaby.steamInTime) _go(DiaperStep.off);
      case DiaperStep.off:
        if (_stepT >= BathBaby.offTime) _go(DiaperStep.on);
      case DiaperStep.on:
        if (_stepT >= BathBaby.onTime) {
          _go(DiaperStep.steamOut);
          _sparkle();
          widget.onDiaperChanged?.call();
        }
      case DiaperStep.steamOut:
        if (!_smiled && _stepT >= BathBaby.smileAt) {
          _smiled = true;
          _done = false;
          // тихая «Улыбка»: у новорождённого движения минимальные (ТЗ)
          widget.cue.show(BearFace.love);
        }
        if (_stepT >= BathBaby.steamOutTime) {
          _fx.clearCloud();
          _go(DiaperStep.glad);
        }
      case DiaperStep.glad:
        final smiling = _stepT + BathBaby.steamOutTime - BathBaby.smileAt;
        if (_done || smiling >= BathBaby.gladLimit) {
          setState(() => _go(DiaperStep.idle));
          widget.onDiaperDone?.call();
        }
    }
  }

  /// Плотность и расход облака по шагу.
  void _steam() {
    final cloud = _fx.cloudNow;
    if (cloud == null) return;
    switch (_step) {
      case DiaperStep.steamIn:
        cloud
          ..level = Curves.easeOut.transform(
            (_stepT / BathBaby.steamInTime).clamp(0.0, 1.0),
          )
          ..spread = 0;
      case DiaperStep.off || DiaperStep.on:
        cloud
          ..level = 1
          ..spread = 0;
      case DiaperStep.steamOut:
        final u = (_stepT / BathBaby.steamOutTime).clamp(0.0, 1.0);
        cloud
          ..level = 1 - Curves.easeIn.transform(u)
          ..spread = u;
      case DiaperStep.glad || DiaperStep.idle:
        _fx.clearCloud();
    }
  }

  /// Искорки чистоты: венцом по бокам и под телом и по самому телу, одна за
  /// другой; на мордочку (она над телом), под кнопки и за край экрана не
  /// попадают.
  void _sparkle() {
    if (_still) return;
    final place = _place;
    final r = _fx.random;
    final c = place.steamCentre;
    final radii = place.steamRadii;
    final face = place.faceZone;
    final floor = place.floorY;
    for (var i = 0; i < BathBaby.sparks; i++) {
      final size = (16 + r.nextDouble() * 20) * place.unit;
      // две из трёх — венцом вокруг тела (бока и низ: над телом — голова),
      // остальные — по самому телу
      final Offset p;
      if (i % 3 != 2) {
        final a = math.pi * (-0.2 + 1.4 * r.nextDouble());
        final k = 0.85 + 0.3 * r.nextDouble();
        p =
            c +
            Offset(math.cos(a) * radii.width, math.sin(a) * radii.height) * k;
      } else {
        final a = r.nextDouble() * 2 * math.pi;
        final k = 0.15 + 0.4 * r.nextDouble();
        p =
            c +
            Offset(math.cos(a) * radii.width, math.sin(a) * radii.height) * k;
      }
      final reach = size * 1.2;
      // от воротника — ещё на ладошку: искорка у самого подбородка читалась
      // бы «на лице»
      final top = face.bottom + reach + 40 * place.unit;
      final right = place.scene.width - reach - 4;
      _fx.spark(
        Offset(
          p.dx.clamp(reach + 4, math.max(reach + 4, right)),
          p.dy.clamp(top, math.max(top, floor - reach)),
        ),
        r: size,
        delay:
            BathBaby.sparkFrom +
            BathBaby.sparkSpan * (i + r.nextDouble() * 0.6) / BathBaby.sparks,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = _place;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            // пока идёт смена, малыш касаний не ловит: реакция на тап
            // перебила бы «Улыбку»
            ignoring: _busy,
            child: NurseryBaby(
              key: BathBaby.babyKey,
              look: widget.look,
              frame: widget.frame,
              cue: widget.cue,
              mood: widget.mood,
              trait: widget.trait,
              holdStill: _busy,
              onDone: _bearDone,
              skin: widget.skin,
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: _clock,
              builder: (context, _, _) =>
                  Stack(clipBehavior: Clip.none, children: _items(place)),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: BathFxPainter(_fx)),
            ),
          ),
        ),
      ],
    );
  }

  /// Предметы в кадре: старый на шаге `off`, свежий на шаге `on`; «убрать
  /// анимацию» — только свежий у бёдер.
  List<Widget> _items(BathBabyPlace place) {
    if (!_busy) return const [];
    if (_still) {
      return [
        _item(
          BathBaby.freshKey,
          BathBaby.freshAsset,
          BathBaby.stillPose(_t, place.hips),
          place.freshWidth,
        ),
      ];
    }
    return [
      if (_step == DiaperStep.off)
        _item(
          BathBaby.oldKey,
          BathBaby.oldAsset,
          BathBaby.oldPose(_stepT, place.oldPath),
          place.oldWidth,
        ),
      if (_step == DiaperStep.on)
        _item(
          BathBaby.freshKey,
          BathBaby.freshAsset,
          BathBaby.freshPose(_stepT, place.freshPath),
          place.freshWidth,
        ),
    ];
  }

  Widget _item(Key key, String asset, DiaperPose? pose, double width) {
    if (pose == null || pose.opacity <= 0) return const SizedBox.shrink();
    final w = width * pose.scale;
    final h = w * BathBaby.itemSize.height / BathBaby.itemSize.width;
    return Positioned(
      key: key,
      left: pose.at.dx - w / 2,
      top: pose.at.dy - h / 2,
      width: w,
      height: h,
      child: Opacity(
        opacity: pose.opacity,
        child: Transform.rotate(
          angle: pose.angle,
          child: Image.asset(asset, fit: BoxFit.fill, gaplessPlayback: true),
        ),
      ),
    );
  }
}
