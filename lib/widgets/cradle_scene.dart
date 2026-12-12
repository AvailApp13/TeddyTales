import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/test_stubs.dart';
import 'bedroom_scene.dart';
import 'cradle_canopy_follow.dart';

/// Качание колыбели: наклон (рад, по часовой; уже с затуханием, если
/// разбудили), секунды с «Уложить спать» (меньше нуля — покой) и сила
/// колыхания ткани.
typedef CradleRock = ({double angle, double time, double fade});

/// Спальня новорождённого: колыбель с балдахином вместо большой кровати.
///
/// Заказчик 02.12: у новорождённого спальня своя — колыбель (со стадии
/// «малыш» снова кровать, [BedroomScene]); малыш лежит в ней под одеяльцем,
/// голова щекой на подушке (поворот 40° — из трёх проб 32/40/50°), под
/// одеялом видно тельце. По «Уложить спать» колыбель качается — «небольшие
/// пошатывания влево, вправо, чтобы естественно смотрелось», — а малыш
/// засыпает так же, как «ребёнок» в кровати: глаза медленно закрываются
/// ([RiveBearTrial.asleep]). Корона балдахина висит на стене, а ткань
/// качается вся, как штора, которую задела колыбель (заказчик 02.12), а
/// полотнище у изголовья идёт вместе с колыбелью. Вязаный мишка на полу
/// лежит перед колыбелью: полоз уходит за него.
///
/// Картинка — правка нынешней спальни в ElevenLabs (02.12); слои режет
/// `tool/rooms/cut_cradle_room.py`, все числа ниже — из его вывода, в долях
/// кадра комнаты 941 × 1672. ⚠ Колыбель стоит вполоборота: заказчик просил
/// изножьем к нам, «как кровать», — эту картинку он одобрил как есть
/// («симпатично смотрится»), прямой вид — следующей генерацией, если решит.
///
/// Слои снизу вверх: комната без колыбели ([backdrop], рисует
/// `RoomSceneBackdrop`) → ткань балдахина (колышется) → колыбель, голова
/// малыша и одеяльце — одним целым, качаются вокруг опоры полозьев →
/// вязаный мишка на полу ([toy]).
class CradleScene extends StatefulWidget {
  const CradleScene({
    super.key,
    this.asleep = false,
    required this.cue,
    this.mood = BearMood.normal,
    this.trait = BearTrait.active,
    this.onDone,
    this.skin = BearSkin.boy,
  });

  /// Чей малыш в колыбели (заказчик 12.12: малышка девочки, «Вариант №1»):
  /// голова рига героя. Колыбель, одеяльце и балдахин — общие, голубые
  /// (заказчик 12.12: «колыбель — голубая, как сейчас»).
  final BearSkin skin;

  /// Уложили спать: колыбель качается, малыш засыпает.
  final bool asleep;

  /// Малыш доиграл ([RiveBearTrial.onDone]): по нему `BearLife` ведёт
  /// пробуждение в колыбели (`BearLife.wakeSequence`).
  final VoidCallback? onDone;
  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Комната без колыбели — фон кадра.
  static const String backdrop = 'assets/rooms/bedroom_cradle.jpg';
  static const String _cradleAsset = 'assets/rooms/bedroom/cradle.webp';
  static const String _blanketAsset = 'assets/rooms/bedroom/cradle_blanket.webp';
  static const String _canopyAsset = 'assets/rooms/bedroom/canopy.webp';
  static const String _toyAsset = 'assets/rooms/bedroom/cradle_toy.webp';

  static const List<String> assets = [
    backdrop,
    _cradleAsset,
    _blanketAsset,
    _canopyAsset,
    _toyAsset,
  ];

  /// Рамка колыбели и одеяльца (одна на оба слоя).
  static const Rect cradle = Rect.fromLTWH(
    0.142578,
    0.487319,
    0.828125,
    0.352116,
  );

  /// Вязаный мишка на полу у правого полоза — поверх колыбели.
  static const Rect toy = Rect.fromLTWH(0.787109, 0.804627, 0.211589, 0.057892);

  /// Рамка балдахина и низ короны: выше ткань не качается.
  static const Rect canopy = Rect.fromLTWH(
    0.080729,
    0.222042,
    0.704427,
    0.536418,
  );
  static const double crownBottom = 0.2811;

  /// Коробка артборда головы рига (1024 × 1024): левый верх в долях кадра,
  /// сторона — в долях ширины кадра. Шея — в долях коробки: вокруг неё
  /// голова повёрнута на [headAngle] (против часовой — макушкой к
  /// изголовью).
  static const Offset headAt = Offset(0.266879, 0.473403);
  static const double headSide = 0.415227;
  static const Offset neck = Offset(0.49873, 0.51818);
  static const double headAngle = -40 * math.pi / 180;

  /// Где голова — для облака мыслей и букв z (как [BedroomScene.bear]).
  static const Rect bear = Rect.fromLTWH(0.345, 0.52, 0.19, 0.105);

  /// Буквы z: от макушки вправо-вверх, в просвет стены у балдахина.
  static const Offset zzzFrom = Offset(0.47, 0.53);
  static const Offset zzzTo = Offset(0.60, 0.37);

  /// Секунды до сна — на одеяльце.
  static const Offset countdownSpot = Offset(0.58, 0.665);

  /// Опора полозьев: вокруг неё колыбель качается в плоскости кадра.
  static const Offset pivot = Offset(0.478215, 0.777512);

  /// На телефоне кадр сдвинут так, чтобы колыбель не срезалась справа:
  /// эта доля ширины кадра — посередине экрана (на планшете кадр виден
  /// целиком, сдвига нет).
  static const double focusX = 0.569;

  /// Качание: наклон в одну сторону, полный взмах туда-обратно, разгон и
  /// затухание. Качает, пока малыш засыпает ([BedroomScene.fallAsleep]), и
  /// ещё немного после — потом тихо останавливается.
  static const double rockAngle = 2.5 * math.pi / 180;
  static const double rockPeriod = 2.8;
  static const double rockIn = 0.9;
  static const double rockHold = 5.6;
  static const double rockOut = 2.6;

  /// Ткань балдахина — как штора, которую задела колыбель (заказчик 02.12:
  /// «как в реальности… его задевает, а он как штора тянется, и он чуть-чуть
  /// подшатывается весь»): вся ткань от короны качается в ту же сторону,
  /// куда её толкнули, чуть позже колыбели ([swayLag]); толчок идёт по ней
  /// слева направо — дальний край отзывается ещё на [swaySpread] позже.
  /// Размах низа ткани — доля ширины кадра при полном наклоне; у пола ткань
  /// лежит и почти не двигается.
  static const double swayLag = 0.18;
  static const double swaySpread = 0.30;
  static const double swaySpan = 22 / 941;

  /// Горб одеяльца над грудкой (доли слоя одеяльца) и подъём на вдохе.
  static const Offset chest = Offset(0.455, 0.27);
  static const Size chestSpread = Size(0.13, 0.16);
  static const double chestRise = 0.010;

  /// Рот (доли слоя одеяльца, `mouth_in_cradle`): отворот под ним опущен
  /// складкой, чтобы при зевке рот был виден целиком (заказчик 02.12,
  /// IMG_3338). Подбородок не дышит — у рта одеяльце на вдохе не поднимается
  /// (иначе край на ~5 px наползал на открытый рот); грудка дышит как была.
  static const Offset mouth = Offset(0.40016, 0.29759);
  static const Size mouthCalm = Size(0.035, 0.05);

  /// Подъём на вдохе в точке слоя (доли): горб грудки, у рта — тише.
  static double breathBump(double u, double v) {
    const chest = CradleScene.chest;
    const spread = CradleScene.chestSpread;
    final dx = (u - chest.dx) / spread.width;
    final dy = (v - chest.dy) / spread.height;
    const m = CradleScene.mouth;
    const calm = CradleScene.mouthCalm;
    final mx = (u - m.dx) / calm.width;
    final my = (v - m.dy) / calm.height;
    return math.exp(-(dx * dx + dy * dy)) *
        (1 - 0.95 * math.exp(-(mx * mx + my * my)));
  }

  /// Свет спальни на голове — как у мишки в кровати.
  static const ColorFilter night = BedroomScene.night;

  static Future<void> warmUp(BuildContext context) => Future.wait([
    for (final asset in assets) precacheImage(AssetImage(asset), context),
  ]);

  static double _envelope(double s) {
    if (s <= 0) return 0;
    if (s < rockIn) return Curves.easeOutSine.transform(s / rockIn);
    if (s < rockHold) return 1;
    if (s < rockHold + rockOut) {
      return 1 - Curves.easeInOutSine.transform((s - rockHold) / rockOut);
    }
    return 0;
  }

  static double _wave(double s) => math.sin(2 * math.pi * s / rockPeriod);

  /// Сдвиг низа ткани (доля ширины кадра) в ход колыбели [t] секунд назад —
  /// в ту же сторону, что и наклон.
  static double swayAt(double t) => swaySpan * _envelope(t) * _wave(t);

  /// Наклон колыбели (рад) и сдвиг низа ткани у её левого края (доля ширины
  /// кадра) через [t] секунд после «Уложить спать». В конце — ноль.
  static ({double angle, double sway}) rockAt(double t) =>
      (angle: rockAngle * _envelope(t) * _wave(t), sway: swayAt(t - swayLag));

  /// Сколько длится качание целиком, секунд.
  static double get rockTotal => rockHold + rockOut + swayLag + swaySpread;

  /// Покой: колыбель стоит, ткань висит.
  static const CradleRock still = (angle: 0.0, time: -1.0, fade: 0.0);

  /// Где сейчас колыбель и ткань — для [wall]. Пишет только сцена на экране
  /// (она одна), в покое — [still].
  static final ValueNotifier<CradleRock> rockNow = ValueNotifier(still);

  /// Сцена без малыша и одеяльца — комната, балдахин и колыбель в том же
  /// положении качания, что на экране, во весь кадр. Ею облако сна
  /// закрывает углы своего ролика ([SleepThought.wall]): облако висит над
  /// тканью балдахина и краем колыбели, кусок голой стены там был бы виден.
  static Widget wall() => const _CradleWall();

  @override
  State<CradleScene> createState() => _CradleSceneState();
}

class _CradleSceneState extends State<CradleScene>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _breath = ValueNotifier(0);

  /// Секунды качания с «Уложить спать»; пока не качают — `null`.
  final ValueNotifier<double?> _rockTime = ValueNotifier(null);

  /// Создаётся сразу в [initState], а не лениво: колыбель, которую ни разу
  /// не качали (зашли в спальню и ушли свайпом или кольцом), иначе
  /// создавала бы тикер впервые в `dispose` — на уже снятом виджете
  /// (ошибка отладочной сборки, как «находка 5» `frame_rate_test.dart`).
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  /// Разбудили посреди качания: качание тает за [_wakeFade] секунд с этого
  /// места — без скачка фазы.
  double? _wokeAt;
  static const double _wakeFade = 0.6;

  ui.Image? _blanket;
  ui.Image? _canopy;
  final List<(ImageStream, ImageStreamListener)> _streams = [];
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_streams.isEmpty) {
      _load(CradleScene._blanketAsset, (i) => _blanket = i);
      _load(CradleScene._canopyAsset, (i) => _canopy = i);
    }
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(CradleScene old) {
    super.didUpdateWidget(old);
    if (old.asleep == widget.asleep) return;
    if (widget.asleep && !_still) {
      _wokeAt = null;
      _rockTime.value = 0;
      if (!_ticker.isActive) _ticker.start();
    } else if (!widget.asleep && _ticker.isActive) {
      _wokeAt = _rockTime.value;
    }
  }

  Duration? _last;

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    if (last == null) return;
    final dt = (elapsed - last).inMicroseconds / 1e6;
    final t = (_rockTime.value ?? 0) + dt;
    final woke = _wokeAt;
    if (t >= CradleScene.rockTotal ||
        (woke != null &&
            t - woke >=
                _wakeFade + CradleScene.swayLag + CradleScene.swaySpread)) {
      _ticker.stop();
      _last = null;
      _wokeAt = null;
      _rockTime.value = null;
      CradleScene.rockNow.value = _rockFor(null);
      return;
    }
    _rockTime.value = t;
    CradleScene.rockNow.value = _rockFor(t);
  }

  /// Качание через [t] секунд (`null` — покой); если разбудили — колыбель
  /// тает за полсекунды, ткань чуть позже.
  CradleRock _rockFor(double? t) {
    if (t == null) return CradleScene.still;
    final angle = CradleScene.rockAt(t).angle;
    final woke = _wokeAt;
    if (woke == null) return (angle: angle, time: t, fade: 1.0);
    double fade(double s) =>
        1 - Curves.easeOutSine.transform((s / _wakeFade).clamp(0.0, 1.0));
    return (
      angle: angle * fade(t - woke),
      time: t,
      fade: fade(t - woke - CradleScene.swayLag),
    );
  }

  void _load(String asset, void Function(ui.Image) done) {
    final stream = AssetImage(asset).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      if (mounted) setState(() => done(info.image));
    });
    stream.addListener(listener);
    _streams.add((stream, listener));
  }

  @override
  void dispose() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _ticker.dispose();
    _breath.dispose();
    _rockTime.dispose();
    CradleScene.rockNow.value = CradleScene.still;
    super.dispose();
  }

  /// Новорождённый «глаза чаще закрыты» (ТЗ) — как в игровой
  /// (`NurseryBaby`): в обычном и радостном настроении — сонный покой.
  BearMood get _mood =>
      widget.mood == BearMood.normal || widget.mood == BearMood.happy
      ? BearMood.sleepy
      : widget.mood;

  double get _rise {
    if (_still) return 0;
    return ((_breath.value + 1) / 2).clamp(0.0, 1.5);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final side = CradleScene.headSide * w;
          final head = Rect.fromLTWH(
            CradleScene.headAt.dx * w,
            CradleScene.headAt.dy * h,
            side,
            side,
          );
          final pivot = Offset(
            CradleScene.pivot.dx * w,
            CradleScene.pivot.dy * h,
          );
          final rocking = Stack(
            children: [
              _place(
                CradleScene.cradle,
                w,
                h,
                Image.asset(
                  CradleScene._cradleAsset,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              Positioned.fromRect(
                rect: head,
                child: Transform.rotate(
                  angle: CradleScene.headAngle,
                  origin: Offset(
                    (CradleScene.neck.dx - 0.5) * side,
                    (CradleScene.neck.dy - 0.5) * side,
                  ),
                  child: ColorFiltered(
                    colorFilter: CradleScene.night,
                    child: RiveBearTrial(
                      cue: widget.cue,
                      trait: widget.trait,
                      mood: _mood,
                      skin: widget.skin,
                      keepSkin: true,
                      seated: true,
                      headOnly: true,
                      // на тап — только тихие ответы (КП 4.7)
                      newborn: true,
                      asleep: widget.asleep,
                      breath: _breath,
                      onDone: widget.onDone,
                    ),
                  ),
                ),
              ),
              // Съёмка замеров (`?baby_probe=cradle_bare`): без одеяльца —
              // видно, куда уходит рот при зевке (складка MOUTH_TUCK).
              if (kBabyProbe != 'cradle_bare')
                _place(CradleScene.cradle, w, h, _blanketLayer()),
            ],
          );
          return ValueListenableBuilder<double?>(
            valueListenable: _rockTime,
            builder: (context, t, child) {
              final rock = _rockFor(t);
              return Stack(
                children: [
                  _place(
                    CradleScene.canopy,
                    w,
                    h,
                    _canopyLayer(_canopy, rock, w, h),
                  ),
                  Positioned.fill(child: _rocked(pivot, rock.angle, child!)),
                  _place(
                    CradleScene.toy,
                    w,
                    h,
                    Image.asset(
                      CradleScene._toyAsset,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ],
              );
            },
            child: Stack(children: [rocking]),
          );
        },
      ),
    );
  }

  /// Одеяльце: горб над грудкой поднимается на вдохе.
  Widget _blanketLayer() {
    final image = _blanket;
    if (image == null) {
      return Image.asset(CradleScene._blanketAsset, fit: BoxFit.fill);
    }
    return AnimatedBuilder(
      animation: _breath,
      builder: (context, _) => CustomPaint(
        painter: _BreathingCradleBlanket(
          image: image,
          rise: CradleScene.chestRise * _rise,
        ),
      ),
    );
  }
}

Widget _place(Rect box, double w, double h, Widget child) => Positioned(
  left: box.left * w,
  top: box.top * h,
  width: box.width * w,
  height: box.height * h,
  child: child,
);

/// Поворот на [angle] вокруг опоры полозьев [pivot].
Widget _rocked(Offset pivot, double angle, Widget child) => Transform(
  transform: Matrix4.identity()
    ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
    ..rotateZ(angle)
    ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1),
  child: child,
);

/// Ткань балдахина: верх у короны на месте, к низу сдвиг растёт; левое
/// полотнище у изголовья идёт вместе с колыбелью. Кадр [w] × [h].
Widget _canopyLayer(ui.Image? image, CradleRock rock, double w, double h) {
  if (image == null) {
    return Image.asset(CradleScene._canopyAsset, fit: BoxFit.fill);
  }
  const k = CradleScene.canopy;
  return CustomPaint(
    painter: _SwayingCanopy(
      image: image,
      time: rock.time,
      fade: rock.fade,
      frameWidth: w,
      angle: rock.angle,
      pivot: Offset(
        (CradleScene.pivot.dx - k.left) * w,
        (CradleScene.pivot.dy - k.top) * h,
      ),
      crown: (CradleScene.crownBottom - k.top) / k.height,
    ),
  );
}

/// [CradleScene.wall]: комната, ткань и колыбель — как на экране сейчас.
class _CradleWall extends StatefulWidget {
  const _CradleWall();

  @override
  State<_CradleWall> createState() => _CradleWallState();
}

class _CradleWallState extends State<_CradleWall> {
  ui.Image? _canopy;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (mounted) setState(() => _canopy = info.image);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    _stream = const AssetImage(
      CradleScene._canopyAsset,
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final pivot = Offset(
          CradleScene.pivot.dx * w,
          CradleScene.pivot.dy * h,
        );
        return ValueListenableBuilder<CradleRock>(
          valueListenable: CradleScene.rockNow,
          builder: (context, rock, _) => Stack(
            children: [
              Positioned.fill(
                child: Image.asset(CradleScene.backdrop, fit: BoxFit.fill),
              ),
              _place(
                CradleScene.canopy,
                w,
                h,
                _canopyLayer(_canopy, rock, w, h),
              ),
              Positioned.fill(
                child: _rocked(
                  pivot,
                  rock.angle,
                  Stack(
                    children: [
                      _place(
                        CradleScene.cradle,
                        w,
                        h,
                        Image.asset(
                          CradleScene._cradleAsset,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Ткань балдахина на сетке: узлы ниже короны сдвигаются вбок тем больше,
/// чем ниже (v^1.4), — ткань висит на короне и колышется низом; край,
/// лежащий на полу, почти не двигается.
///
/// Левое полотнище висит перед стойкой изголовья и касается её: тюль на
/// стойке — в картинке колыбели. Чтобы полотнище не отрывалось от него
/// (заказчик 02.12: «отрывается, надрезы какие-то, прям часть угла»), узлы
/// у левой части колыбели поворачиваются вместе с ней, а к короне и к полу
/// плавно возвращаются к своему колыханию — вес [kCanopyFollow] считает
/// `tool/rooms/cut_cradle_room.py` по силуэту колыбели.
class _SwayingCanopy extends CustomPainter {
  const _SwayingCanopy({
    required this.image,
    required this.time,
    required this.fade,
    required this.frameWidth,
    required this.angle,
    required this.pivot,
    required this.crown,
  });

  final ui.Image image;

  /// Секунды качания (меньше нуля — покой), сила колыхания ткани (после
  /// пробуждения тает) и ширина кадра, px.
  final double time;
  final double fade;
  final double frameWidth;

  /// Наклон колыбели, рад (по часовой), и опора её полозьев — в координатах
  /// слоя.
  final double angle;
  final Offset pivot;

  /// Низ короны — доля высоты слоя.
  final double crown;

  static const int cols = kCanopyCols;
  static const int rows = kCanopyRows;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if ((time < 0 || fade <= 0) && angle.abs() < 1e-5) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        paint,
      );
      return;
    }
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final positions = <Offset>[];
    final texture = <Offset>[];
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      final below = v <= crown ? 0.0 : (v - crown) / (1 - crown);
      // У пола ткань лежит и почти не двигается.
      final rest = ((below - 0.85) / 0.15).clamp(0.0, 1.0);
      final hang = below * (1 - 0.8 * rest * rest);
      for (var c = 0; c <= cols; c++) {
        final u = c / cols;
        final p = Offset(u * size.width, v * size.height);
        // Толчок идёт по ткани слева направо: правее — позже.
        final dx = time < 0 || fade <= 0
            ? 0.0
            : fade *
                  CradleScene.swayAt(
                    time - CradleScene.swayLag - CradleScene.swaySpread * u,
                  ) *
                  frameWidth *
                  hang;
        final follow = kCanopyFollow[r * (cols + 1) + c];
        var at = p.translate(dx, 0);
        if (follow > 0) {
          // Где узел оказался бы, будь он частью колыбели.
          final q = p - pivot;
          final turned =
              pivot + Offset(q.dx * cos - q.dy * sin, q.dx * sin + q.dy * cos);
          at = Offset.lerp(at, turned, follow)!;
        }
        positions.add(at);
        texture.add(Offset(u * image.width, v * image.height));
      }
    }
    final indices = <int>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final a = r * (cols + 1) + c;
        indices.addAll([
          a,
          a + 1,
          a + cols + 1,
          a + 1,
          a + cols + 2,
          a + cols + 1,
        ]);
      }
    }
    paint.shader = ui.ImageShader(
      image,
      ui.TileMode.clamp,
      ui.TileMode.clamp,
      Matrix4.identity().storage,
    );
    canvas.drawVertices(
      ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: texture,
        indices: Uint16List.fromList(indices),
      ),
      ui.BlendMode.srcOver,
      paint,
    );
  }

  @override
  bool shouldRepaint(_SwayingCanopy old) =>
      old.time != time ||
      old.fade != fade ||
      old.frameWidth != frameWidth ||
      old.angle != angle ||
      old.pivot != pivot ||
      old.image != image ||
      old.crown != crown;
}

/// Одеяльце на сетке: над грудкой узлы приподняты на вдохе.
class _BreathingCradleBlanket extends CustomPainter {
  const _BreathingCradleBlanket({required this.image, required this.rise});

  final ui.Image image;
  final double rise;

  // Сетка мельче прежней (24 × 16): тихое место у рта — в несколько клеток.
  static const int cols = 48;
  static const int rows = 32;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (rise.abs() < 1e-4) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        paint,
      );
      return;
    }
    final positions = <Offset>[];
    final texture = <Offset>[];
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      for (var c = 0; c <= cols; c++) {
        final u = c / cols;
        final bump = CradleScene.breathBump(u, v);
        positions.add(
          Offset(u * size.width, v * size.height - rise * bump * size.height),
        );
        texture.add(Offset(u * image.width, v * image.height));
      }
    }
    final indices = <int>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final a = r * (cols + 1) + c;
        indices.addAll([
          a,
          a + 1,
          a + cols + 1,
          a + 1,
          a + cols + 2,
          a + cols + 1,
        ]);
      }
    }
    paint.shader = ui.ImageShader(
      image,
      ui.TileMode.clamp,
      ui.TileMode.clamp,
      Matrix4.identity().storage,
    );
    canvas.drawVertices(
      ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: texture,
        indices: Uint16List.fromList(indices),
      ),
      ui.BlendMode.srcOver,
      paint,
    );
  }

  @override
  bool shouldRepaint(_BreathingCradleBlanket old) =>
      old.rise != rise || old.image != image;
}
