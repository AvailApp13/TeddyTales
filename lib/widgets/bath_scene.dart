import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import 'bath_fx.dart';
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

  /// Отряхивается всем телом, «как собачка»: зажмурился, уши и капюшон
  /// хлопают, капли во все стороны.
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

  /// Сколько купаний дошло до конца ([finish]) — по нему главный экран
  /// раскрывает ряд колец: видно, как выросла «Гигиена».
  int washes = 0;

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
    washes++;
    return true;
  }

  /// Купание оборвали (ушли из ванной, уснул, сцену сняли): `true` —
  /// засчитать, мишка уже сидел в ванне. Повторный вызов — `false`.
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
/// головой (уши хлопают) и улыбается среди пузырей. Снова пар — мишка на
/// коврике и отряхивается всем телом, «как собачка» (заказчик 01.12:
/// «трясётся всем телом сильно, зажмурившись, уши и капюшон хлопают, капли
/// во все стороны»). Тогда — [onWashed]: гигиена и монеты по серверной
/// механике (`BearController.washBear`, `record_care('wash')`).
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
/// `idle_bonus_5` (в ванне — головой, на коврике — он же: зажмурился, уши
/// и капюшон хлопают, улыбка остаётся), подъём лапок `paw_up_both`
/// ([BearArmPose]). «Всем телом» на коврике добавляет сама сцена: коробка
/// мишка быстро качается вокруг стоп ([swayAt]) — так же, как эмоции
/// наклоняют и растягивают корпус (`RiveBearTrial._bodyTransform`); риг не
/// трогается, у мальчика и у девочки одинаково.
///
/// Девочка — та же сцена: её риг, её клипы, её петли. ⚠ У девочки лапок
/// пока нет (дорожка «лапки девочки», `docs/paws/plan.md`, разд. 10) — в
/// ванне без жеста лапками, только мимика, пузыри и брызги; руки в покое
/// уходят под пену. Когда лапки появятся, тот же [BearArmPose] заработает у
/// неё сам.
///
/// Слои снизу вверх: мишка → передний борт с пеной (только пока мишка в
/// ванне; переключается под паром) → пузыри и брызги → пар. Касаний не
/// ловит ничего, кроме стоящего мишка, — и тот только когда купания нет.
/// Пузыри всплывают по бокам от головы и на мордочку не заходят
/// ([foamBands], [faceZone]).
///
/// Сцену сняли посреди купания (ушли из комнаты любым путём, уснул,
/// обустройство) — [onAbort]: главный экран засчитывает купание, если
/// мишка уже сидел в ванне.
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
    this.onAbort,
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

  /// Сцену сняли, пока купание шло. Приходит после кадра, в котором её
  /// сняли: в самом `dispose` дерево перестраивается, и звать оттуда
  /// главный экран нельзя.
  final VoidCallback? onAbort;

  /// Тап по стоящему мишке — сверх его собственной реакции на касание.
  /// ⚠ ждёт согласования: главный экран его пока не задаёт — «Любовь» и
  /// монеты за касание в ванной не идут (как до 01.12, проверка 17.11).
  final VoidCallback? onTap;

  /// Мишка доиграл, пока купания нет ([RiveBearTrial.onDone], `BearLife`).
  final VoidCallback? onDone;

  /// Шаг сменился — для проверок.
  final ValueChanged<BathStep>? onStep;

  /// Коробка мишка в ванне (артборд 1024 × 1024), доли кадра 941 × 1672.
  /// ⚠ показать заказчику: в ванне мишка мельче, чем за столом на кухне
  /// (0.50 против 0.625 артборда на кадр) — так выходит по камере.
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
  /// ⚠ временный жест из утверждённого подъёма лапок (плитка 48 «Обе
  /// лапки»): настоящей позы «лапка у капюшона» в риге нет, новую позу
  /// заказчик 01.12 отложил.
  static const double rubTo = 2.45;
  static const String armsClip = 'paw_up_both';

  /// Отряхивание на коврике «как собачка» (заказчик 01.12): «Встряхнулся»
  /// рига (зажмурился, уши и капюшон хлопают) — и вся коробка мишка
  /// быстро качается вокруг стоп: наклон-сдвиг [rugSway] (на телефоне верх
  /// капюшона ходит на ±13 px, мордочка — на ±9–12 по замеру кадров, таз —
  /// на ±4, стопы стоят), [swayHz] раз в секунду, с [rugSwayFrom] по
  /// [rugSwayTo] секунду шага — нарастает за 0,14 с, с середины затухает
  /// (шаг между кадрами при 60 к/с — не больше 6 px). Дрожь из петли
  /// «грязнули» (`mood_dirty`), которая была тут до проверки 01.12, на
  /// экране телефона давала ±1,4 px, у девочки её нет вовсе, а лицо на это
  /// время делалось недовольным.
  static const double rugSway = 0.034;
  static const double swayHz = 6.5;
  static const double rugSwayFrom = 0.12;
  static const double rugSwayTo = 1.3;

  /// Встряхивание головой в ванне: «Встряхнулся» качает голову на ±3 px
  /// экрана — мелко; сцена докачивает коробку вокруг линии бортика
  /// ([tubPivot]: лапки на бортике стоят, тело под пеной не видно), верх
  /// капюшона — ещё на ±6 px.
  static const double tubSway = 0.04;
  static const double tubSwayFrom = 0.25;
  static const double tubSwayTo = 0.95;

  /// Вокруг чего качается коробка: стопы стоящего (как у позы корпуса на
  /// эмоцию, `RiveBearTrial`) и линия бортика ванны (y ≈ 650 артборда).
  static const Alignment rugPivot = Alignment(0, 0.92);
  static const Alignment tubPivot = Alignment(0, 0.27);

  /// Слой, который качает коробку мишка, — для проверок.
  static const Key swayKey = ValueKey('bath-bear-sway');

  /// Наклон-сдвиг коробки на секунде [t] качания от [from] до [to]:
  /// доля высоты, на которую верх уходит вбок. Нарастает за первые 12 %
  /// срока, с 45 % плавно затухает; вне срока — ноль.
  static double swayAt(
    double t, {
    required double from,
    required double to,
    required double amp,
  }) {
    if (t <= from || t >= to) return 0;
    final u = (t - from) / (to - from);
    final rise = Curves.easeOut.transform((u / 0.12).clamp(0.0, 1.0));
    final fall =
        1 - Curves.easeInOut.transform(((u - 0.45) / 0.55).clamp(0.0, 1.0));
    return amp * rise * fall * math.sin(2 * math.pi * swayHz * (t - from));
  }

  /// Откуда всплывают пузыри пены — две полосы по бокам от головы, px кадра
  /// 941 × 1672: гребень пены у бортика слева и справа. Над мордочкой
  /// ([faceZone]) пузырей нет (проверка 01.12: кольцо пузыря по 0,3–1 с
  /// лежало на глазу или на рту); пузырь уплывает только наружу.
  static const List<Rect> foamBands = [
    Rect.fromLTRB(268, 845, 372, 885),
    Rect.fromLTRB(602, 845, 706, 885),
  ];

  /// Капюшон и мордочка мишка в ванне, px кадра.
  static const Rect faceZone = Rect.fromLTRB(400, 600, 575, 870);

  /// Пузырь: наибольший радиус и наибольший увод к середине (покачивание),
  /// px кадра — полосы [foamBands] отстоят от [faceZone] дальше. Сами
  /// числа — у частиц ([BathFx]).
  static const double bubbleMaxR = BathFx.bubbleMaxR;
  static const double bubbleMaxSway = BathFx.bubbleMaxSway;

  /// Переходы под паром, с: мишка тает и проявляется.
  static const double vanishTime = 0.35;
  static const double appearTime = 0.4;

  /// После «встряхнулся» мишка ещё улыбается среди пузырей, с (заказчик
  /// 01.12: «трёт капюшон → трясёт головой → улыбается с пузырьками», в
  /// ванне ≈6,5 с). У девочки клипы длиннее — пауза короче: в ванне оба
  /// ≈6,6–6,7 с.
  static const double settleTime = 0.6;
  static const double girlSettleTime = 0.1;

  /// Страховка шагов, которые ждут конца клипа, с (клипы: «Смех» 4,0–4,2,
  /// «Встряхнулся» 1,4–2,0).
  static const double giggleLimit = 6.0;
  static const double shakeLimit = 3.5;

  /// Заранее раскодировать передний слой — иначе мишка в ванне на долю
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

  /// Слой рук — новое значение запускает его у мишка.
  BearArmPose? _arms;
  int _serial = 0;

  /// На какой секунде шага мишка доиграл «встряхнулся» в ванне — от неё
  /// считается пауза с улыбкой; `null` — ещё играет.
  double? _doneAt;

  /// Девочка ли купается — решается в начале купания.
  bool _girl = false;

  /// Сколько мишка виден (0…1) — переходы под паром.
  final ValueNotifier<double> _bearOpacity = ValueNotifier(1);

  /// Наклон-сдвиг коробки мишка — отряхивание ([BathScene.swayAt]).
  final ValueNotifier<double> _sway = ValueNotifier(0);
  late final Listenable _look = Listenable.merge([_bearOpacity, _sway]);

  /// Пар, пузыри, брызги — перерисовка каждый кадр без пересборки сцены.
  final BathFx _fx = BathFx();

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
    // Сцену сняли посреди купания — сказать главному экрану после кадра:
    // сейчас дерево перестраивается.
    final abort = widget.onAbort;
    if (_busy && abort != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => abort());
    }
    _ticker.dispose();
    _bearOpacity.dispose();
    _sway.dispose();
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
    _doneAt = null;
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
    _sway.value = _swayNow();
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
          _fx.foam = [
            for (final band in BathScene.foamBands)
              Rect.fromLTRB(
                frame.left + frame.width * band.left / 941,
                frame.top + frame.height * band.top / 1672,
                frame.left + frame.width * band.right / 941,
                frame.top + frame.height * band.bottom / 1672,
              ),
          ];
          _fx.centre =
              frame.left + frame.width * BathScene.faceZone.center.dx / 941;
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
        // доиграл — ещё улыбается среди пузырей, потом пар
        if (_done) _doneAt ??= _stepT;
        final doneAt = _doneAt;
        final settle = _girl ? BathScene.girlSettleTime : BathScene.settleTime;
        if (doneAt != null
            ? _stepT - doneAt >= settle
            : _stepT >= BathScene.shakeLimit) {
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
          // «как собачка»: зажмурился, уши и капюшон хлопают — клип рига;
          // всем телом — качание коробки ([_swayNow])
          widget.cue.show(BearFace.bonusShake);
        }
      case BathStep.rugShake:
        _rugShakeFx();
        if (_done || _stepT >= BathScene.shakeLimit) {
          _go(BathStep.stand);
          setState(() => _arms = null);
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

  /// Наклон-сдвиг коробки сейчас: в ванне докачивает «встряхнулся», на
  /// коврике — отряхивание всем телом. «Убрать анимацию» — без качания.
  double _swayNow() {
    if (_still) return 0;
    return switch (_step) {
      BathStep.shake => BathScene.swayAt(
        _stepT,
        from: BathScene.tubSwayFrom,
        to: BathScene.tubSwayTo,
        amp: BathScene.tubSway,
      ),
      BathStep.rugShake => BathScene.swayAt(
        _stepT,
        from: BathScene.rugSwayFrom,
        to: BathScene.rugSwayTo,
        amp: BathScene.rugSway,
      ),
      _ => 0,
    };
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
            ? _art(
                _fx.random.nextBool()
                    ? const Offset(240, 400)
                    : const Offset(784, 400),
              )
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
    // «Встряхнулся»: голова качается с 0,25 с, уши хлопают с 0,37 с —
    // капли с ушей и с боков капюшона на каждое качание
    final beat = ((t - 0.3) / 0.1).floor();
    if (t > 0.3 && t < (_girl ? 1.4 : 0.9) && beat != _lastBeat) {
      _lastBeat = beat;
      final left = beat.isEven;
      _fx.splash(
        _art(left ? const Offset(330, 230) : const Offset(694, 230)),
        count: 4,
        side: left ? -1 : 1,
      );
      _fx.splash(
        _art(left ? const Offset(285, 420) : const Offset(740, 420)),
        count: 3,
        side: left ? -1 : 1,
      );
    }
    // пока трясёт — пузыри редкие; доиграл и улыбается — чаще
    final every = _doneAt == null ? 0.4 : 0.15;
    if (t - _lastBubble >= every || t < _lastBubble) {
      _lastBubble = t;
      _fx.bubble();
    }
  }

  void _rugShakeFx() {
    final t = _stepT;
    // пока коробка качается — капли со всего силуэта в обе стороны
    final beat = ((t - BathScene.rugSwayFrom) / 0.07).floor();
    if (t > BathScene.rugSwayFrom &&
        t < BathScene.rugSwayTo - 0.15 &&
        beat != _lastBeat) {
      _lastBeat = beat;
      final r = _fx.random;
      for (final side in const [-1.0, 1.0]) {
        // точка на краю силуэта с этой стороны: голова или тело
        final head = r.nextDouble() < 0.5;
        final a = (r.nextDouble() - 0.5) * math.pi;
        final p = head
            ? Offset(512 + side * 250 * math.cos(a), 300 + 240 * math.sin(a))
            : Offset(512 + side * 200 * math.cos(a), 700 + 220 * math.sin(a));
        _fx.splash(_art(p), count: 3, side: side, wide: true);
      }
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
            child: ListenableBuilder(
              listenable: _look,
              builder: (context, child) => Opacity(
                opacity: _bearOpacity.value,
                child: Transform(
                  key: BathScene.swayKey,
                  alignment: _inTub ? BathScene.tubPivot : BathScene.rugPivot,
                  // сдвиг вбок пропорционально высоте над опорой
                  transform: Matrix4.identity()..setEntry(0, 1, _sway.value),
                  child: child,
                ),
              ),
              child: RiveBearTrial(
                cue: widget.cue,
                trait: widget.trait,
                // в ванне и пока отряхивается — радость; потом настоящее
                mood: _busy ? BearMood.happy : widget.mood,
                skin: widget.skin,
                seated: _inTub,
                tuckArms: false,
                arms: _arms,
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
              child: CustomPaint(painter: BathFxPainter(_fx)),
            ),
          ),
        ),
      ],
    );
  }
}
