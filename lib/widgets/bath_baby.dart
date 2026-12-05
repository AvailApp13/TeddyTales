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
  /// Лежит на коврике, смены нет.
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

/// Где малыш в ванной и всё, что считается от него: линия лежащего, пар,
/// пути предметов — координаты сцены.
@immutable
class BathBabyPlace {
  const BathBabyPlace._({
    required this.look,
    required this.scene,
    required this.shift,
    required this.origin,
    required this.unit,
    required this.frameUnit,
    required this.frameOrigin,
    required this.topReserve,
  });

  /// [buttonsTop] — верх ряда кнопок ванной на сцене; [pawTop] — верх лапы
  /// в правом нижнем углу; [topReserve] — низ шапки с кольцами ухода.
  factory BathBabyPlace.of(
    RoomFrame frame,
    BabyLook look, {
    double? buttonsTop,
    double? pawTop,
    double topReserve = 0,
  }) {
    final width = frame.scene.width;
    final u = NurseryBaby.unit(frame);
    final home = NurseryBaby.origin(frame, look, width);
    var shift = Offset.zero;
    if (look == BabyLook.lying) {
      // Новорождённый: бок — на мордочке коврика, а не на дальнем его краю,
      // как вышло бы по линии игровой (ножки упирались в унитаз).
      var side = frame.rect.top + BathBaby.lieLine / 1672 * frame.rect.height;
      // …но тень — не ближе [BathBaby.buttonsGap] к ряду кнопок
      if (buttonsTop != null) {
        side = math.min(
          side,
          buttonsTop -
              BathBaby.buttonsGap -
              (BathBaby.lieShadowBottom - BabyBody.lieFloor) * u,
        );
      }
      // …и ножки с их тенью — над лапой, если достают до неё по ширине
      final right = home.dx + BabyBody.lieRight * u;
      if (pawTop != null && right > width - BathBaby.pawReach) {
        side = math.min(
          side,
          pawTop -
              BathBaby.pawGap -
              (BathBaby.lieLegsBottom - BabyBody.lieFloor) * u,
        );
      }
      shift = Offset(0, side - (home.dy + BabyBody.lieFloor * u));
    }
    return BathBabyPlace._(
      look: look,
      scene: frame.scene,
      shift: shift,
      origin: home + shift,
      unit: u,
      frameUnit: frame.rect.width / 941,
      frameOrigin: frame.rect.topLeft,
      topReserve: topReserve,
    );
  }

  final BabyLook look;
  final Size scene;

  /// На сколько малыш в ванной сдвинут от места игровой.
  final Offset shift;

  /// Начало артборда головы малыша на сцене и пикселей на его единицу.
  final Offset origin;
  final double unit;

  /// Пикселей сцены на px кадра ванной 941 × 1672 и его левый верхний угол.
  final double frameUnit;
  final Offset frameOrigin;

  final double topReserve;

  /// Точка тела лежащего (ед. артборда головы до её поворота) на сцене.
  Offset body(Offset units) => origin + units * unit;

  /// Точка кадра ванной (px 941 × 1672) на сцене.
  Offset frame(Offset px) => frameOrigin + px * frameUnit;

  /// Бок лежащего на полу и самый низ его тени.
  double get sideY => origin.dy + BabyBody.lieFloor * unit;
  double get shadowBottom => origin.dy + BathBaby.lieShadowBottom * unit;

  /// Низ ножек и их тени — того, что по ширине достаёт до лапы.
  double get legsBottom => origin.dy + BathBaby.lieLegsBottom * unit;

  /// Бёдра — откуда выходит старый подгузник и куда ложится свежий.
  Offset get hips => body(BathBaby.hips);

  /// Середина и полуоси облака пара над телом.
  Offset get steamCentre => body(BathBaby.steamCentre);
  Size get steamRadii => BathBaby.steamRadii * unit;

  /// Мордочка с капюшоном на сцене — туда не заходят ни пар, ни искорки,
  /// ни предметы.
  Rect get faceZone => Rect.fromPoints(
    body(BathBaby.faceZone.topLeft),
    body(BathBaby.faceZone.bottomRight),
  );

  /// Ширина предметов на сцене.
  double get freshWidth => BathBaby.freshWidth * unit;
  double get oldWidth => BathBaby.oldWidth * unit;

  /// Старый: из пара у бёдер дугой вправо-вверх, по голубой стене над
  /// бачком, за край экрана.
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

  /// Свежий: из-под нижней полки с полотенцами дугой над ванной в облако.
  /// На высоких планшетах полка уходит под шапку — тогда он появляется
  /// сразу под кольцами ухода.
  DiaperPath get freshPath {
    final shelf = frame(BathBaby.shelfSpot);
    // с запасом на поворот: предмет шире, чем выше
    final half = freshWidth * 0.55;
    final from = Offset(shelf.dx, math.max(shelf.dy, topReserve + half));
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
/// согласован: предметы рисуем сами, малыш лёжа, подгузник меняется под
/// облачком пара, малыш радуется).
///
/// Сам малыш — тот же [NurseryBaby], что в игровой (голова Rive-мишка без
/// тела, под ней тело из листа D), того же роста: [BabyBody.headScale] от
/// «ребёнка» этой комнаты. Новорождённый ([BabyLook.lying]) лежит на
/// мордочке коврика ([BathBabyPlace]); малыш стадии 2 ([BabyLook.sitting])
/// сидит на линии стоп «ребёнка». «Ребёнка» рисует прежняя сцена купания
/// (`BathScene`) — она не меняется.
///
/// «Подгузник» ([diaper] вырос) — около 4,6 с:
///
/// 1. [DiaperStep.steamIn], [steamInTime]: над телом нарастает облачко пара
///    ([BathFx.cloud]); голова видна и своих движений не начинает
///    ([RiveBearTrial.holdStill]), касаний малыш не ловит;
/// 2. [DiaperStep.off], [offTime]: свёрнутый старый подгузник выходит из
///    пара у бёдер и дугой улетает вправо-вверх за край экрана
///    ([BathBabyPlace.oldPath]); пар «подкипает»;
/// 3. [DiaperStep.on], [onTime]: свежий появляется под полкой с полотенцами
///    и дугой над ванной слетает в облако ([BathBabyPlace.freshPath]);
/// 4. свежий на месте — [onDiaperChanged]: гигиена, ровно один раз;
/// 5. [DiaperStep.steamOut], [steamOutTime]: пар расходится, вокруг тела
///    вспыхивают искорки чистоты (не на мордочке), через [smileAt] —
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
    this.buttonsTop,
    this.pawTop,
    this.topReserve = 0,
    this.diaper = 0,
    this.onDiaperChanged,
    this.onDiaperDone,
    this.onDiaperAbort,
    this.onDone,
    this.onStep,
  }) : assert(look != BabyLook.child);

  /// Новорождённый лежит, малыш стадии 2 сидит.
  final BabyLook look;

  /// Кадр ванной на сцене.
  final RoomFrame frame;

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Верх ряда кнопок ванной и верх лапы на сцене: лежащий — над ними
  /// ([buttonsGap], [pawGap]); низ шапки с кольцами ухода — свежий
  /// подгузник появляется под ним.
  final double? buttonsTop;
  final double? pawTop;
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

  // --- Место лежащего -------------------------------------------------------

  /// Линия бока лежащего — мордочка коврика, y кадра 941 × 1672 (мордочка
  /// — y 1330–1510, её середина по глубине ближе к нам).
  static const double lieLine = 1470;

  /// Самый низ тени лежащего и низ его ножек с их тенью (правая треть — то,
  /// что по ширине достаёт до лапы) — ед. артборда головы, замер по
  /// картинкам `baby_lie.png` и `baby_lie_shadow.png` (бок — 672).
  static const double lieShadowBottom = 700;
  static const double lieLegsBottom = 668;

  /// Сколько держать между тенью и рядом кнопок, между ножками и лапой.
  static const double buttonsGap = 12;
  static const double pawGap = 8;

  /// Лапа занимает столько от правого края сцены (круг 70 и отступ 16).
  static const double pawReach = 86;

  // --- Смена подгузника -----------------------------------------------------
  // Точки тела — ед. артборда головы до её поворота: голова слева (макушка
  // — x 100), шея — x 600, ножки — до x 1109, бок на полу — y 672.

  /// Бёдра: шорты малыша.
  static const Offset hips = Offset(944, 423);

  /// Облако пара над телом: середина и полуоси. Левее шеи плотный пар не
  /// заходит: подбородок — x ≈ 660.
  static const Offset steamCentre = Offset(915, 425);
  static const Size steamRadii = Size(205, 200);

  /// Капюшон с мордочкой лежащего: рот — (601; 419), подбородок — x ≈ 660.
  static const Rect faceZone = Rect.fromLTRB(90, 150, 680, 690);

  /// Ширина предметов (вся картинка с полями ореола), ед.: свежий на
  /// бёдрах — в ширину шортиков.
  static const double freshWidth = 207;
  static const double oldWidth = 184;

  /// Картинки предметов (`tool/rooms/draw_diaper.py`).
  static const String freshAsset = 'assets/rooms/bath/diaper_fresh.png';
  static const String oldAsset = 'assets/rooms/bath/diaper_old.png';
  static const Size itemSize = Size(286, 238);

  /// Откуда появляется свежий: под нижней полкой с полотенцами, и через
  /// что летит — над правым краем ванны (px кадра).
  static const Offset shelfSpot = Offset(520, 575);
  static const Offset freshVia = Offset(750, 700);

  /// Старый: вершина дуги от бёдер и на сколько выше бёдер он уходит за
  /// край (px кадра). Взлетает над унитазом и уходит по голубой стене у
  /// правого края, над держателем бумаги: на белом унитазе и на ванне
  /// белый свёрток читается хуже (кадры 01.12).
  static const Offset oldVia = Offset(40, -400);
  static const double oldRise = -370;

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

  /// Слои для проверок: малыш со сдвигом в ванную и предметы.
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

  BathBabyPlace get _place => BathBabyPlace.of(
    widget.frame,
    widget.look,
    buttonsTop: widget.buttonsTop,
    pawTop: widget.pawTop,
    topReserve: widget.topReserve,
  );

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
        widget.look == BabyLook.lying) {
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

  /// Искорки чистоты: над телом и по нему, одна за другой; на мордочку, под
  /// кнопки и за край экрана не попадают.
  void _sparkle() {
    if (_still) return;
    final place = _place;
    final r = _fx.random;
    final c = place.steamCentre;
    final radii = place.steamRadii;
    final face = place.faceZone;
    final floor = place.sideY;
    for (var i = 0; i < BathBaby.sparks; i++) {
      final size = (16 + r.nextDouble() * 20) * place.unit;
      // две из трёх — венцом над телом, остальные — по самому телу
      final Offset p;
      if (i % 3 != 2) {
        final a = -math.pi * (0.12 + 0.76 * r.nextDouble());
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
      final left = face.right + reach + 40 * place.unit;
      _fx.spark(
        Offset(
          p.dx.clamp(left, math.max(left, place.scene.width - reach - 4)),
          math.min(p.dy, floor - reach),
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
            child: Transform.translate(
              key: BathBaby.babyKey,
              offset: place.shift,
              child: NurseryBaby(
                look: widget.look,
                frame: widget.frame,
                cue: widget.cue,
                mood: widget.mood,
                trait: widget.trait,
                holdStill: _busy,
                onDone: _bearDone,
              ),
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
