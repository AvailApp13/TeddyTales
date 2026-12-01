import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import 'room_scene_backdrop.dart';

/// Шаги купания ([BathScene]).
enum BathStep {
  /// Стоит на коврике, купания нет.
  stand,

  /// Пар у коврика: мишка тает.
  vanish,

  /// Пар в ванне расходится: мишка проявляется по грудь в пене.
  tubIn,

  /// Трёт лапками капюшон и хихикает, вокруг пузыри и брызги.
  giggle,

  /// Встряхивает головой — уши и капюшон хлопают, капли в стороны.
  shake,

  /// Пар в ванне: мишка тает.
  tubOut,

  /// Пар у коврика расходится: мишка снова стоит.
  rugIn,

  /// Отряхивается всем телом — дрожь «грязнули», капли со всего силуэта.
  rugShake,
}

/// Учёт купания на главном экране: номер купания для [BathScene.run],
/// занята ли «Искупаться» ([busy]) и засчитано ли купание — ровно один
/// раз: дошло до конца ([finish]) или оборвано, когда мишка уже сидел в
/// ванне ([cancel]).
class BathTicket {
  /// Сколько раз начинали купание — растёт на каждом [start].
  int run = 0;

  /// Купание идёт.
  bool busy = false;

  bool _soaked = false;

  /// Нажали «Искупаться»: `true` — купание началось; пока идёт — `false`.
  bool start() {
    if (busy) return false;
    run++;
    busy = true;
    _soaked = false;
    return true;
  }

  /// Мишка сел в ванну ([BathScene.onSoaked]).
  void soak() {
    if (busy) _soaked = true;
  }

  /// Мишка на коврике отряхнулся: `true` — засчитать купание.
  bool finish() {
    if (!busy) return false;
    busy = false;
    _soaked = false;
    return true;
  }

  /// Купание оборвали (ушли из ванной, уснул): `true` — засчитать, мишка
  /// уже сидел в ванне.
  bool cancel() {
    if (!busy) return false;
    final soaked = _soaked;
    busy = false;
    _soaked = false;
    return soaked;
  }
}

/// Ванная: мишка на коврике и купание (заказчик 01.12; ТЗ `act_wash` —
/// умывание, брызги, отряхивание).
///
/// Мишка стоит на мордочке коврика — того же роста, что в других комнатах
/// (заказчик: «при переходе из комнаты в комнату размер не меняется»).
/// Нажали «Искупаться» ([run] вырос) — мишка за ~0,35 с мягко тает в
/// облачке пара и проявляется в ванне: сидит лицом к нам по грудь в пене,
/// лапки на бортике. Тело скрыто передним слоем — бортом ванны с пеной
/// (`assets/rooms/bath/tub_front.png`, `tool/rooms/cut_bath_v2.py`), который
/// лежит поверх мишка, как одеяло в спальне. В ванне трёт лапками капюшон и
/// хихикает, вокруг взлетают мыльные пузыри и брызги, потом встряхивает
/// головой (уши хлопают). Снова пар — мишка на коврике и отряхивается всем
/// телом. Тогда — [onWashed]: гигиена и монеты по серверной механике
/// (`BearController.washBear`, `record_care('wash')`).
///
/// Мишка один ([RiveBearTrial]): под паром его коробка переезжает с коврика
/// в ванну и обратно — файл не грузится заново, дыхание не прерывается. В
/// ванне он сидит ([RiveBearTrial.seated]: спокойное дыхание, таз без
/// подскоков), руки целые ([RiveBearTrial.tuckArms] = false). Шаги идут по
/// настоящему концу клипов ([RiveBearTrial.onDone]), а не по настенным
/// часам (урок аудита 29.11); сроки — только страховка, если мишка так и не
/// доиграл (файл не загрузился).
///
/// Только готовые клипы рига, ни один не меняется (два рта, нижнее веко,
/// воротник — правила заказчика): «Смех» `emo_laugh`, «Встряхнулся»
/// `idle_bonus_5`, дрожь из петли «грязнули» `mood_dirty`
/// ([BearLoopWindow]), подъём лапок `paw_up_both` ([BearArmPose]).
///
/// Девочка — та же сцена: её риг, её клипы, её петли. ⚠ У девочки лапок
/// пока нет (дорожка «лапки девочки», `docs/paws/plan.md`, разд. 10) — в
/// ванне без жеста лапками, только мимика, пузыри и брызги; руки в покое
/// уходят под пену. Когда лапки появятся, тот же [BearArmPose] заработает у
/// неё сам.
///
/// Слои снизу вверх: мишка → передний борт с пеной (только пока мишек в
/// ванне; переключается под паром) → пузыри и брызги → пар. Касаний не
/// ловит ничего, кроме стоящего мишка, — и тот только когда купания нет.
/// Системная настройка «убрать анимацию» — только переходы прозрачностью,
/// без пара и частиц.
class BathScene extends StatefulWidget {
  const BathScene({
    super.key,
    required this.frame,
    required this.cue,
    this.mood = BearMood.normal,
    this.trait = BearTrait.active,
    this.skin = BearSkin.boy,
    this.run = 0,
    this.onSoaked,
    this.onWashed,
    this.onTap,
    this.onDone,
    this.onStep,
  });

  /// Кадр ванной на сцене — от него все места: коврик, ванна, слой.
  final RoomFrame frame;

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Герой (КП 2.4); проверочная плитка ленты ([BearFaceCue.hero]) его
  /// подменяет.
  final BearSkin skin;

  /// Счётчик «Искупаться»: вырос — купание. Пока купание идёт, новые
  /// нажатия не считаются.
  final int run;

  /// Мишка сел в ванну — купание засчитывается, даже если из ванной
  /// сейчас уйдут.
  final VoidCallback? onSoaked;

  /// Купание кончилось: мишка на коврике отряхнулся.
  final VoidCallback? onWashed;

  /// Тап по стоящему мишке (погладить, КП 7.6).
  final VoidCallback? onTap;

  /// Мишка доиграл, пока купания нет ([RiveBearTrial.onDone], `BearLife`).
  final VoidCallback? onDone;

  /// Шаг сменился — для проверок.
  final ValueChanged<BathStep>? onStep;

  /// Коробка мишка в ванне (артборд 1024 × 1024), доли кадра 941 × 1672.
  ///
  /// Размер — по камере (`RoomCamera`): середина ванны по глубине — на
  /// линии пола ≈0.698 (перед ванны 0.725, задняя стена 0.675), там всё в
  /// (0.698 − 0.44) / (0.87 − 0.44) = 0.60 от стоящего на коврике; стоящий —
  /// артборд в 836 px кадра, в ванне ≈502 → 512 px, масштаб 0.50 (кухня —
  /// 0.625: там стол ближе). Середина — середина ванны (x 487), смеситель за
  /// мишкой. Капюшон — y ≈610, в 75 px под нижней полкой; подбородок —
  /// ≈863, ниже — пена.
  static const double tubLeft = 231 / 941;
  static const double tubTop = 590 / 1672;
  static const double tubSide = 512 / 941;

  /// Передний борт ванны с пеной — доли кадра (печатает
  /// `tool/rooms/cut_bath_v2.py`).
  static const Rect tubFront = Rect.fromLTWH(
    0.212540,
    0.490431,
    0.616366,
    0.206938,
  );

  static const String tubFrontAsset = 'assets/rooms/bath/tub_front.png';

  /// Лапки на бортике (мальчик): кадр подъёма лапок `paw_up_both`, где обе
  /// руки на 30° (поза P30 лестницы, `docs/paws/plan.md`) — рукав, отворот
  /// и угол кофты на ней свои.
  static const double armsRest = 0.172;

  /// «Трёт лапками капюшон» — отрезок того же клипа: лапки от бортика
  /// поднимаются к капюшону (до 104°), три взмаха кистью 2,5 Гц, обратно
  /// до 30° (2,45 с — тот же угол на опускании).
  /// ⚠ заменить на позу «лапка у капюшона» из дорожки лапок мальчика: в
  /// риге такой позы пока нет, это временный жест из утверждённого подъёма
  /// лапок (плитки 46–49).
  static const double rubTo = 2.45;
  static const String armsClip = 'paw_up_both';

  /// Отряхивание на коврике — дрожь из петли «грязнули» (`mood_dirty`):
  /// у мальчика — секунды 5,8–7,2 (таз ±3,5 px 6 раз в секунду, уши и
  /// капюшон хлопают, лицо морщится), у девочки — 6,1–8,2 (плечики вверх-
  /// вниз и наклон головы, без дрожи).
  static const BearLoopWindow boyShake = BearLoopWindow(
    'mood_dirty',
    from: 5.8,
    to: 7.2,
  );
  static const BearLoopWindow girlShake = BearLoopWindow(
    'mood_dirty',
    from: 6.1,
    to: 8.2,
  );

  /// Переходы под паром, с: мишка тает и проявляется.
  static const double vanishTime = 0.35;
  static const double appearTime = 0.4;

  /// Пауза в ванне после «встряхнулся», с.
  static const double settleTime = 0.1;

  /// Страховка шагов, которые ждут конца клипа, с (клипы: «Смех» 4,0–4,2,
  /// «Встряхнулся» 1,4–2,0, дрожь 1,4–2,1).
  static const double giggleLimit = 6.0;
  static const double shakeLimit = 3.5;

  /// Заранее раскодировать передний слой — иначе мишек в ванне на долю
  /// секунды оказался бы без пены перед грудью.
  static Future<void> warmUp(BuildContext context) =>
      precacheImage(const AssetImage(tubFrontAsset), context);

  @override
  State<BathScene> createState() => _BathSceneState();
}

class _BathSceneState extends State<BathScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  BathStep _step = BathStep.stand;

  /// Сколько идёт текущий шаг, с.
  double _stepT = 0;

  /// Мишка в ванне (коробка, посадка, передний слой).
  bool _inTub = false;

  /// Мишка доиграл — шаг, который этого ждал, идёт дальше. Обрабатывается
  /// в тике сцены, а не в самом обратном вызове: он приходит из кадра рига.
  bool _done = false;

  /// Слой рук и окно петли — новые значения запускают их у мишка.
  BearArmPose? _arms;
  BearLoopWindow? _window;
  int _serial = 0;

  /// Девочка ли купается — решается в начале купания.
  bool _girl = false;

  /// Сколько мишка виден (0…1) — переходы под паром.
  final ValueNotifier<double> _bearOpacity = ValueNotifier(1);

  /// Пар, пузыри, брызги — перерисовка каждый кадр без пересборки сцены.
  final _BathFx _fx = _BathFx();

  bool get _busy => _step != BathStep.stand;

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(BathScene old) {
    super.didUpdateWidget(old);
    if (widget.run != old.run && !_busy) _start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _bearOpacity.dispose();
    _fx.dispose();
    super.dispose();
  }

  void _start() {
    _girl = widget.cue.heroOr(widget.skin) == BearSkin.girl;
    _go(BathStep.vanish);
    _fx.steam(_standBox, source: true);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _go(BathStep step) {
    _step = step;
    _stepT = 0;
    _done = false;
    _lastBeat = -1;
    _lastBubble = 0;
    widget.onStep?.call(step);
  }

  void _bearDone() {
    if (_busy) {
      _done = true;
    } else {
      widget.onDone?.call();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      0.1,
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
    );
    _last = elapsed;
    _stepT += dt;
    _advance();
    _fx.step(dt, _particlesOn);
    _bearOpacity.value = _opacity();
    if (!_busy && _fx.idle) _ticker.stop();
  }

  bool get _particlesOn => !_still;

  /// Шаги купания: переходы — по времени, остальное — по концу клипа.
  void _advance() {
    final frame = _frameRect;
    switch (_step) {
      case BathStep.stand:
        break;
      case BathStep.vanish:
        if (_stepT >= BathScene.vanishTime) {
          setState(() {
            _inTub = true;
            _arms = _girl
                ? null
                : BearArmPose(
                    BathScene.armsClip,
                    at: BathScene.armsRest,
                    serial: ++_serial,
                  );
          });
          _fx.steam(_tubBox, source: false);
          _fx.foam = Rect.fromLTRB(
            frame.left + frame.width * 280 / 941,
            frame.top + frame.height * 845 / 1672,
            frame.left + frame.width * 700 / 941,
            frame.top + frame.height * 885 / 1672,
          );
          widget.onSoaked?.call();
          _go(BathStep.tubIn);
          // хихикать начинает, пока проявляется: первые 0,3 с «Смеха» —
          // мягкий переход от покоя к улыбке
          widget.cue.show(BearFace.laugh);
        }
      case BathStep.tubIn:
        if (_stepT >= BathScene.appearTime) {
          _go(BathStep.giggle);
          if (!_girl) {
            setState(
              () => _arms = BearArmPose(
                BathScene.armsClip,
                at: BathScene.armsRest,
                to: BathScene.rubTo,
                serial: ++_serial,
              ),
            );
          }
        }
      case BathStep.giggle:
        _giggleFx();
        if (_done || _stepT >= BathScene.giggleLimit) {
          _go(BathStep.shake);
          widget.cue.show(BearFace.bonusShake);
        }
      case BathStep.shake:
        _shakeFx();
        if (_done) {
          // доиграл — короткая пауза, потом пар
          _done = false;
          _stepT = math.max(_stepT, BathScene.shakeLimit - BathScene.settleTime);
        }
        if (_stepT >= BathScene.shakeLimit) {
          _go(BathStep.tubOut);
          _fx.steam(_tubBox, source: true);
        }
      case BathStep.tubOut:
        if (_stepT >= BathScene.vanishTime) {
          setState(() {
            _inTub = false;
            _arms = null;
          });
          _fx.foam = null;
          _fx.steam(_standBox, source: false);
          _go(BathStep.rugIn);
        }
      case BathStep.rugIn:
        if (_stepT >= BathScene.appearTime) {
          _go(BathStep.rugShake);
          final shake = _girl ? BathScene.girlShake : BathScene.boyShake;
          setState(
            () => _window = BearLoopWindow(
              shake.loop,
              from: shake.from,
              to: shake.to,
              edge: shake.edge,
              serial: ++_serial,
            ),
          );
        }
      case BathStep.rugShake:
        _rugShakeFx();
        if (_done || _stepT >= BathScene.shakeLimit) {
          _go(BathStep.stand);
          setState(() {
            _arms = null;
            _window = null;
          });
          widget.onWashed?.call();
        }
    }
  }

  /// Видимость мишка по шагу: тает за [BathScene.vanishTime], проявляется
  /// за 0,3 с; плавные кривые, без скачков.
  double _opacity() {
    switch (_step) {
      case BathStep.vanish:
      case BathStep.tubOut:
        final u = ((_stepT - 0.05) / (BathScene.vanishTime - 0.05)).clamp(
          0.0,
          1.0,
        );
        return 1 - Curves.easeInOut.transform(u);
      case BathStep.tubIn:
      case BathStep.rugIn:
        return Curves.easeInOut.transform((_stepT / 0.3).clamp(0.0, 1.0));
      default:
        return 1;
    }
  }

  // --- Частицы по ходу клипов ----------------------------------------------
  // Места — точки артборда мишка (1024 × 1024) в его нынешней коробке:
  // лапки у капюшона на подъёме (≈100°), уши, бока капюшона, силуэт.

  double _lastBubble = 0;
  int _lastBeat = -1;

  void _giggleFx() {
    final t = _stepT;
    // пузыри из пены — три в секунду, пока трёт, — втрое чаще
    final rubbing = !_girl && t > 0.5 && t < 2.0;
    final every = rubbing ? 1 / 9 : 1 / 3;
    if (t - _lastBubble >= every || t < _lastBubble) {
      _lastBubble = t;
      _fx.bubble(
        from: rubbing
            ? _art(_fx.random.nextBool() ? const Offset(240, 400) : const Offset(784, 400))
            : null,
      );
    }
    if (!_girl) {
      // взмахи кистью: клип 0,85–2,05 с, 2,5 Гц — брызги на каждый полувзмах
      final clipT = BathScene.armsRest + t;
      final beat = ((clipT - 0.85) * 5).floor();
      if (clipT > 0.85 && clipT < 2.05 && beat != _lastBeat) {
        _lastBeat = beat;
        _fx.splash(_art(const Offset(240, 395)), count: 4, side: -1);
        _fx.splash(_art(const Offset(784, 395)), count: 4, side: 1);
      }
    } else {
      // девочка хихикает: на каждое «ха» — брызги из пены у плеч («Смех»
      // начался на [BathScene.appearTime] раньше этого шага)
      final laughT = t + BathScene.appearTime;
      final beat = ((laughT - 1.1) / 0.4).floor();
      if (laughT > 1.1 && laughT < 3.2 && beat != _lastBeat) {
        _lastBeat = beat;
        _fx.splash(_art(const Offset(330, 640)), count: 3, side: -1);
        _fx.splash(_art(const Offset(694, 640)), count: 3, side: 1);
      }
    }
  }

  void _shakeFx() {
    final t = _stepT;
    // «Встряхнулся»: голова качается с 0,25 с, уши хлопают с 0,37 с
    final beat = ((t - 0.3) / 0.1).floor();
    if (t > 0.3 && t < (_girl ? 1.4 : 0.9) && beat != _lastBeat) {
      _lastBeat = beat;
      final left = beat.isEven;
      _fx.splash(
        _art(left ? const Offset(330, 230) : const Offset(694, 230)),
        count: 3,
        side: left ? -1 : 1,
      );
      _fx.splash(
        _art(left ? const Offset(285, 420) : const Offset(740, 420)),
        count: 2,
        side: left ? -1 : 1,
      );
    }
    if (t - _lastBubble >= 0.4 || t < _lastBubble) {
      _lastBubble = t;
      _fx.bubble();
    }
  }

  void _rugShakeFx() {
    final t = _stepT;
    final beat = ((t - 0.2) / 0.09).floor();
    if (t > 0.2 && t < (_girl ? 1.9 : 1.25) && beat != _lastBeat) {
      _lastBeat = beat;
      // капли со всего силуэта: голова и тело — по кругу
      final r = _fx.random;
      final head = r.nextDouble() < 0.5;
      final a = r.nextDouble() * 2 * math.pi;
      final p = head
          ? Offset(512 + 250 * math.cos(a), 300 + 240 * math.sin(a))
          : Offset(512 + 200 * math.cos(a), 700 + 220 * math.sin(a));
      _fx.splash(_art(p), count: 3, side: p.dx < 512 ? -1 : 1);
    }
  }

  // --- Места ---------------------------------------------------------------

  Rect get _frameRect => widget.frame.rect;

  /// Коробка стоящего мишка — как в игровой: стоит на линии пола кадра.
  Rect get _standBox {
    final f = widget.frame;
    return Rect.fromLTWH(
      f.bearCenterX - f.bearHeight * 0.6,
      f.bearTop,
      f.bearHeight * 1.2,
      f.bearHeight,
    );
  }

  /// Коробка мишка в ванне.
  Rect get _tubBox {
    final f = _frameRect;
    final side = BathScene.tubSide * f.width;
    return Rect.fromLTWH(
      f.left + BathScene.tubLeft * f.width,
      f.top + BathScene.tubTop * f.height,
      side,
      side,
    );
  }

  Rect get _box => _inTub ? _tubBox : _standBox;

  /// Точка артборда мишка на сцене: артборд вписан в коробку по меньшей
  /// стороне и прижат к низу (`Fit.contain`, `Alignment.bottomCenter`).
  Offset _art(Offset p) {
    final box = _box;
    final s = math.min(box.width, box.height) / 1024;
    return Offset(
      box.left + (box.width - 1024 * s) / 2 + p.dx * s,
      box.bottom - 1024 * s + p.dy * s,
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frameRect;
    _fx.unit = frame.width / 941;
    final front = BathScene.tubFront;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: _box,
          child: IgnorePointer(
            ignoring: _busy,
            child: ValueListenableBuilder<double>(
              valueListenable: _bearOpacity,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: RiveBearTrial(
                cue: widget.cue,
                trait: widget.trait,
                // в ванне и пока отряхивается — радость; потом настоящее
                mood: _busy ? BearMood.happy : widget.mood,
                skin: widget.skin,
                seated: _inTub,
                tuckArms: false,
                arms: _arms,
                loopWindow: _window,
                onTap: widget.onTap,
                onDone: _bearDone,
              ),
            ),
          ),
        ),
        if (_inTub)
          Positioned(
            left: frame.left + front.left * frame.width,
            top: frame.top + front.top * frame.height,
            width: front.width * frame.width,
            height: front.height * frame.height,
            child: IgnorePointer(
              child: Image.asset(
                BathScene.tubFrontAsset,
                fit: BoxFit.fill,
                gaplessPlayback: true,
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _BathFxPainter(_fx)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Пузырь мыльной пены: всплывает, покачиваясь, и тает.
class _Bubble {
  _Bubble(this.p, this.v, this.r, this.life, this.phase);

  Offset p;
  Offset v;
  final double r;
  final double life;
  final double phase;
  double age = 0;
}

/// Капля: летит дугой и падает.
class _Drop {
  _Drop(this.p, this.v, this.r, this.life);

  Offset p;
  Offset v;
  final double r;
  final double life;
  double age = 0;
}

/// Клуб пара: проявляется, держится и тает.
///
/// Там, откуда мишка уходит, пар нарастает, пока он тает, и расходится
/// после переезда; там, где он появляется, — вспыхивает быстрее и
/// расходится, пока мишка проявляется. Оба облака видны вместе на стыке —
/// скачка нет.
class _Puff {
  _Puff(this.c, this.r, {required this.up, required this.hold, required this.down});

  final Offset c;
  final double r;
  final double up;
  final double hold;
  final double down;
  double age = 0;

  double get life => up + hold + down;

  /// Сила 0…1 и рост радиуса.
  (double, double) get look {
    if (age < up) {
      final u = Curves.easeOut.transform(age / up);
      return (u, 0.6 + 0.4 * u);
    }
    if (age < up + hold) return (1, 1);
    final u = ((age - up - hold) / down).clamp(0.0, 1.0);
    return (1 - Curves.easeIn.transform(u), 1 + 0.25 * u);
  }
}

/// Пар, пузыри и брызги ванной — одна модель, один тик сцены, без размытия
/// и тяжёлых эффектов: круги с радиальными градиентами. Не больше
/// [maxBubbles] пузырей и [maxDrops] капель.
class _BathFx extends ChangeNotifier {
  static const int maxBubbles = 40;
  static const int maxDrops = 60;

  final math.Random random = math.Random();

  /// px сцены на px кадра 941 × 1672.
  double unit = 1;

  /// Поверхность пены, откуда всплывают пузыри; `null` — мишек не в ванне.
  Rect? foam;

  final List<_Bubble> _bubbles = [];
  final List<_Drop> _drops = [];
  final List<_Puff> _puffs = [];

  bool get idle => _bubbles.isEmpty && _drops.isEmpty && _puffs.isEmpty;

  /// Клубы пара вокруг коробки мишка: [source] — он отсюда уходит (пар
  /// нарастает 0,3 с, держится, пока он тает, расходится 0,35 с), иначе —
  /// он здесь появляется (вспышка 0,12 с, расход 0,5 с).
  void steam(Rect box, {required bool source}) {
    // артборд — квадрат по меньшей стороне коробки, прижат к низу; облако —
    // вокруг тела (у стоящего — на середине роста, в ванне — у лица)
    final size = math.min(box.width, box.height);
    final c = Offset(box.center.dx, box.bottom - size * 0.55);
    final w = size * 0.22;
    final h = size * 0.30;
    final (up, hold, down) = source ? (0.3, 0.08, 0.35) : (0.12, 0.05, 0.5);
    for (var i = 0; i < 9; i++) {
      final a = i / 9 * 2 * math.pi + random.nextDouble() * 0.5;
      final k = 0.45 + random.nextDouble() * 0.55;
      _puffs.add(
        _Puff(
          c + Offset(math.cos(a) * w * k, math.sin(a) * h * k),
          size * (0.13 + random.nextDouble() * 0.07),
          up: up,
          hold: hold,
          down: down,
        ),
      );
    }
    _puffs.add(_Puff(c, size * 0.24, up: up, hold: hold, down: down));
  }

  /// Пузырь из пены (или из точки [from] — у лапок).
  void bubble({Offset? from}) {
    final area = foam;
    if (area == null && from == null) return;
    if (_bubbles.length >= maxBubbles) return;
    final p =
        from ??
        Offset(
          area!.left + random.nextDouble() * area.width,
          area.top + random.nextDouble() * area.height,
        );
    _bubbles.add(
      _Bubble(
        p,
        Offset(
          (random.nextDouble() - 0.5) * 20 * unit,
          -(32 + random.nextDouble() * 34) * unit,
        ),
        (5 + random.nextDouble() * 9) * unit,
        2.2 + random.nextDouble() * 1.6,
        random.nextDouble() * 2 * math.pi,
      ),
    );
  }

  /// Брызги из точки [at]: [count] капель в сторону [side] (−1 — влево).
  void splash(Offset at, {int count = 3, double side = 0}) {
    for (var i = 0; i < count && _drops.length < maxDrops; i++) {
      final dir = side == 0 ? (random.nextBool() ? 1.0 : -1.0) : side;
      _drops.add(
        _Drop(
          at,
          Offset(
            dir * (90 + random.nextDouble() * 170) * unit,
            -(150 + random.nextDouble() * 220) * unit,
          ),
          (2.2 + random.nextDouble() * 2.6) * unit,
          0.55 + random.nextDouble() * 0.35,
        ),
      );
    }
  }

  /// Кадр вперёд; [on] = false («убрать анимацию») — частиц нет.
  void step(double dt, bool on) {
    if (!on) {
      if (!idle) {
        _bubbles.clear();
        _drops.clear();
        _puffs.clear();
        notifyListeners();
      }
      return;
    }
    if (idle) return;
    for (final b in _bubbles) {
      b.age += dt;
      final sway = math.sin(b.phase + b.age * 3.1) * 14 * unit;
      b.p += Offset(b.v.dx * dt + sway * dt, b.v.dy * dt);
    }
    _bubbles.removeWhere((b) => b.age >= b.life);
    for (final d in _drops) {
      d.age += dt;
      d.v += Offset(0, 900 * unit * dt);
      d.p += d.v * dt;
    }
    _drops.removeWhere((d) => d.age >= d.life);
    for (final p in _puffs) {
      p.age += dt;
    }
    _puffs.removeWhere((p) => p.age >= p.life);
    notifyListeners();
  }

  void paint(Canvas canvas) {
    for (final b in _bubbles) {
      _paintBubble(canvas, b);
    }
    for (final d in _drops) {
      _paintDrop(canvas, d);
    }
    for (final p in _puffs) {
      _paintPuff(canvas, p);
    }
  }

  void _paintBubble(Canvas canvas, _Bubble b) {
    // появляется за 0,25 с, тает последние 0,6 с
    final grow = (b.age / 0.25).clamp(0.0, 1.0);
    final a = grow * ((b.life - b.age) / 0.6).clamp(0.0, 1.0);
    if (a <= 0) return;
    final r = b.r * (0.7 + 0.3 * grow);
    canvas.drawCircle(
      b.p,
      r,
      Paint()
        ..shader = ui.Gradient.radial(b.p, r, [
          Color.fromRGBO(255, 255, 255, 0.05 * a),
          Color.fromRGBO(225, 240, 255, 0.18 * a),
          Color.fromRGBO(255, 255, 255, 0.75 * a),
        ], const [0.0, 0.78, 1.0]),
    );
    canvas.drawCircle(
      b.p + Offset(-r * 0.35, -r * 0.38),
      r * 0.22,
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.85 * a),
    );
  }

  void _paintDrop(Canvas canvas, _Drop d) {
    final a = ((d.life - d.age) / 0.2).clamp(0.0, 1.0);
    if (a <= 0) return;
    canvas
      ..save()
      ..translate(d.p.dx, d.p.dy)
      ..rotate(math.atan2(d.v.dy, d.v.dx));
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: d.r * 2.6, height: d.r * 1.7),
      Paint()..color = Color.fromRGBO(170, 210, 245, 0.85 * a),
    );
    canvas.drawCircle(
      Offset(d.r * 0.3, -d.r * 0.25),
      d.r * 0.35,
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.9 * a),
    );
    canvas.restore();
  }

  void _paintPuff(Canvas canvas, _Puff p) {
    final (a, grow) = p.look;
    if (a <= 0) return;
    final r = p.r * grow;
    canvas.drawCircle(
      p.c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(p.c, r, [
          Color.fromRGBO(255, 255, 255, 0.62 * a),
          Color.fromRGBO(248, 252, 255, 0.32 * a),
          const Color.fromRGBO(255, 255, 255, 0),
        ], const [0.0, 0.55, 1.0]),
    );
  }
}

/// Рисует [_BathFx]; перерисовка — по её тику, без пересборки сцены.
class _BathFxPainter extends CustomPainter {
  _BathFxPainter(this.fx) : super(repaint: fx);

  final _BathFx fx;

  @override
  void paint(Canvas canvas, Size size) => fx.paint(canvas);

  @override
  bool shouldRepaint(_BathFxPainter old) => old.fx != fx;
}
