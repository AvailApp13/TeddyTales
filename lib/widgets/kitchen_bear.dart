import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../audio/sounds.dart';
import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/room_kind.dart';
import 'bounded_layout_builder.dart';
import 'kitchen_scene.dart' show KitchenMeal, KitchenMood, KitchenScene;

/// Мишка на кухне — тот же анимированный Rive-мишка, что в игровой
/// (заказчик 27.09: «переноси мишку на кухню»), за столом — с телом
/// прежнего нарисованного мишка (заказчик 11.10: «возьми предыдущего
/// мишку, его одежду, сопоставь цвет и наложи на него… идеально ровный
/// вид, как был ранее. Расположение рук. Плечи поджаты»).
///
/// Голова в капюшоне — Rive-мишка, поставлен по замерам старого:
/// расстояние между глазами 70 px кадра кухни 941 × 1672 против 112 px
/// артборда → масштаб 0,625; артборд 1024 → 640 px, левый верхний угол —
/// (146, 611). Верх капюшона — y 636 (у старого 639), глаза — точно на
/// месте старых. Тело рига за столом спрятано
/// ([RiveBearTrial.headOnly]): его рукава, сплющенные до стола, давали
/// «крылышки» и заломы на кофте.
///
/// Тело — части прежнего мишка на их прежних местах
/// (`tool/cut_kitchen_seat.py`): кофта с рукавами и лапы на кромке стола,
/// цвет ткани и меха подогнан под нашего мишка. Капюшон лежит поверх
/// кофты. Кофта дышит вместе с мишкой — от кромки стола, по вдоху самой
/// кости рига ([RiveBearTrial.breath]); лапы лежат на столе.
///
/// События кухни — в клипы мишки:
/// - поел → одним из двух способов, наугад поровну (ТЗ аниматора 5.6,
///   `act_eat_s45_b`): сразу «Жуёт» — или сначала «Смакует», потом
///   «Жуёт»; дальше по настроению: любимое — «Любовь», приготовил сам —
///   «Удивление» и реакция характера на угощение, остальное — реакция
///   характера на угощение;
/// - «не то положили» → «Встряхнулся» (мотает головой);
/// - касание мимо мишки — как тап по нему (реакция на касание);
/// - сам мишка ловит палец, как в игровой: тап — реакция на касание,
///   ведут по голове — ласка, по животу над столом — щекотка (заказчик
///   27.09: «включи поглаживание на кухне»).
///
/// Пока жуёт — лапы по очереди похлопывают по столу: приподнимаются в
/// рукавах, под ними изнанка рукава (`seat_cuffs.webp`), не стул.
/// За столом мишка сидит: вертикальные подскоки корпуса гасятся
/// ([RiveBearTrial.seated]). Цвет головы чуть теплее и темнее — под свет
/// иллюстрации кухни (замер по шерсти и капюшону старого мишки).
class KitchenBear extends StatefulWidget {
  const KitchenBear({
    super.key,
    required this.cue,
    required this.mood,
    required this.trait,
    this.meal,
    this.pet = 0,
    this.refuse = 0,
    this.onTap,
    this.onAte,
    this.onDone,
    this.skin = BearSkin.boy,
    this.random,
  });

  /// Мишка доиграл не еду ([RiveBearTrial.onDone]) — пробуждение за
  /// столом («Разбудить и позвать завтракать»): по нему `BearLife` ведёт
  /// его шаг за шагом (`BearLife.wakeSequence`). Цепочку еды кухня ведёт
  /// сама и наружу её не отдаёт.
  final VoidCallback? onDone;

  /// Мишка доел — дожевал блюдо ([meal]). По нему стол подаёт следующее
  /// блюдо: раньше оно въезжало через 0,4 с, и мишка жевал уже перед ним
  /// (тест 06.12, U-55). Не доиграл (риг не загрузился) — всё равно
  /// приходит, по сроку еды.
  final VoidCallback? onAte;

  /// Сколько длится «Жуёт»: от его начала до «доел» ([onAte]).
  static const int chewMs = 4100;

  /// Чем выбирать способ поесть ([_KitchenBearState._eat]); `null` —
  /// общий выбор приложения (`cue.variety.eat`: поровну, не больше двух
  /// одинаковых подряд, КП 4.7). Тесты дают свой, чтобы выбор был
  /// предсказуем.
  final math.Random? random;

  /// Герой (КП 2.4). У девочки за столом — её кофточка, рукава и лапы из
  /// её слоёв (`tool/rive/girl_kitchen.py`, заказчик 14.10: «делай лапки
  /// девочки на столе»): руки тянутся к столу, лапы лежат на скатерти и
  /// похлопывают, как у мальчика.
  final BearSkin skin;

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;
  final KitchenMeal? meal;

  /// Счётчик касаний мимо мишки: вырос — реакция на касание.
  final int pet;

  /// Счётчик «не то положили»: вырос — мотает головой.
  final int refuse;

  /// Тап по самому мишке.
  final VoidCallback? onTap;

  /// Замеры в долях кадра кухни.
  static const double left = 146 / 941;
  static const double top = 611 / 1672;
  static const double side = 640 / 941;

  /// Поправка цвета под кухню: чуть теплее и темнее.
  static const ColorFilter warm = ColorFilter.matrix(<double>[
    0.98, 0, 0, 0, 0, //
    0, 0.955, 0, 0, 0, //
    0, 0, 0.935, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  /// Свет, который достаётся голове рига: в браузере Rive рисует мишку в
  /// своём холсте поверх страницы (`HtmlElementView` в `rive_native`),
  /// фильтры Flutter до него не доходят — голова там без [warm]; на телефоне
  /// (текстура) — с ним. Кофточка, лапки и рукава девочки — из её слоёв, того
  /// же цвета, что голова, и свет им тот же, иначе лапки выходили теплее
  /// мордочки (заказчик 15.10: «на кухне исправь так же», как в спальне).
  static ColorFilter? get headLight => kIsWeb ? null : warm;

  /// Тело прежнего мишка — доли кадра (печатает `tool/cut_kitchen_seat.py`):
  /// кофта с рукавами и лапы на их прежних местах.
  static const Rect body = Rect.fromLTWH(
    0.340064,
    0.540670,
    0.306057,
    0.067584,
  );
  static const Rect pawLeft = Rect.fromLTWH(
    0.335648,
    0.579427,
    0.092593,
    0.037760,
  );
  static const Rect pawRight = Rect.fromLTWH(
    0.562500,
    0.579427,
    0.086806,
    0.037760,
  );

  /// Тень лапы на скатерти — доли рамки лапы.
  static const Rect pawShadow = Rect.fromLTWH(0.12, 0.78, 0.76, 0.32);

  /// Девочка за столом — доли кадра (печатает `tool/rive/girl_kitchen.py`):
  /// кофточка (`girl_seat`) и рукава (`girl_sleeves`) — одна рамка, между
  /// ними лапы. Кофточка срезана по кромке стола, концы рукавов и лапы
  /// лежат на скатерти. Посадка — как у мальчика (список по TestFlight
  /// 12.12, п. 7): рукава к телу, лапы у кромки стола под грудью, на тех же
  /// местах и того же размера, что лапы мальчика ([pawLeft], [pawRight]);
  /// до 12.12 руки были разведены, лапы — у самых краёв.
  static const Rect girlBody = Rect.fromLTWH(
    0.341791,
    0.522428,
    0.305526,
    0.104665,
  );
  static const Rect girlPawLeft = Rect.fromLTWH(
    0.336477,
    0.563547,
    0.098300,
    0.054575,
  );
  static const Rect girlPawRight = Rect.fromLTWH(
    0.549681,
    0.571023,
    0.093650,
    0.047473,
  );

  /// Тень лап девочки — под той частью лапы, что лежит на скатерти (рамка
  /// лапы выше: в неё входит рука под рукавом).
  static const Rect girlPawLeftShadow = Rect.fromLTWH(
    0.1724,
    0.8619,
    0.4930,
    0.1483,
  );
  static const Rect girlPawRightShadow = Rect.fromLTWH(
    0.3566,
    0.8334,
    0.5067,
    0.1705,
  );

  static const String _dir = 'assets/rooms/kitchen';
  static const List<String> assets = [
    '$_dir/seat_body.webp',
    '$_dir/seat_cuffs.webp',
    '$_dir/seat_paw_left.webp',
    '$_dir/seat_paw_right.webp',
    '$_dir/girl_seat.webp',
    '$_dir/girl_sleeves.webp',
    '$_dir/girl_paw_left.webp',
    '$_dir/girl_paw_right.webp',
  ];

  /// Заранее раскодировать тело — иначе за столом на долю секунды
  /// показалась бы одна голова.
  static Future<void> warmUp(BuildContext context) => Future.wait([
    for (final asset in assets) precacheImage(AssetImage(asset), context),
  ]);

  /// Вдох кофты на единицу дыхания мишка (вдох рига за столом ±0,6):
  /// подъём — доля высоты кадра, растяжение от кромки стола — как у
  /// прежнего мишка (`KitchenScene.chestSwell`).
  static const double breathLift = 1.5 / 1672;
  static const double breathSwell = 0.012;

  /// Похлопывание: лапа приподнимается в рукаве на 4 px кадра и
  /// опускается на стол. Заказчик 11.10: «когда лапками двигает —
  /// проблески, как будто рукава обрезаны». Замер по кадрам: прежний кивок
  /// (поворот до 14° у середины верха лапы и подъём на 6 px) открывал проём
  /// рукава до 135 px² кадра — сквозь рукав был виден стул, — и край лапы
  /// вылезал за рукав на 620 px². Теперь проём под лапой закрыт изнанкой
  /// рукава (`seat_cuffs.webp`), а лапа только поднимается: просвета нет,
  /// нового меха над рукавом — 40–60 px² (верх лапы поднимается вдоль
  /// рукава).
  static const double patLift = 4 / 1672;

  /// Когда каждая лапа хлопает (доли [_KitchenBearState._patTime]) — по
  /// очереди, как «вкусно!» на каждое жевание.
  static const List<double> patsLeft = [0.04, 0.30, 0.56];
  static const List<double> patsRight = [0.17, 0.43, 0.69];
  static const double patLen = 0.12;

  @override
  State<KitchenBear> createState() => _KitchenBearState();
}

class _KitchenBearState extends State<KitchenBear>
    with SingleTickerProviderStateMixin {
  final List<Timer> _later = [];

  /// Вдох мишка — пишет сам риг каждый кадр, кофта дышит с ним.
  final ValueNotifier<double> _breath = ValueNotifier(0);

  /// Похлопывание лапами, пока жуёт: 0…1 за [_patTime].
  late final AnimationController _pat = AnimationController(
    vsync: this,
    duration: _patTime,
  );
  static const Duration _patTime = Duration(milliseconds: 3800);

  /// Идёт еда — касания и «не то» её не перебивают.
  bool _eating = false;

  /// Что мишка покажет дальше, по шагу на каждое «доиграл»
  /// ([RiveBearTrial.onDone]): после «Смакует» — «Жуёт», после «Жуёт» —
  /// по настроению. Цепочка идёт по настоящему концу клипов, а не по
  /// настенным таймерам: «Жуёт» (4,1 с) идёт по кадрам, таймер на 4,2 с
  /// оставлял запас в 67 мс, и любая задержка кадров срезала конец
  /// жевания (аудит 29.11, `docs/alive/raw/audit-dvizhenie-iz-prilozheniya.md`).
  final List<BearFace> _next = [];

  /// Способ поесть — наугад: свой генератор тестов ([KitchenBear.random])
  /// или общий выбор (`cue.variety.eat`).
  bool _savorWay() =>
      widget.random?.nextBool() ?? widget.cue.variety.eat.pickSecond();

  /// Мишка так и не доиграл (файл не загрузился) — еда всё равно кончается,
  /// касания снова работают. Цепочку этот срок не двигает и клипы не режет:
  /// вся цепочка — 10–13 с («Смакует» 3 с + «Жуёт» 4,1 с + реакции).
  static const int _eatingLimitMs = 20000;

  /// Про это блюдо «доел» уже сказано.
  bool _ateSent = true;

  void _ate() {
    if (_ateSent) return;
    _ateSent = true;
    widget.onAte?.call();
  }

  @override
  void didUpdateWidget(KitchenBear old) {
    super.didUpdateWidget(old);
    final meal = widget.meal;
    if (meal != null && meal.id != old.meal?.id) {
      _eat(meal.mood);
      return;
    }
    if (_eating) return;
    if (widget.refuse != old.refuse) {
      widget.cue.show(BearFace.bonusShake);
    } else if (widget.pet != old.pet) {
      // касание игрока: ответ выбирает мишка (КП 4.7, [BearVariety.tapFace])
      widget.cue.tap();
    }
  }

  void _after(int ms, VoidCallback run) {
    _later.add(
      Timer(Duration(milliseconds: ms), () {
        if (mounted) run();
      }),
    );
  }

  void _eat(KitchenMood mood) {
    for (final t in _later) {
      t.cancel();
    }
    _later.clear();
    _eating = true;
    _ateSent = false;
    // Второй способ поесть (ТЗ аниматора 5.6, `act_eat_s45_b`; заказчик:
    // «делай»): наугад поровну — сразу «Жуёт» или сначала «Смакует»
    // (утверждённый клип игровой), потом «Жуёт». Новых клипов нет. С 12.12
    // (КП 4.7) один способ — не больше двух раз подряд.
    final savor = _savorWay();
    // после «Жуёт»: любимое — «Любовь»; приготовил сам — «Удивление» и
    // реакция на угощение; остальное — реакция на угощение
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
      // Жевание прошлого блюда (новое выбрали, пока мишка жевал) смолкает
      // и лапы ложатся: звук и похлопывание — только вместе с «Жуёт».
      Sounds.stop(Sfx.chew);
      _pat.reset();
      widget.cue.show(BearFace.lick);
    } else {
      _chew();
    }
    _after(_eatingLimitMs, () {
      _next.clear();
      _eating = false;
      _ate();
    });
  }

  /// «Жуёт»: звук жевания и похлопывание лап начинаются вместе с клипом —
  /// в обоих способах одинаково, звук идёт в такт челюсти.
  void _chew() {
    widget.cue.show(BearFace.chew);
    _pat.forward(from: 0);
    Sounds.play(Sfx.chew);
    // «Жуёт» — 4,1 с
    _after(4000, () => Sounds.stop(Sfx.chew));
    // дожевал — доел (U-55)
    _after(KitchenBear.chewMs, _ate);
  }

  /// Мишка доиграл — следующий шаг цепочки еды; доиграл последний — еда
  /// кончилась.
  void _done() {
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
    _pat.dispose();
    _breath.dispose();
    for (final t in _later) {
      t.cancel();
    }
    if (_eating) Sounds.stop(Sfx.chew);
    super.dispose();
  }

  /// Кивок лапы сейчас: 0 — лежит, 1 — на вершине хлопка.
  double _bump(List<double> at) {
    final t = _pat.value;
    if (!_pat.isAnimating && t >= 1) return 0;
    for (final a in at) {
      final u = (t - a) / KitchenBear.patLen;
      if (u > 0 && u < 1) return math.sin(math.pi * u);
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    // Кофта дышит, лапы хлопают — за своей границей перерисовки: кухня
    // вокруг не перерисовывается (замер 60 к/с, 12.12).
    return BoundedLayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final h = c.maxHeight;
        final table = KitchenScene.tableFront;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Скатерть и край стола — кусок самого фона: лапы лежат на ней.
            Positioned(
              left: 0,
              top: table.top * h,
              width: w,
              height: table.height * h,
              child: IgnorePointer(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: w,
                    maxWidth: w,
                    minHeight: h,
                    maxHeight: h,
                    child: Transform.translate(
                      offset: Offset(0, -table.top * h),
                      child: Image.asset(
                        RoomKind.kitchen.asset,
                        width: w,
                        height: h,
                        fit: BoxFit.fill,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Тело прежнего мишка: лапы под рукавами, кофта поверх.
            // У девочки — её кофточка, лапы на ней, рукава поверх лап.
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder<BearSkin?>(
                  valueListenable: widget.cue.hero,
                  builder: (context, _, _) =>
                      widget.cue.heroOr(widget.skin) == BearSkin.girl
                      ? AnimatedBuilder(
                          animation: Listenable.merge([_breath, _pat]),
                          builder: (context, _) => Stack(
                            children: [
                              _body(
                                w,
                                h,
                                table.top,
                                'girl_seat',
                                box: KitchenBear.girlBody,
                                filter: KitchenBear.headLight,
                              ),
                              _paw(
                                w,
                                h,
                                KitchenBear.girlPawLeft,
                                'left',
                                asset: 'girl_paw',
                                shadow: KitchenBear.girlPawLeftShadow,
                                filter: KitchenBear.headLight,
                              ),
                              _paw(
                                w,
                                h,
                                KitchenBear.girlPawRight,
                                'right',
                                asset: 'girl_paw',
                                shadow: KitchenBear.girlPawRightShadow,
                                filter: KitchenBear.headLight,
                              ),
                              _body(
                                w,
                                h,
                                table.top,
                                'girl_sleeves',
                                box: KitchenBear.girlBody,
                                filter: KitchenBear.headLight,
                              ),
                            ],
                          ),
                        )
                      : AnimatedBuilder(
                          animation: Listenable.merge([_breath, _pat]),
                          builder: (context, _) => Stack(
                            children: [
                              // изнанка рукавов — под лапами, дышит с кофтой
                              _body(w, h, table.top, 'seat_cuffs'),
                              _paw(w, h, KitchenBear.pawLeft, 'left'),
                              _paw(w, h, KitchenBear.pawRight, 'right'),
                              _body(w, h, table.top, 'seat_body'),
                            ],
                          ),
                        ),
                ),
              ),
            ),
            // Голова в капюшоне — над кофтой.
            Positioned(
              left: KitchenBear.left * w,
              top: KitchenBear.top * h,
              width: KitchenBear.side * w,
              height: KitchenBear.side * w,
              child: ColorFiltered(
                colorFilter: KitchenBear.warm,
                child: RiveBearTrial(
                  cue: widget.cue,
                  trait: widget.trait,
                  mood: widget.mood,
                  skin: widget.skin,
                  seated: true,
                  headOnly: true,
                  // руки рига не тянут углы капюшона (п. 5 списка 12.12)
                  armsAtRest: true,
                  breath: _breath,
                  // кромка стола в координатах артборда: ниже — скатерть
                  reachBottom:
                      (table.top * h - KitchenBear.top * h) /
                      (KitchenBear.side * w) *
                      1024,
                  onTap: widget.onTap,
                  onDone: _done,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Кофта с рукавами ([asset] `seat_body`) и изнанка рукавов под лапами
  /// (`seat_cuffs`): на вдохе чуть растут от кромки стола и поднимаются —
  /// вместе с головой, которая дышит в риге. У девочки — её кофточка и
  /// рукава ([KitchenBear.girlBody]) в свете головы
  /// ([filter] = [KitchenBear.headLight]).
  Widget _body(
    double w,
    double h,
    double tableTop,
    String asset, {
    Rect box = KitchenBear.body,
    ColorFilter? filter,
  }) {
    final b = _breath.value.clamp(-1.6, 1.6);
    return Positioned(
      left: box.left * w,
      top: box.top * h - KitchenBear.breathLift * b * h,
      width: box.width * w,
      height: box.height * h,
      child: Transform.scale(
        scaleY: 1 + KitchenBear.breathSwell * b,
        scaleX: 1 + KitchenBear.breathSwell * 0.3 * b,
        // опора — кромка стола
        alignment: Alignment(0, (tableTop - box.top) / box.height * 2 - 1),
        child: _tinted(
          Image.asset('${KitchenBear._dir}/$asset.webp', fit: BoxFit.fill),
          filter,
        ),
      ),
    );
  }

  static Widget _tinted(Widget child, ColorFilter? filter) =>
      filter == null ? child : ColorFiltered(colorFilter: filter, child: child);

  /// Лапа на кромке стола с мягкой тенью на скатерти; пока жуёт —
  /// приподнимается в рукаве и опускается ([KitchenBear.patLift]).
  /// [asset] — начало имени картинки (`<asset>_<side>.webp`), [shadow] —
  /// тень в долях рамки лапы.
  Widget _paw(
    double w,
    double h,
    Rect box,
    String side, {
    String asset = 'seat_paw',
    Rect shadow = KitchenBear.pawShadow,
    ColorFilter? filter,
  }) {
    final bump = _bump(
      side == 'left' ? KitchenBear.patsLeft : KitchenBear.patsRight,
    );
    final rect = Rect.fromLTWH(
      box.left * w,
      box.top * h,
      box.width * w,
      box.height * h,
    );
    return Positioned.fromRect(
      rect: rect,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // тень лежит на столе ровно; при хлопке бледнее и шире
          Positioned(
            left: rect.width * (shadow.left - 0.04 * bump),
            width: rect.width * (shadow.width + 0.08 * bump),
            top: rect.height * shadow.top,
            height: rect.height * shadow.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(
                  Radius.elliptical(rect.width, rect.height),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color.fromRGBO(70, 60, 40, 0.30 * (1 - 0.45 * bump)),
                    blurRadius: rect.height * shadow.height * 0.5625,
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(0, -KitchenBear.patLift * h * bump),
              child: _tinted(
                Image.asset(
                  '${KitchenBear._dir}/${asset}_$side.webp',
                  fit: BoxFit.fill,
                ),
                filter,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
