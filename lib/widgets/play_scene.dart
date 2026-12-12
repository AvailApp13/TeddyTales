/// «Поиграть» (КП 4.3 «действия ухода — игра», 6.4; ТЗ аниматора
/// `act_play` — «играет с игрушкой, подпрыгивает», стадии 2–5).
///
/// Заказчик 12.12: «Да, делай „Поиграть“» — по раскадровке
/// (`docs/rive-bear.md`, раздел «Поиграть»): только готовые клипы рига и
/// картинки игрушек комнаты, без новых рисунков и без сверх КП.
///
/// | Шаг | Что видно | Клип |
/// |---|---|---|
/// | нажали | игрушка у ковра подпрыгивает дважды — «зовёт» | слой приложения |
/// | 1 | моргнул, бровки вверх, «о», подпрыгнул | №3 «Удивление», 2,2 с |
/// | 2 | реакция своего характера, игрушка скачет в ответ | №31 «Касание», 1,4–2,4 с |
/// | 3 | «ха-ха», два подскока, игрушка скачет в такт | №2 «Смех», 4,0–4,2 с |
/// | конец | покой характера; засчитано — `playWithBear` | петли №25–30 |
///
/// Малыш стадии 2 — «Удивление» → «Смех», без №31 и без подскоков: живая у
/// него только голова, тело — картинка.
///
/// Второй вариант (КП 4.7, заказчик 12.12: «Да, все действия»): первым шагом
/// №21 «Прислушался» (2,8 с) — игрушка «зовёт», мишка замер и прислушался;
/// дальше как обычно. Наугад поровну, не больше двух одинаковых подряд,
/// первый раз после запуска — «Удивление» (`cue.variety.play`). Сцена
/// 8,4–9,2 с вместо 7,8–8,6. Шаги идут по настоящему концу клипа
/// ([bearDone]), как пробуждение: следующий начинается, когда предыдущий
/// доиграл, — рот один в каждом кадре.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import '../game/play_toy.dart';

/// Кто играет: «ребёнок» (стадии 3–5) или малыш стадии 2 (сидит, живая
/// только голова) — у мальчика и у девочки (с 12.12).
enum PlayLook { child, baby }

/// Кто играет — по герою и стадии на экране, как кнопки кухни и ванной
/// ([buttonStage], [babyLook]); `null` — игры нет: новорождённому `act_play`
/// не положен (ТЗ аниматора — со стадии 2), кнопки у него нет, как
/// «Искупаться» (U-48). У девочки — так же (с 12.12 её малышка, «Вариант
/// №1»; до того она на всех стадиях была «ребёнком», U-02).
PlayLook? playLookOf({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
}) {
  if (buttonStage(hero: hero, server: server, picked: picked) ==
      BearStage.newborn) {
    return null;
  }
  return babyLook(hero: hero, server: server, picked: picked).isBaby
      ? PlayLook.baby
      : PlayLook.child;
}

/// Поза игрушки в прыжке: подъём — доля её высоты, сплющивание, наклон
/// (радианы, вокруг её низа).
@immutable
class PlayToyPose {
  const PlayToyPose({
    required this.lift,
    this.sx = 1,
    this.sy = 1,
    this.tilt = 0,
  });

  final double lift;
  final double sx;
  final double sy;
  final double tilt;
}

/// Один прыжок игрушки: когда начался (секунды сцены), на сколько её
/// высот поднимается и куда наклоняется.
class _Hop {
  const _Hop(this.at, this.height, this.tilt);

  final double at;
  final double height;
  final double tilt;
}

/// Сцена «Поиграть»: кто что играет и когда. Экран зовёт [start], мишка
/// сообщает «доиграл» ([bearDone]); ушли из игровой, открыли «Обставить»,
/// магазин, урок, началась сцена роста, уснул — [abort].
class PlayDirector extends ChangeNotifier {
  PlayDirector({
    required TickerProvider vsync,
    required this.cue,
    this.stepLimit = const Duration(seconds: 12),
    this.waitLimit = const Duration(milliseconds: 2500),
  }) {
    _ticker = vsync.createTicker(_onTick);
  }

  final BearFaceCue cue;

  /// Мишка так и не доиграл шаг (файл не загрузился) — следующий шаг идёт
  /// сам, сцена не повисает.
  final Duration stepLimit;

  /// Мишка был занят своим (разбивка покоя доигрывает) — первый клип ждёт,
  /// пока он освободится, но не дольше этого.
  final Duration waitLimit;

  late final Ticker _ticker;

  /// Часы сцены, секунды: на них подписаны прыжки игрушки и подскоки
  /// мишки. Слушают только слой игрушки и слой мишки — экран целиком
  /// каждый кадр не перестраивается.
  final ValueNotifier<double> time = ValueNotifier<double>(0);

  /// Шаги «ребёнка»: №3 «Удивление» → №31 «Касание» (реакция своего
  /// характера) → №2 «Смех».
  static const List<BearFace> childFaces = [
    BearFace.surprised,
    BearFace.touch,
    BearFace.laugh,
  ];

  /// Шаги малыша стадии 2: «Удивление» → «Смех».
  static const List<BearFace> babyFaces = [BearFace.surprised, BearFace.laugh];

  /// Шаги сцены; [listen] — второй вариант: первым шагом №21
  /// «Прислушался» вместо «Удивления».
  static List<BearFace> facesFor(PlayLook look, {bool listen = false}) {
    final faces = look == PlayLook.baby ? babyFaces : childFaces;
    if (!listen) return faces;
    return [BearFace.bonusListen, ...faces.skip(1)];
  }

  /// Прыжок игрушки, секунды: присела — в воздухе — приземлилась.
  static const double hopLength = 0.36;

  /// Подскоки мишки в «Смехе» — как в сцене роста
  /// ([GrowthDirector.hopsAfterJoy]): через 0,05 и 0,41 с после начала, по
  /// 0,3 с, на 3,5 % роста.
  static const List<double> bearHopsAfterLaugh = [0.05, 0.41];
  static const double bearHopLength = 0.3;
  static const double bearHopHeight = 0.035;

  List<BearFace>? _faces;
  int _step = -1;
  int? _shownSerial;
  bool _waiting = false;
  bool _reduced = false;
  bool _bearHops = true;
  bool _credited = false;
  VoidCallback? _onCredit;
  VoidCallback? _onEnd;
  Timer? _guard;
  double? _laughAt;
  final List<_Hop> _hops = [];
  Duration _elapsed = Duration.zero;

  /// Идёт ли сцена (и ждёт ли первый клип).
  bool get busy => _faces != null;

  /// Место игрушки, которая прыгает (`nursery.toy_right` /
  /// `nursery.toy_left`); `null` — играет без игрушки.
  String? get toySlot => busy ? _toySlot : null;
  String? _toySlot;

  /// Сколько раз игра засчитана — ключ раскрытия колец (видно, как
  /// выросла «Игра»).
  int get credits => _creditCount;
  int _creditCount = 0;

  /// Какой шаг сейчас (для проверок): −1 — первый клип ещё ждёт.
  int get step => _step;

  /// Начать. [onCredit] — засчитать уход (один раз: в конце или при обрыве
  /// после начала «Смеха»), [onEnd] — сцена кончилась любым путём.
  /// [reduced] — «уменьшить движение»: только клипы, без прыжков и
  /// подскоков. Идёт сцена — ничего не делает.
  bool start({
    required PlayLook look,
    String? toySlot,
    bool reduced = false,
    required VoidCallback onCredit,
    VoidCallback? onEnd,
  }) {
    if (busy) return false;
    _faces = facesFor(look, listen: cue.variety.play.pickSecond());
    _bearHops = look == PlayLook.child;
    _toySlot = toySlot;
    _reduced = reduced;
    _onCredit = onCredit;
    _onEnd = onEnd;
    _credited = false;
    _step = -1;
    _shownSerial = null;
    _laughAt = null;
    _hops.clear();
    _elapsed = Duration.zero;
    time.value = 0;
    _waiting = true;
    _ticker.start();
    notifyListeners();
    _tryBegin();
    return true;
  }

  /// Первый клип — когда мишка свободен: новая эмоция поверх идущей
  /// вернула бы её в покой скачком. Своих движений мишка в сцене не
  /// начинает (`holdStill`), начатое доигрывает в покой.
  void _tryBegin() {
    if (!_waiting) return;
    if (cue.bearBusy && _elapsed < waitLimit) return;
    _waiting = false;
    _next();
  }

  /// Мишка доиграл (`RiveBearTrial.onDone`): следующий шаг или конец. Пока
  /// шла сцена, кто-то показал своё ([BearFaceCue.serial]) — сцена
  /// снимается.
  void bearDone() {
    if (!busy) return;
    if (_waiting) {
      _tryBegin();
      return;
    }
    if (cue.serial != _shownSerial) {
      abort();
      return;
    }
    _next();
  }

  void _next() {
    final faces = _faces;
    if (faces == null) return;
    _step++;
    if (_step >= faces.length) {
      _finish();
      return;
    }
    final face = faces[_step];
    final now = _now;
    cue.show(face);
    _shownSerial = cue.serial;
    _guard?.cancel();
    _guard = Timer(stepLimit, () {
      if (busy && cue.serial == _shownSerial) _next();
    });
    if (_reduced) return;
    switch (face) {
      case BearFace.surprised || BearFace.bonusListen:
        // игрушка «зовёт»: два скачка
        _hops
          ..add(_Hop(now, 0.42, -0.10))
          ..add(_Hop(now + 0.34, 0.30, 0.08));
      case BearFace.touch:
        _hops.add(_Hop(now + 0.05, 0.30, 0.08));
      case BearFace.laugh:
        _laughAt = now;
        // в такт «ха», каждый ниже
        _hops
          ..add(_Hop(now + 0.75, 0.34, 0.10))
          ..add(_Hop(now + 1.55, 0.24, -0.08))
          ..add(_Hop(now + 2.35, 0.15, 0.06));
      default:
        break;
    }
  }

  double get _now => _elapsed.inMicroseconds / 1e6;

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    time.value = _now;
    if (_waiting) _tryBegin();
  }

  void _finish() {
    final onCredit = _onCredit;
    _stop();
    _giveCredit(onCredit);
    _end();
  }

  /// Сцену сняли: ушли из игровой, «Обставить», магазин, урок, рост, уснул,
  /// кто-то показал своё. Уже начался «Смех» — уход засчитывается (один раз,
  /// как купание); раньше — нет.
  void abort() {
    final faces = _faces;
    if (faces == null) return;
    final laughing =
        _step >= 0 && _step < faces.length && faces[_step] == BearFace.laugh;
    final onCredit = _onCredit;
    _stop();
    if (laughing) _giveCredit(onCredit);
    _end();
  }

  /// Засчитать — один раз за сцену.
  void _giveCredit(VoidCallback? onCredit) {
    if (_credited) return;
    _credited = true;
    _creditCount++;
    onCredit?.call();
  }

  void _stop() {
    _faces = null;
    _waiting = false;
    _guard?.cancel();
    _guard = null;
    _ticker.stop();
    _hops.clear();
    _laughAt = null;
    time.value = 0;
  }

  void _end() {
    final onEnd = _onEnd;
    _onEnd = null;
    _onCredit = null;
    notifyListeners();
    onEnd?.call();
  }

  /// Поза игрушки сейчас; `null` — стоит, как стояла (рисуется прежним
  /// слоем вместе с тенью).
  PlayToyPose? toyPoseAt(double t) {
    if (!busy || _reduced) return null;
    for (final hop in _hops) {
      final u = (t - hop.at) / hopLength;
      if (u > 0 && u < 1) return hopPose(u, hop.height, hop.tilt);
    }
    return null;
  }

  /// Подскок мишки сейчас — доля его роста (вверх).
  double bearLiftAt(double t) {
    final laugh = _laughAt;
    if (!busy || _reduced || !_bearHops || laugh == null) return 0;
    var lift = 0.0;
    for (final at in bearHopsAfterLaugh) {
      final u = (t - laugh - at) / bearHopLength;
      if (u > 0 && u < 1) lift += bearHopHeight * math.sin(math.pi * u);
    }
    return lift;
  }

  /// Прыжок [u] ∈ (0; 1): присела (0–0,12) — в воздухе, вытянулась
  /// (0,12–0,88) — приземлилась, сплющилась (0,88–1).
  static PlayToyPose hopPose(double u, double height, double tilt) {
    double bump(double from, double to) =>
        u <= from || u >= to ? 0 : math.sin(math.pi * (u - from) / (to - from));
    final crouch = bump(0, 0.12) + bump(0.88, 1);
    final air = bump(0.12, 0.88);
    return PlayToyPose(
      lift: height * air,
      sx: 1 + 0.08 * crouch - 0.03 * air,
      sy: 1 - 0.09 * crouch + 0.05 * air,
      tilt: tilt * air,
    );
  }

  @override
  void dispose() {
    _guard?.cancel();
    _ticker.dispose();
    time.dispose();
    super.dispose();
  }
}

/// Слой мишка в «Поиграть»: два подскока в «Смехе» — сдвигом всего слоя
/// вверх, как подскоки в сцене роста. Обёртка стоит всегда (вне сцены —
/// ноль): мишка не пересоздаётся.
class PlayBearMotion extends StatelessWidget {
  const PlayBearMotion({
    super.key,
    required this.director,
    required this.height,
    required this.child,
  });

  final PlayDirector director;

  /// Рост мишка, пикселей: в его долях подскок.
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: director.time,
      child: child,
      builder: (context, t, child) {
        // Преобразование стоит всегда (вне подскока — нулевое): иначе
        // мишка пересоздавался бы на каждом подскоке.
        final lift = director.bearLiftAt(t) * height;
        return Transform.translate(offset: Offset(0, -lift), child: child);
      },
    );
  }
}

/// Игрушка у ковра в прыжке: тень остаётся на полу и бледнеет, под
/// игрушкой — мягкое пятно, сама игрушка подпрыгивает, сплющивается и
/// наклоняется вокруг своего низа. Не в прыжке — прежний слой целиком
/// ([still]): вещь и тень ровно такие, как в комнате.
class PlayToyHop extends StatelessWidget {
  const PlayToyHop({
    super.key,
    required this.director,
    required this.toy,
    required this.toyAsset,
    required this.shadowAsset,
    required this.still,
  });

  final PlayDirector director;
  final PlayToy toy;
  final String toyAsset;
  final String shadowAsset;
  final Widget still;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => ValueListenableBuilder<double>(
        valueListenable: director.time,
        builder: (context, t, _) {
          final pose = director.toyPoseAt(t);
          if (pose == null) return still;
          final w = c.maxWidth;
          final h = c.maxHeight;
          final foot = Offset(toy.footX * w, toy.footY * h);
          final up = pose.lift * toy.height * h;
          final m = Matrix4.identity()
            ..translateByDouble(foot.dx, foot.dy - up, 0, 1)
            ..rotateZ(pose.tilt)
            ..scaleByDouble(pose.sx, pose.sy, 1, 1)
            ..translateByDouble(-foot.dx, -foot.dy, 0, 1);
          final fade = math.max(0.3, 1 - 0.6 * pose.lift / 0.45);
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: fade,
                child: Image.asset(
                  shadowAsset,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
              CustomPaint(
                painter: _ContactShadow(
                  foot: foot,
                  width: toy.width * w * (0.95 - 0.25 * pose.lift / 0.45),
                  height: toy.height * h * 0.10,
                  opacity: 0.55 * fade,
                ),
              ),
              Transform(
                transform: m,
                child: Image.asset(
                  toyAsset,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Мягкое пятно на полу под игрушкой в воздухе.
class _ContactShadow extends CustomPainter {
  _ContactShadow({
    required this.foot,
    required this.width,
    required this.height,
    required this.opacity,
  });

  final Offset foot;
  final double width;
  final double height;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF2E1E18).withValues(alpha: opacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(2, height));
    canvas.drawOval(
      Rect.fromCenter(
        center: foot.translate(width * 0.04, 0),
        width: width,
        height: height * 2,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ContactShadow old) =>
      old.foot != foot ||
      old.width != width ||
      old.height != height ||
      old.opacity != opacity;
}
