import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bear/baby_idle.dart';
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
/// 4. пьёт [drinkTime]: соска закрывает рот (второго рта нет), малыш мерно
///    «посасывает» ([suckRate] глотков в секунду): на каждом глотке лапки
///    подают бутылочку ко рту ([suckDepth]) и покачивают донышком вверх
///    ([suckSwing]), голова чуть тянется к соске ([suckNod]); бутылочка
///    понемногу задирается выше ([drinkTilt]), как пустеет; глаза довольно
///    прикрыты — сонный покой рига (опускается только верхнее веко). Клип
///    «Жуёт» здесь не ставим: он открывает глаза поверх сонного покоя
///    (проверено по кадрам 01.12). Пока бутылочка в лапках, голова своих
///    движений не начинает и касаний не ловит
///    ([RiveBearTrial.holdStill]) — рот остаётся у соски;
/// 5. опускает к столу ([bottleLower], 400 мс), лапки уходят за кромку
///    ([bottleRelease]), бутылочка тает ([bottleFade], 300 мс) — в момент,
///    когда бутылочка пошла от рта, [onBottleAway] (малыш допил: «Еда» и
///    пузырь «+N» в кружок «Еда»);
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
    this.onAte,
    this.onDone,
    this.probe = '',
    this.skin = BearSkin.boy,
    this.random,
  });

  /// Чей малыш (заказчик 12.12: малышка девочки, «Вариант №1»): голова
  /// рига, тело ([BabyBody.sitAssetOf]) и лапки с бутылочкой
  /// ([pawLeftOf], [pawRightOf]); бутылочка и все места — общие.
  final BearSkin skin;

  /// Чем выбирать способ поесть ([_KitchenBabyState._eat]); `null` — общий
  /// выбор приложения (`cue.variety.eat`, КП 4.7). Тесты дают свой.
  final math.Random? random;

  /// Малыш доиграл не еду и не бутылочку ([RiveBearTrial.onDone]) —
  /// пробуждение за столом: по нему `BearLife` ведёт его шаг за шагом
  /// (`BearLife.wakeSequence`).
  final VoidCallback? onDone;

  /// Малыш стадии 2 доел блюдо ([meal]) — дожевал: стол подаёт следующее
  /// (тест 06.12, U-55), как у «ребёнка» ([KitchenBear.onAte]).
  final VoidCallback? onAte;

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

  /// Кормление кончилось: малыш доиграл реакцию. Приходит и тогда, когда
  /// малыш ушёл со сцены посреди кормления (сменилась комната или вид), —
  /// чтобы кнопка «Бутылочка» не осталась занятой.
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
  // (без соски); соску, кольцо и молоко дорисовывает
  // `tool/rooms/paint_baby_bottle.py` (02.12) — ⚠ ждёт согласования вида.

  static const String _dir = 'assets/rooms/kitchen';
  static const String bottleAsset = '$_dir/bottle.webp';
  static const String pawLeftAsset = '$_dir/bottle_paw_l.webp';
  static const String pawRightAsset = '$_dir/bottle_paw_r.webp';

  /// Лапки малышки девочки — её собственные, из её листа (вариант №1,
  /// «бутылочка у рта»; `tool/cut_girl_baby.py`), в той же рамке и том же
  /// наклоне: держат ту же бутылочку.
  static const String pawLeftGirlAsset = '$_dir/bottle_paw_l_girl.webp';
  static const String pawRightGirlAsset = '$_dir/bottle_paw_r_girl.webp';
  static const List<String> assets = [
    bottleAsset,
    pawLeftAsset,
    pawRightAsset,
    pawLeftGirlAsset,
    pawRightGirlAsset,
  ];

  /// Лапка слева (за бутылочкой) героя [skin].
  static String pawLeftOf(BearSkin skin) =>
      skin == BearSkin.girl ? pawLeftGirlAsset : pawLeftAsset;

  /// Лапка справа (перед бутылочкой) героя [skin].
  static String pawRightOf(BearSkin skin) =>
      skin == BearSkin.girl ? pawRightGirlAsset : pawRightAsset;

  static const Rect bottleBox = Rect.fromLTRB(-230, -90, 230, 380);

  /// Рот рига в покое — артборд (вершина «домика»; уголки — на 15 ед.
  /// ниже): к нему встаёт соска. Голова живая — соска идёт за ртом
  /// ([RiveBearTrial.mouthSpot]): на сколько рот ушёл от покоя, на столько
  /// же сдвигается бутылочка с лапками.
  static const Offset mouth = Offset(513, 502);

  /// Где верх крышки относительно середины шарика соски, ед. вдоль
  /// бутылочки (минус — крышка ниже шарика). С 02.12 у бутылочки нарисована
  /// соска (`tool/rooms/paint_baby_bottle.py`: заглушка листа B читалась
  /// стаканом); середина её шарика (≈17 × 15 ед.) — в 31 ед. от верха
  /// крышки по оси бутылочки (замер по картинке 14.12). Шарик встаёт в
  /// середину «о» сосущего рта ([mouthO]) и при наклоне бутылочки остаётся
  /// в ней. До 14.12 было −27 к вершине «домика»: шарик закрывал рот
  /// целиком, «о» под ним не было видно (п. 21 списка 12.12).
  static const double nippleIn = -31;

  /// Середина «о» сосущего рта (клип `emo_suck`, ≈27 × 27 ед.) от вершины
  /// «домика» [mouth]: «о» растёт из неё вниз. Сюда встаёт шарик соски —
  /// вокруг виден тёмный ободок рта (макет
  /// `docs/plan-2026-12-12/21-4-mock-drink.jpg`, заказчик 14.12: «Да, так
  /// — старт»).
  static const Offset mouthO = Offset(0, 14);

  /// За сколько до того, как соска дошла до рта, рот раскрывается в «о»
  /// (клип `emo_suck` начинается с раскрытия): малыш открывает рот
  /// навстречу бутылочке, соска входит в открытый рот.
  static const Duration suckLead = Duration(milliseconds: 250);

  /// Наклон бутылочки на листе от вертикали (соска вверху справа) —
  /// стоя на столе она повёрнута назад на столько же.
  static const double sheetTilt = 22 * math.pi / 180;

  /// От соски до середины донышка и до середины бутылочки (ед., рамка
  /// листа без поворота).
  static const double bottleLength = 197;
  static const Offset bottleMiddle = Offset(-36, 95);

  /// Где стоит на столе: середина донышка — доли кадра (на скатерти у
  /// дальней кромки, перед грудью малыша левее рта — там, где донышко
  /// будет, пока малыш пьёт: подъём — наклон бутылочки соской ко рту).
  /// Правее рта (545 до проверки 01.12, 500 до 14.12) бутылочка стоит
  /// прямо, лапки повёрнуты с ней вокруг соски, и в начале подъёма правая
  /// лапка уходила за плечо на спинку стула: у девочки горб зелёного рукава
  /// читался вторым плечом (заказчик 14.12, п. 21 списка 12.12: «правая
  /// сторона, где плечо… когда двигается бутылочка к рту, некрасиво»), у
  /// мальчика мех выходил за капюшон. С 430 обе лапки обоих героев весь
  /// подъём и всё питьё внутри силуэта кофты (замер по картинкам тела), а
  /// соска в начале — в 36 px левее рта, как была в 34 px правее.
  static const Offset tableSpot = Offset(430 / 941, 1060 / 1672);

  /// Насколько бутылочка задирается, пока малыш пьёт (как пустеет). Больше
  /// нельзя: бутылочка с лапками поворачивается вокруг соски, и правая
  /// лапка уходит за кромку стола.
  static const double drinkTilt = 18 * math.pi / 180;

  /// Лапки спрятаны за кромкой стола — на столько ниже хвата (ед.).
  static const double pawHide = 150;

  static const Duration bottleAppear = Duration(milliseconds: 300);
  static const Duration bottleGrab = Duration(milliseconds: 200);
  static const Duration bottleLift = Duration(milliseconds: 600);
  static const Duration bottleLower = Duration(milliseconds: 400);
  static const Duration bottleFade = Duration(milliseconds: 300);

  /// За сколько лапки уходят за кромку, когда бутылочка опустилась
  /// (бутылочка в это время уже тает).
  static const Duration bottleRelease = Duration(milliseconds: 200);

  /// Подход целиком (появилась, взял, поднёс) и уход (опустил, растаяла).
  static const Duration bottleIn = Duration(milliseconds: 1100);
  static const Duration bottleOut = Duration(milliseconds: 700);

  /// С какого момента подхода глаза довольно прикрыты.
  static const Duration contentAfter = Duration(milliseconds: 800);

  /// Сколько пьёт.
  static const Duration drinkTime = Duration(milliseconds: 4500);

  /// Посасывание — столько глотков в секунду. На каждом глотке:
  /// - бутылочка подаётся ко рту на [suckDepth] ед. артборда и обратно —
  ///   больше нельзя: верх шарика соски дошёл бы до острого верха «о»;
  /// - донышко с лапками качается вверх на [suckSwing] вокруг соски (ход
  ///   донышка ≈ 10 ед.) — это и читается как «пьёт»;
  /// - голова тянется к соске — опускается на [suckNod] ед. и возвращается
  ///   (только вниз: капюшон сильнее заходит на кофту, шов не открывается).
  /// Вход и выход — мягко, за [suckEase].
  static const double suckRate = 1.6;
  static const double suckDepth = 5;
  static const double suckSwing = 3 * math.pi / 180;
  static const double suckNod = 3;
  static const Duration suckEase = Duration(milliseconds: 400);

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

  /// Где сейчас рот рига (кость `mouth`, артборд) — пишет сам риг каждый
  /// кадр: соска идёт за ртом, когда голова дышит, покачивается и
  /// оглядывается ([RiveBearTrial.mouthSpot]).
  final ValueNotifier<Offset> _mouthNow = ValueNotifier(
    RiveBearTrial.mouthRest,
  );

  // --- Блюда (стадия 2) — как у «ребёнка» ----------------------------------
  bool _eating = false;
  final List<BearFace> _next = [];

  /// Про это блюдо «доел» уже сказано.
  bool _ateSent = true;

  void _ate() {
    if (_ateSent) return;
    _ateSent = true;
    widget.onAte?.call();
  }

  // --- Бутылочка (стадия 1) -----------------------------------------------
  _Feed _feed = _Feed.none;

  /// Глаза довольно прикрыты: с подноса ко рту (0,8 с) до ухода бутылочки.
  bool _content = false;

  /// Подход: появилась, лапки взяли, поднесли — 0…1 за
  /// [KitchenBaby.bottleIn].
  late final AnimationController _in;

  /// Пьёт: 0…1 за [KitchenBaby.drinkTime].
  late final AnimationController _drink;

  /// Уход: опустил, лапки ушли, бутылочка растаяла — 0…1 за
  /// [KitchenBaby.bottleOut].
  late final AnimationController _out;

  @override
  void initState() {
    super.initState();
    assert(
      KitchenBaby.bottleIn ==
          KitchenBaby.bottleAppear +
              KitchenBaby.bottleGrab +
              KitchenBaby.bottleLift,
    );
    assert(
      KitchenBaby.bottleOut == KitchenBaby.bottleLower + KitchenBaby.bottleFade,
    );
    _in = AnimationController(vsync: this, duration: KitchenBaby.bottleIn)
      ..addStatusListener(_inStatus);
    _drink = AnimationController(vsync: this, duration: KitchenBaby.drinkTime)
      ..addStatusListener(_drinkStatus);
    _out = AnimationController(vsync: this, duration: KitchenBaby.bottleOut)
      ..addStatusListener(_outStatus);
  }

  bool get _busy => _eating || _feed != _Feed.none;

  /// Бутылочка в лапках (подход, питьё, уход): голова не отвлекается
  /// ([RiveBearTrial.holdStill]) — не начинает своих движений, сонная петля
  /// идёт без зевка — и не ловит касаний: «Потянулся», зевок или реакция на
  /// тап увели бы рот от соски (проверка 01.12: зевок сонной петли пришёлся
  /// на уход бутылочки). Тап уходит в слой «погладить» под сценой: «Любовь»
  /// и уход «погладить» засчитываются, как от касания мимо малыша, но
  /// реакции до конца кормления нет ([_busy] в [didUpdateWidget]).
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
      // касание игрока: ответ выбирает мишка (КП 4.7, [BearVariety.tapFace])
      widget.cue.tap();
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
    _ateSent = false;
    // Второй способ поесть, как у «ребёнка» (КП 4.7, заказчик 12.12): наугад
    // поровну — сразу «Жуёт» или сначала «Смакует» (у малыша играет — кадры
    // 12.12), потом «Жуёт»; один способ — не больше двух раз подряд.
    final savor =
        widget.random?.nextBool() ?? widget.cue.variety.eat.pickSecond();
    _next
      ..clear()
      ..addAll([
        if (savor) BearFace.chew,
        ...switch (mood) {
          KitchenMood.love => const [BearFace.tenderness],
          KitchenMood.surprise => const [BearFace.surprised, BearFace.treat],
          KitchenMood.happy => const [BearFace.treat],
        },
      ]);
    if (savor) {
      widget.cue.show(BearFace.lick);
    } else {
      _chew();
    }
    // «Смакует» 3 с + «Жуёт» 4,1 с + реакция — меньше запаса
    _after(const Duration(seconds: 20), () {
      _next.clear();
      _eating = false;
      _ate();
    });
  }

  /// «Жуёт» — тот же клип, что у «ребёнка»; дожевал — доел (U-55).
  void _chew() {
    widget.cue.show(BearFace.chew);
    _after(const Duration(milliseconds: KitchenBear.chewMs), _ate);
  }

  void _startBottle() {
    _cancelLater();
    _eating = false;
    _next.clear();
    setState(() => _feed = _Feed.coming);
    _in.forward(from: 0);
    _after(KitchenBaby.contentAfter, () {
      if (_feed == _Feed.coming || _feed == _Feed.drinking) {
        setState(() => _content = true);
      }
    });
    // рот раскрывается в «о» навстречу соске, на глотках губы подаются,
    // закрывается с уходом бутылочки (п. 21, 14.12)
    _after(KitchenBaby.bottleIn - KitchenBaby.suckLead, () {
      if (_feed == _Feed.coming) widget.cue.show(BearFace.suck);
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
    // довольный: реакция характера на угощение («Вкусно») или — вторым
    // вариантом — тихая №1 «Улыбка» (КП 4.7, 60/40; новорождённому — только
    // тихие ответы)
    setState(() => _feed = _Feed.reacting);
    widget.cue.show(
      widget.cue.variety.bottle.pickSecond() ? BearFace.love : BearFace.treat,
    );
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
    if (!_eating) {
      widget.onDone?.call();
      return;
    }
    if (_next.isEmpty) {
      _eating = false;
      return;
    }
    final face = _next.removeAt(0);
    if (face == BearFace.chew) {
      _chew();
    } else {
      widget.cue.show(face);
    }
  }

  @override
  void dispose() {
    _cancelLater();
    // малыш ушёл со сцены посреди кормления — кнопку «Бутылочка» отпустить
    if (_feed != _Feed.none) widget.onBottleDone?.call();
    _in.dispose();
    _drink.dispose();
    _out.dispose();
    _breath.dispose();
    _mouthNow.dispose();
    super.dispose();
  }

  /// Пока пьёт — глаза довольно прикрыты (сонный покой: опускается только
  /// верхнее веко). Иначе — настоящее настроение: новорождённый в обычном
  /// и радостном дремлет сам ([BabyIdle], КП 4.2, заказчик 12.12).
  BearMood get _mood => _content ? BearMood.sleepy : widget.mood;

  /// Свой покой по возрасту; за столом дыхание у всех 6 с (заказчик 11.10).
  BabyIdle get _baby =>
      widget.newborn ? BabyIdle.newbornTable : BabyIdle.sittingTable;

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
                            Image.asset(
                              BabyBody.sitAssetOf(widget.skin),
                              fit: BoxFit.fill,
                            ),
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
                // на каждом глотке голова чуть тянется к соске
                child: AnimatedBuilder(
                  animation: _drink,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, KitchenBaby.suckNod * _suck() * u),
                    child: child,
                  ),
                  child: ColorFiltered(
                    colorFilter: KitchenBear.warm,
                    child: RiveBearTrial(
                      cue: widget.cue,
                      trait: widget.trait,
                      mood: _mood,
                      baby: _baby,
                      skin: widget.skin,
                      keepSkin: true,
                      seated: true,
                      headOnly: true,
                      // руки рига не тянут углы капюшона (п. 5 списка 12.12)
                      armsAtRest: true,
                      holdStill: _holding,
                      breath: _breath,
                      mouthSpot: _mouthNow,
                      reachBottom: (tableY - origin.dy) / u,
                      onTap: widget.onTap,
                      onDone: _done,
                    ),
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

  /// Глоток сейчас, 0…1: 0 — между глотками, 1 — бутылочка подана ко рту;
  /// не пьёт — 0. В начале и в конце питья размах мягко растёт и спадает
  /// ([KitchenBaby.suckEase]).
  double _suck() {
    if (_feed != _Feed.drinking) return 0;
    final total = KitchenBaby.drinkTime.inMilliseconds / 1000;
    final secs = _drink.value * total;
    final ease = KitchenBaby.suckEase.inMilliseconds / 1000;
    final ramp = (math.min(secs, total - secs) / ease).clamp(0.0, 1.0);
    return ramp *
        (0.5 - 0.5 * math.cos(2 * math.pi * KitchenBaby.suckRate * secs));
  }

  /// Бутылочка с лапками сейчас: где соска (px кадра), поворот рамки
  /// листа, насколько лапки ниже хвата (px), прозрачность и масштаб
  /// бутылочки.
  ({Offset nipple, double angle, double pawDrop, double fade, double grow})
  _pose(double w, double h, double u, Offset origin) {
    // вдоль бутылочки к соске (от донышка вверх) при повороте рамки [angle]
    Offset axis(double angle) => Offset(
      math.sin(KitchenBaby.sheetTilt + angle),
      -math.cos(KitchenBaby.sheetTilt + angle),
    );
    // соска у рта — там, где он сейчас (голова дышит и оглядывается):
    // чуть глубже его вершины, вдоль бутылочки
    final mouth =
        KitchenBaby.mouth + (_mouthNow.value - RiveBearTrial.mouthRest);
    Offset atMouth(double angle) =>
        origin +
        (mouth + KitchenBaby.mouthO) * u +
        axis(angle) * (KitchenBaby.nippleIn * u);
    // стоит на столе: ось вертикальна, соска над донышком
    final atTable = Offset(
      KitchenBaby.tableSpot.dx * w,
      KitchenBaby.tableSpot.dy * h - KitchenBaby.bottleLength * u,
    );
    const upright = -KitchenBaby.sheetTilt;
    final hide = KitchenBaby.pawHide * u;
    double part(double t, double a, double b) =>
        ((t - a) / (b - a)).clamp(0.0, 1.0);
    double share(Duration part, Duration whole) =>
        part.inMicroseconds / whole.inMicroseconds;
    final appear = share(KitchenBaby.bottleAppear, KitchenBaby.bottleIn);
    final grab = share(
      KitchenBaby.bottleAppear + KitchenBaby.bottleGrab,
      KitchenBaby.bottleIn,
    );
    switch (_feed) {
      case _Feed.coming:
        final t = _in.value;
        final a = Curves.easeOutCubic.transform(part(t, 0, appear));
        final g = Curves.easeOutCubic.transform(part(t, appear, grab));
        final l = Curves.easeInOutCubic.transform(part(t, grab, 1));
        return (
          nipple: Offset.lerp(atTable, atMouth(0), l)!,
          angle: upright * (1 - l),
          pawDrop: hide * (1 - g),
          fade: a,
          grow: 0.9 + 0.1 * a,
        );
      case _Feed.drinking:
        final d = Curves.easeInOutSine.transform(_drink.value);
        // глоток: бутылочка подаётся ко рту, донышко качается вверх, рот
        // (и соска с ним) чуть опускается вместе с головой
        final suck = _suck();
        final angle = KitchenBaby.drinkTilt * d + KitchenBaby.suckSwing * suck;
        return (
          nipple:
              atMouth(angle) +
              Offset(0, KitchenBaby.suckNod * suck * u) +
              axis(angle) * (KitchenBaby.suckDepth * suck * u),
          angle: angle,
          pawDrop: 0,
          fade: 1,
          grow: 1,
        );
      case _Feed.going:
        final t = _out.value;
        final lower = share(KitchenBaby.bottleLower, KitchenBaby.bottleOut);
        final l = Curves.easeInOutCubic.transform(part(t, 0, lower));
        final g = Curves.easeInCubic.transform(
          part(
            t,
            lower,
            lower + share(KitchenBaby.bottleRelease, KitchenBaby.bottleOut),
          ),
        );
        final f = Curves.easeIn.transform(part(t, lower, 1));
        final from = KitchenBaby.drinkTilt * _drink.value.clamp(0.0, 1.0);
        return (
          nipple: Offset.lerp(atMouth(from), atTable, l)!,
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
          animation: Listenable.merge([_in, _drink, _out, _mouthNow]),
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
      layer(KitchenBaby.pawLeftOf(widget.skin), paw: true),
      layer(KitchenBaby.bottleAsset, paw: false),
      layer(KitchenBaby.pawRightOf(widget.skin), paw: true),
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
