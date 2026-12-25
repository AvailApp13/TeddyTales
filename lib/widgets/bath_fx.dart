import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Мыльный пузырь: всплывает, покачиваясь, и в конце жизни лопается
/// ([BathPop]) — заказчик 03.12: «мыльные пузыри маленькие, большие вверх
/// подниматься и лопаться — максимально реалистично».
class BathBubble {
  BathBubble(this.p, this.v, this.r, this.life, this.phase, {this.tub = false});

  Offset p;
  Offset v;
  final double r;
  final double life;
  final double phase;
  double age = 0;

  /// Из ванны — рисуется под шторкой ([BathFxLayer.tub]).
  final bool tub;
}

/// Лопнувший пузырь: кольцо коротко вспыхивает и расходится.
class BathPop {
  BathPop(this.c, this.r, {this.tub = false});

  /// Сколько живёт вспышка, с.
  static const double life = 0.14;

  final Offset c;
  final double r;
  double age = 0;

  /// Пузырь был из ванны — вспышка тоже под шторкой.
  final bool tub;
}

/// Клуб пены: кусочек той же пены, что в ванне ([BathFx.useFoam]; проверка
/// 03.12: «гроздья твёрдых шариков, как попкорн»), — мягкий комковатый
/// силуэт без контура. Взбухает там, где трёт щётка (и у кромки пены, пока
/// открывается шторка), дышит, медленно оседает и тает.
class BathFoamPuff {
  BathFoamPuff(
    this.c,
    this.r,
    this.life, {
    required this.sprite,
    required this.flip,
    required this.phase,
    this.squash = 1,
    this.slide = 0,
    double delay = 0,
    this.front = false,
  }) : age = -delay;

  /// Сколько взбухает и сколько оседает, с.
  static const double swell = 0.3;
  static const double settle = 1.0;

  final Offset c;
  final double r;
  final double life;

  /// Какой спрайт пены, зеркально ли, фаза «дыхания».
  final int sprite;
  final bool flip;
  final double phase;

  /// Насколько клуб приплюснут (1 — как спрайт): пена на ткани — ниже и
  /// шире, чем шапка пены у бортика.
  final double squash;

  /// Насколько пена сползает вниз, пока оседает, — px сцены (пена на
  /// рукаве стекает, а не висит).
  final double slide;
  double age;

  /// Клуб над щёткой у бока ([BathFxLayer.surface]): пена вокруг ручки
  /// там, где она уходит в пену.
  final bool front;

  /// Сила 0…1, рост и осадка вниз (доля [r]) на нынешней секунде.
  (double, double, double) get look {
    if (age <= 0) return (0, 0, 0);
    if (age < swell) {
      final u = age / swell;
      // взбухает с лёгким перелётом
      return (
        Curves.easeOut.transform(u),
        0.35 + 0.65 * Curves.easeOutBack.transform(u),
        0,
      );
    }
    final left = life - age;
    if (left >= settle) return (1, 1, 0);
    final u = (1 - left / settle).clamp(0.0, 1.0);
    final k = Curves.easeIn.transform(u);
    return (1 - k, 1 - 0.3 * k, 0.35 * k);
  }
}

/// Капля: летит дугой и падает.
class BathDrop {
  BathDrop(this.p, this.v, this.r, this.life, {this.tub = false});

  Offset p;
  Offset v;
  final double r;
  final double life;
  double age = 0;

  /// Из ванны — под шторкой.
  final bool tub;
}

/// Клуб пара: проявляется, держится и тает.
///
/// Там, откуда мишка уходит, пар нарастает, пока он тает, и расходится
/// после переезда; там, где он появляется, — вспыхивает быстрее и
/// расходится, пока мишка проявляется. Оба облака видны вместе на стыке —
/// скачка нет.
class BathPuff {
  BathPuff(
    this.c,
    this.r, {
    required this.up,
    required this.hold,
    required this.down,
  });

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

/// Долгое облако пара (смена подгузника, `BathBaby`): в отличие от клуба
/// [BathPuff] не живёт по своим часам — плотность [level] и расход [spread]
/// каждый кадр задаёт сцена, пока идёт её шаг. Клубы «подкипают»: дышат
/// раз в [boil] с, каждый в своей фазе.
class BathCloud {
  BathCloud(this.c, this.w, this.h, math.Random random)
    : core = 0.78,
      lobes = [
        for (var i = 0; i < lobeCount; i++)
          (
            angle: i / lobeCount * 2 * math.pi + random.nextDouble() * 0.5,
            reach: 0.3 + random.nextDouble() * 0.5,
            size: 0.4 + random.nextDouble() * 0.16,
            phase: random.nextDouble() * 2 * math.pi,
          ),
      ];

  /// Облако из заданных клубов [puffs] (середина и радиус, px сцены) без
  /// большого клуба в середине ([core] = 0) — полосой, например у унитаза
  /// от пояса мишка вниз (`BathToilet.lobes`, п. 29). [w] и [h] — полуоси
  /// для подъёма при расходе.
  BathCloud.puffs(
    this.c,
    this.w,
    this.h,
    List<(Offset, double)> puffs,
    math.Random random,
  ) : core = 0,
      lobes = [
        for (final (p, r) in puffs)
          (
            angle: math.atan2((p.dy - c.dy) / h, (p.dx - c.dx) / w),
            reach: math.sqrt(
              math.pow((p.dx - c.dx) / w, 2) + math.pow((p.dy - c.dy) / h, 2),
            ),
            size: r / math.max(w, h),
            phase: random.nextDouble() * 2 * math.pi,
          ),
      ];

  static const int lobeCount = 12;

  /// Большой клуб в середине, доля большей полуоси (0 — без него).
  final double core;

  /// «Подкипает» — раз в столько секунд.
  static const double boil = 0.25;

  /// Середина и полуоси облака, px сцены.
  final Offset c;
  final double w;
  final double h;

  /// Клубы по кругу: угол, доля полуоси до середины клуба, радиус в долях
  /// большей полуоси и фаза «кипения».
  final List<({double angle, double reach, double size, double phase})> lobes;

  /// Плотность 0…1.
  double level = 0;

  /// Расходится 0…1: клубы растут и чуть всплывают.
  double spread = 0;

  double age = 0;

  /// Дальше этого от середины облака пара нет (px сцены): середина
  /// крайнего клуба и его наибольший радиус с «кипением» и расходом.
  double get reachX => w * 0.8 + math.max(w, h) * 0.56 * 1.04 * 1.25;
}

/// Искорка чистоты (смена подгузника): четырёхлучевая звёздочка —
/// вспыхивает, мерцает и гаснет. До [delay] её не видно.
class BathSpark {
  BathSpark(this.p, this.r, this.life, this.spin, double delay) : age = -delay;

  final Offset p;
  final double r;
  final double life;
  final double spin;
  double age;
}

/// Слой частиц для [BathFxPainter]: всё сразу; только пена (клубы
/// [BathFoamPuff] — купание рисует их сразу над мишком, под щёткой у бока и
/// бортом ванны: пена у бортика уходит в пену ванны); только клубы над
/// щёткой у бока ([BathFoamPuff.front] — пена вокруг ручки там, где она
/// уходит в пену); пузыри, вспышки и капли из ванны ([BathFx.behind]) — над
/// бортом, под шторкой: закрытая шторка их прячет, открываясь — показывает;
/// всё остальное, кроме пены (над комнатой: пар, капли с коврика).
enum BathFxLayer { all, foam, surface, tub, air }

/// Пар, пузыри, пена, брызги и искорки ванной — одна модель, один тик
/// сцены, без тяжёлых эффектов: круги с градиентами, клубы пены — готовые
/// спрайты ([useFoam]). Не больше [maxBubbles] пузырей, [maxDrops] капель,
/// [maxPuffs] клубов пены и [maxSparks] искорок.
class BathFx extends ChangeNotifier {
  static const int maxBubbles = 110;
  static const int maxDrops = 140;
  static const int maxPuffs = 32;
  static const int maxSparks = 16;

  /// Пузырь: наибольший радиус и наибольший увод вбок (покачивание), px
  /// кадра 941 × 1672.
  static const double bubbleMaxR = 24;
  static const double bubbleMaxSway = 9;

  /// Размеры пузырей (заказчик 03.12: «мыльные пузыри маленькие, большие
  /// вверх подниматься и лопаться»): радиус от и до (px кадра) и доля —
  /// мелких больше всего, больших мало.
  static const List<({double from, double to, double share})> bubbleSizes = [
    (from: 2.5, to: 5.5, share: 0.58),
    (from: 6.5, to: 12, share: 0.30),
    (from: 14, to: bubbleMaxR, share: 0.12),
  ];

  /// Покачивание пузыря: скорость вбок — синус с этой частотой; увод от
  /// прямой — не больше 2 · [_swaySpeed] / [_swayRate] =
  /// 0,95 · [bubbleMaxSway] px кадра.
  static const double _swayRate = 3.1;
  static const double _swaySpeed = bubbleMaxSway * _swayRate / 2 * 0.95;

  final math.Random random = math.Random();

  /// px сцены на px кадра 941 × 1672.
  double unit = 1;

  /// Полосы пены, откуда всплывают пузыри (`BathScene.foamBands` на
  /// сцене); `null` — мишка не в ванне.
  List<Rect>? foam;

  /// Середина мордочки по x — пузыри уплывают от неё наружу.
  double centre = 0;

  /// Мордочка с капюшоном (px сцены): пузыри к ней не подходят — ни
  /// кольцом, ни покачиванием (проверка 01.12: кольцо пузыря по 0,3–1 с
  /// лежало на глазу или на рту). `null` — без запрета.
  Rect? face;

  /// Мишка в ванне: новые пузыри, их вспышки и капли — из ванны, они
  /// рисуются под шторкой ([BathFxLayer.tub]). Пузыри, которые уже летят,
  /// остаются в своём слое.
  bool behind = false;

  /// Спрайты клубов пены ([useFoam]); пусто — клубы рисуются мягкими
  /// белыми комьями.
  List<ui.Image> _foamSprites = const [];
  ui.Image? _foamSource;
  bool _disposed = false;

  /// Сколько спрайтов пены и их размер, px.
  static const int foamSpriteCount = 6;
  static const Size foamSpriteSize = Size(192, 128);

  /// Где в спрайте низ комьев — доля высоты: им клуб стоит на месте.
  static const double _spriteFoot = 0.86;

  /// Спрайты готовы — для проверок.
  bool get foamReady => _foamSprites.isNotEmpty;

  /// Клубы пены — из настоящей пены ванны (проверка 03.12: «нарисованы
  /// гроздьями твёрдых шариков… похоже на попкорн»): окна картинки
  /// [source] из [window] (px картинки, пена целиком, без прозрачного),
  /// уложенные в мягкие комковатые силуэты с размытым краем. Делается один
  /// раз на картинку, заранее — в кадре клуб рисует готовый спрайт.
  Future<void> useFoam(ui.Image source, Rect window) async {
    if (_foamSource != null && _foamSource!.isCloneOf(source)) return;
    _foamSource?.dispose();
    final src = source.clone();
    _foamSource = src;
    final sprites = <ui.Image>[];
    try {
      for (var i = 0; i < foamSpriteCount; i++) {
        sprites.add(await _foamSprite(src, window, i));
      }
    } catch (_) {
      for (final s in sprites) {
        s.dispose();
      }
      return;
    }
    if (_disposed || !identical(_foamSource, src)) {
      for (final s in sprites) {
        s.dispose();
      }
      return;
    }
    for (final old in _foamSprites) {
      old.dispose();
    }
    _foamSprites = sprites;
    notifyListeners();
  }

  /// Спрайт пены номер [seed]: комья внахлёст — снизу шире, сверху мельче,
  /// край размыт; внутри — тёплый белый и поверх кусок пены ванны (её
  /// объём, тени между комьями, искорки), сверху чуть светлее.
  static Future<ui.Image> _foamSprite(ui.Image src, Rect window, int seed) {
    final rnd = math.Random(seed * 7919 + 17);
    double j(double a) => (rnd.nextDouble() - 0.5) * 2 * a;
    const size = foamSpriteSize;
    final bounds = Offset.zero & size;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, bounds);
    c.saveLayer(bounds, Paint());
    final mask = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5);
    // нижний ряд — три кома, верхний — один-два; середина сплошная
    final lumps = <(Offset, double, double)>[
      (Offset(54 + j(5), 82 + j(3)), 34 + j(3), 27 + j(2)),
      (Offset(96 + j(6), 80 + j(3)), 38 + j(3), 30 + j(2)),
      (Offset(138 + j(5), 83 + j(3)), 33 + j(3), 26 + j(2)),
      (Offset(80 + j(8), 56 + j(4)), 30 + j(3), 26 + j(2)),
      if (seed.isEven) (Offset(118 + j(6), 60 + j(4)), 25 + j(3), 22 + j(2)),
    ];
    for (final (at, rx, ry) in lumps) {
      c.drawOval(
        Rect.fromCenter(center: at, width: rx * 2, height: ry * 2),
        mask,
      );
    }
    c.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..color = const Color(0xFFFBF7F2),
    );
    // кусок пены ванны: то же зерно и те же тени, что у пены на борту
    final sh = math.min(
      window.height,
      window.width * (0.3 + 0.08 * rnd.nextDouble()) / 1.5,
    );
    final sw = sh * 1.5;
    final sx = window.left + rnd.nextDouble() * math.max(0, window.width - sw);
    final sy = window.top + rnd.nextDouble() * math.max(0, window.height - sh);
    c.drawImageRect(
      src,
      Rect.fromLTWH(sx, sy, sw, sh),
      bounds,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..filterQuality = FilterQuality.medium,
    );
    // объём: сверху светлее, снизу — мягкая тень, как у комьев на борту
    c.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x24806F80)],
          const [0.0, 0.5, 1.0],
        ),
    );
    c.restore();
    return rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _foamSprites) {
      s.dispose();
    }
    _foamSprites = const [];
    _foamSource?.dispose();
    _foamSource = null;
    super.dispose();
  }

  final List<BathBubble> _bubbles = [];
  final List<BathPop> _pops = [];
  final List<BathDrop> _drops = [];
  final List<BathFoamPuff> _foamPuffs = [];
  final List<BathPuff> _puffs = [];
  final List<BathSpark> _sparks = [];
  BathCloud? _cloud;

  bool get idle =>
      _bubbles.isEmpty &&
      _pops.isEmpty &&
      _drops.isEmpty &&
      _foamPuffs.isEmpty &&
      _puffs.isEmpty &&
      _sparks.isEmpty &&
      _cloud == null;

  /// Долгое облако сейчас — для проверок.
  BathCloud? get cloudNow => _cloud;

  /// Искорки сейчас (и те, что ещё ждут своей секунды) — для проверок.
  List<BathSpark> get sparksNow => List.unmodifiable(_sparks);

  /// Пузыри, вспышки лопнувших и клубы пены сейчас — для проверок.
  List<BathBubble> get bubblesNow => List.unmodifiable(_bubbles);
  List<BathPop> get popsNow => List.unmodifiable(_pops);
  List<BathFoamPuff> get foamNow => List.unmodifiable(_foamPuffs);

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
        BathPuff(
          c + Offset(math.cos(a) * w * k, math.sin(a) * h * k),
          size * (0.13 + random.nextDouble() * 0.07),
          up: up,
          hold: hold,
          down: down,
        ),
      );
    }
    _puffs.add(BathPuff(c, size * 0.24, up: up, hold: hold, down: down));
  }

  /// Долгое облако пара с серединой [c] и полуосями [w] × [h] (px сцены).
  /// Плотность и расход ведёт сцена ([BathCloud.level],
  /// [BathCloud.spread]); убрать — [clearCloud].
  BathCloud cloud(Offset c, {required double w, required double h}) =>
      _cloud = BathCloud(c, w, h, random);

  /// Облако из заданных клубов ([BathCloud.puffs]): середина [c], полуоси
  /// [w] × [h], клубы — середина и радиус, px сцены.
  BathCloud cloudOf(
    Offset c, {
    required double w,
    required double h,
    required List<(Offset, double)> puffs,
  }) => _cloud = BathCloud.puffs(c, w, h, puffs, random);

  void clearCloud() => _cloud = null;

  /// Искорка в точке [at] радиусом [r] (px сцены) — вспыхнет через [delay]
  /// с и проживёт [life] с.
  void spark(Offset at, {required double r, double delay = 0, double? life}) {
    if (_sparks.length >= maxSparks) return;
    _sparks.add(
      BathSpark(
        at,
        r,
        life ?? 0.8 + random.nextDouble() * 0.5,
        (random.nextDouble() - 0.5) * 0.5,
        delay,
      ),
    );
  }

  /// Размер пузыря: 0 — мелкий, 1 — средний, 2 — большой, по долям
  /// [bubbleSizes].
  int _pickSize() {
    var u = random.nextDouble();
    for (var i = 0; i < bubbleSizes.length; i++) {
      u -= bubbleSizes[i].share;
      if (u <= 0) return i;
    }
    return bubbleSizes.length - 1;
  }

  /// Пузырь из точки [from] (или из полосы пены [foam]) размера [size] (0 —
  /// мелкий, 1 — средний, 2 — большой; `null` — случайно по долям
  /// [bubbleSizes]). Всплывает и уходит наружу от мордочки, покачиваясь не
  /// шире [bubbleMaxSway]; к мордочке [face] не подходит: точку, из которой
  /// он зашёл бы на неё, сцена сдвигает наружу. Мелкие всплывают быстро и
  /// лопаются скоро, большие поднимаются медленнее и выше. [boost] —
  /// во сколько раз быстрее всплывает (всплеск, когда открывается шторка).
  ///
  /// [low] — мелкий пузырик выпрыгивает из пены и лопается невысоко: у
  /// подбородка (в щели открывающейся шторки) он остаётся на месте, если
  /// до конца жизни не поднимется до низа мордочки, — жизнь укорачивается;
  /// места не хватает — сдвигается наружу, как все.
  void bubble({Offset? from, int? size, bool low = false, double boost = 1}) {
    final bands = foam;
    if (from == null && bands == null) return;
    if (_bubbles.length >= maxBubbles) return;
    var p =
        from ??
        () {
          final band = bands![random.nextInt(bands.length)];
          return Offset(
            band.left + random.nextDouble() * band.width,
            band.top + random.nextDouble() * band.height,
          );
        }();
    final kind = low
        ? 0
        : (size ?? _pickSize()).clamp(0, bubbleSizes.length - 1);
    final range = bubbleSizes[kind];
    final r =
        (range.from + random.nextDouble() * (range.to - range.from)) * unit;
    final out = p.dx < centre ? -1.0 : 1.0;
    var (rise, drift, life) = low
        ? (
            16 + random.nextDouble() * 14,
            random.nextDouble() * 10,
            0.45 + random.nextDouble() * 0.4,
          )
        : switch (kind) {
            0 => (
              55 + random.nextDouble() * 35,
              random.nextDouble() * 14,
              0.9 + random.nextDouble() * 0.9,
            ),
            1 => (
              42 + random.nextDouble() * 22,
              random.nextDouble() * 12,
              1.6 + random.nextDouble() * 1.2,
            ),
            _ => (
              36 + random.nextDouble() * 16,
              random.nextDouble() * 10,
              2.8 + random.nextDouble() * 1.2,
            ),
          };
    rise *= boost;
    final f = face;
    var keep = false;
    if (low && f != null) {
      // под мордочкой: до конца жизни не выше её низа
      final room = (p.dy - r - f.bottom) / (rise * unit);
      if (room >= 0.3) {
        life = math.min(life, room);
        keep = true;
      }
    }
    if (!keep && f != null && p.dy + r > f.top) {
      // кольцо и покачивание не доходят до мордочки
      final gap = r + bubbleMaxSway * unit;
      if (out < 0) {
        p = Offset(math.min(p.dx, f.left - gap), p.dy);
      } else {
        p = Offset(math.max(p.dx, f.right + gap), p.dy);
      }
    }
    _bubbles.add(
      BathBubble(
        p,
        Offset(out * drift * unit, -rise * unit),
        r,
        life,
        random.nextDouble() * 2 * math.pi,
        tub: behind,
      ),
    );
  }

  /// Клуб пены в точке [at] радиусом [r] (px сцены): взбухнет через
  /// [delay] с, проживёт [life] с и осядет; [front] — над щёткой у бока.
  /// [squash] — приплюснут (пена на ткани), [slide] — сползает, оседая
  /// (px сцены).
  void foamPuff(
    Offset at, {
    required double r,
    double delay = 0,
    double? life,
    bool front = false,
    double squash = 1,
    double slide = 0,
  }) {
    if (_foamPuffs.length >= maxPuffs) return;
    _foamPuffs.add(
      BathFoamPuff(
        at,
        r,
        life ?? 1.6 + random.nextDouble() * 0.8,
        sprite: random.nextInt(foamSpriteCount),
        flip: random.nextBool(),
        phase: random.nextDouble() * 2 * math.pi,
        squash: squash,
        slide: slide,
        delay: delay,
        front: front,
      ),
    );
  }

  /// Лопнуть пузыри, середина которых там, где [hit] (шторка дошла до них).
  void popWhere(bool Function(Offset p) hit) {
    _bubbles.removeWhere((b) {
      if (!hit(b.p)) return false;
      _pop(b);
      return true;
    });
  }

  /// Пузырь лопнул: кольцо вспыхивает, 4–6 капелек разлетаются (у мелких —
  /// 2–3); у мордочки — только наружу.
  void _pop(BathBubble b) {
    _pops.add(BathPop(b.p, b.r, tub: b.tub));
    final big = b.r > 5 * unit;
    final n = big ? 4 + random.nextInt(3) : 2 + random.nextInt(2);
    final f = face;
    final nearFace =
        f != null &&
        b.p.dy + b.r * 2 > f.top &&
        b.p.dx > f.left - b.r * 3 &&
        b.p.dx < f.right + b.r * 3;
    final out = b.p.dx < centre ? -1.0 : 1.0;
    final a0 = random.nextDouble() * 2 * math.pi;
    for (var i = 0; i < n && _drops.length < maxDrops; i++) {
      final a = a0 + i / n * 2 * math.pi + (random.nextDouble() - 0.5) * 0.6;
      final speed = (50 + random.nextDouble() * 70) * unit * (big ? 1.2 : 0.8);
      var v = Offset(math.cos(a), math.sin(a)) * speed;
      if (nearFace) v = Offset(out * v.dx.abs(), v.dy);
      _drops.add(
        BathDrop(
          b.p + Offset(math.cos(a), math.sin(a)) * b.r * 0.8,
          v,
          (0.7 + random.nextDouble() * 0.6) * unit,
          0.22 + random.nextDouble() * 0.12,
          tub: b.tub,
        ),
      );
    }
  }

  /// Брызги из точки [at]: [count] капель в сторону [side] (−1 — влево).
  /// [wide] — отряхивание: капли летят шире и не только вверх.
  void splash(Offset at, {int count = 3, double side = 0, bool wide = false}) {
    for (var i = 0; i < count && _drops.length < maxDrops; i++) {
      final dir = side == 0 ? (random.nextBool() ? 1.0 : -1.0) : side;
      _drops.add(
        BathDrop(
          at,
          wide
              ? Offset(
                  dir * (140 + random.nextDouble() * 240) * unit,
                  -(40 + random.nextDouble() * 300) * unit,
                )
              : Offset(
                  dir * (90 + random.nextDouble() * 170) * unit,
                  -(150 + random.nextDouble() * 220) * unit,
                ),
          (2.2 + random.nextDouble() * 2.6) * unit,
          0.55 + random.nextDouble() * 0.35,
          tub: behind,
        ),
      );
    }
  }

  /// Кадр вперёд; [on] = false («убрать анимацию») — частиц нет.
  void step(double dt, bool on) {
    if (!on) {
      if (!idle) {
        _bubbles.clear();
        _pops.clear();
        _drops.clear();
        _foamPuffs.clear();
        _puffs.clear();
        _sparks.clear();
        _cloud = null;
        notifyListeners();
      }
      return;
    }
    if (idle) return;
    for (final b in _bubbles) {
      b.age += dt;
      final sway = math.sin(b.phase + b.age * _swayRate) * _swaySpeed * unit;
      b.p += Offset(b.v.dx * dt + sway * dt, b.v.dy * dt);
      // воздух тормозит: подъём чуть замедляется
      b.v = Offset(b.v.dx, b.v.dy * (1 - 0.18 * dt));
    }
    _bubbles.removeWhere((b) {
      if (b.age < b.life) return false;
      _pop(b);
      return true;
    });
    for (final p in _pops) {
      p.age += dt;
    }
    _pops.removeWhere((p) => p.age >= BathPop.life);
    for (final d in _drops) {
      d.age += dt;
      d.v += Offset(0, 900 * unit * dt);
      d.p += d.v * dt;
    }
    _drops.removeWhere((d) => d.age >= d.life);
    for (final f in _foamPuffs) {
      f.age += dt;
    }
    _foamPuffs.removeWhere((f) => f.age >= f.life);
    for (final p in _puffs) {
      p.age += dt;
    }
    _puffs.removeWhere((p) => p.age >= p.life);
    for (final s in _sparks) {
      s.age += dt;
    }
    _sparks.removeWhere((s) => s.age >= s.life);
    _cloud?.age += dt;
    notifyListeners();
  }

  void paint(Canvas canvas, {BathFxLayer layer = BathFxLayer.all}) {
    if (layer != BathFxLayer.air && layer != BathFxLayer.tub) {
      for (final f in _foamPuffs) {
        final mine = switch (layer) {
          BathFxLayer.foam => !f.front,
          BathFxLayer.surface => f.front,
          _ => true,
        };
        if (mine) _paintFoamPuff(canvas, f);
      }
    }
    if (layer == BathFxLayer.foam || layer == BathFxLayer.surface) return;
    // из ванны — в слое под шторкой, остальное — над комнатой
    bool mine(bool tub) =>
        layer == BathFxLayer.all || (layer == BathFxLayer.tub) == tub;
    for (final b in _bubbles) {
      if (mine(b.tub)) _paintBubble(canvas, b);
    }
    for (final p in _pops) {
      if (mine(p.tub)) _paintPop(canvas, p);
    }
    for (final d in _drops) {
      if (mine(d.tub)) _paintDrop(canvas, d);
    }
    if (layer == BathFxLayer.tub) return;
    for (final p in _puffs) {
      _paintPuff(canvas, p);
    }
    final cloud = _cloud;
    if (cloud != null) _paintCloud(canvas, cloud);
    for (final s in _sparks) {
      _paintSpark(canvas, s);
    }
  }

  /// Радужная плёнка по кромке пузыря: розовый, золотой, мятный, голубой,
  /// сиреневый — бледно, как у настоящего мыльного пузыря.
  static const List<Color> _film = [
    Color(0xFFFFAAD7),
    Color(0xFFFFE8A0),
    Color(0xFFAAFAD7),
    Color(0xFFA5D7FF),
    Color(0xFFCDAFFF),
    Color(0xFFFFAAD7),
  ];
  static const List<double> _filmStops = [0, 0.2, 0.4, 0.6, 0.8, 1];

  void _paintBubble(Canvas canvas, BathBubble b) {
    // появляется за 0,2 с; не тает — в конце лопается ([BathPop])
    final grow = Curves.easeOut.transform((b.age / 0.2).clamp(0.0, 1.0));
    final a = grow;
    if (a <= 0) return;
    final r = b.r * (0.55 + 0.45 * grow);
    // большой пузырь чуть колышется — плёнка мягкая
    final w = b.r > 9 * unit ? 0.045 * math.sin(b.age * 8.5 + b.phase) : 0.0;
    canvas
      ..save()
      ..translate(b.p.dx, b.p.dy)
      ..scale(1 + w, 1 - w);
    // середина прозрачная, к кромке плёнка светлеет
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          r,
          [
            Color.fromRGBO(255, 255, 255, 0.02 * a),
            Color.fromRGBO(215, 235, 255, 0.07 * a),
            Color.fromRGBO(238, 247, 255, 0.26 * a),
            Color.fromRGBO(255, 255, 255, 0.72 * a),
          ],
          const [0.0, 0.66, 0.88, 1.0],
        ),
    );
    if (r >= 3.5 * unit) {
      // радужная кромка — переливается, пока пузырь летит
      canvas.drawCircle(
        Offset.zero,
        r * 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, r * 0.14)
          ..shader = ui.Gradient.sweep(
            Offset.zero,
            [for (final c in _film) c.withValues(alpha: 0.5 * a)],
            _filmStops,
            TileMode.clamp,
            0,
            2 * math.pi,
            Matrix4.rotationZ(b.phase + b.age * 1.4).storage,
          ),
      );
    }
    // блик слева сверху и отражение справа снизу
    canvas
      ..save()
      ..translate(-r * 0.38, -r * 0.42)
      ..rotate(-0.75)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 0.46, height: r * 0.26),
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.88 * a),
      )
      ..restore();
    canvas.drawCircle(
      Offset(r * 0.42, r * 0.46),
      r * 0.1,
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.45 * a),
    );
    canvas.restore();
  }

  void _paintPop(Canvas canvas, BathPop p) {
    final u = (p.age / BathPop.life).clamp(0.0, 1.0);
    final a = math.pow(1 - u, 1.5).toDouble();
    if (a <= 0) return;
    final r = p.r * (1 + 0.6 * Curves.easeOut.transform(u));
    canvas.drawCircle(
      p.c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, p.r * 0.16 * (1 - u))
        ..color = Color.fromRGBO(255, 255, 255, 0.8 * a),
    );
  }

  /// Где клуб пены на сцене сейчас: прямоугольник спрайта (низ комьев —
  /// у точки клуба, чуть ниже середины) и сила 0…1. Взбухая, растёт снизу
  /// вверх; дышит (чуть шире — чуть ниже); оседая, расплывается вширь,
  /// становится ниже, сползает на [BathFoamPuff.slide] и тает.
  static (Rect, double)? foamRect(BathFoamPuff f) {
    final (a, grow, sink) = f.look;
    if (a <= 0) return null;
    final settle = (sink / 0.35).clamp(0.0, 1.0);
    final swell = f.age < BathFoamPuff.swell ? grow : 1.0;
    final breathe = 0.035 * math.sin(f.age * 4.6 + f.phase);
    final w = f.r * 2.7 * swell * (1 + breathe) * (1 + 0.12 * settle);
    final h =
        w /
        (foamSpriteSize.width / foamSpriteSize.height) *
        f.squash *
        (1 - 2 * breathe) *
        (1 - 0.35 * settle);
    final foot =
        f.c + Offset(0, f.r * 0.45 + sink * f.r * 0.5 + f.slide * settle);
    return (
      Rect.fromLTRB(
        foot.dx - w / 2,
        foot.dy - h * _spriteFoot,
        foot.dx + w / 2,
        foot.dy + h * (1 - _spriteFoot),
      ),
      a,
    );
  }

  void _paintFoamPuff(Canvas canvas, BathFoamPuff f) {
    final placed = foamRect(f);
    if (placed == null) return;
    final (dst, a) = placed;
    final sprites = _foamSprites;
    if (sprites.isNotEmpty) {
      final img = sprites[f.sprite % sprites.length];
      canvas.save();
      if (f.flip) {
        canvas
          ..translate(dst.center.dx, 0)
          ..scale(-1, 1)
          ..translate(-dst.center.dx, 0);
      }
      canvas
        ..drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          dst,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, a),
        )
        ..restore();
      return;
    }
    // спрайтов ещё нет — мягкие комья без контура, тем же силуэтом
    final paint = Paint()
      ..color = Color.fromRGBO(250, 246, 241, a)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, dst.width * 0.04);
    final u = dst.width / foamSpriteSize.width;
    final v = dst.height / foamSpriteSize.height;
    for (final (x, y, rx, ry) in const [
      (54.0, 82.0, 34.0, 27.0),
      (96.0, 80.0, 38.0, 30.0),
      (138.0, 83.0, 33.0, 26.0),
      (82.0, 57.0, 30.0, 26.0),
    ]) {
      final cx = f.flip ? foamSpriteSize.width - x : x;
      canvas.drawOval(
        Rect.fromCenter(
          center: dst.topLeft + Offset(cx * u, y * v),
          width: rx * 2 * u,
          height: ry * 2 * v,
        ),
        paint,
      );
    }
  }

  void _paintDrop(Canvas canvas, BathDrop d) {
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

  void _paintPuff(Canvas canvas, BathPuff p) {
    final (a, grow) = p.look;
    if (a <= 0) return;
    _paintSteam(canvas, p.c, p.r * grow, a);
  }

  /// Один клуб пара: белый круг, тающий к краю. [dense] — клуб долгого
  /// облака: под ним идёт смена, тело сквозь него почти не видно.
  void _paintSteam(
    Canvas canvas,
    Offset c,
    double r,
    double a, {
    bool dense = false,
  }) {
    final (core, mid) = dense ? (0.92, 0.6) : (0.62, 0.32);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [
            Color.fromRGBO(255, 255, 255, core * a),
            Color.fromRGBO(248, 252, 255, mid * a),
            const Color.fromRGBO(255, 255, 255, 0),
          ],
          const [0.0, 0.55, 1.0],
        ),
    );
  }

  void _paintCloud(Canvas canvas, BathCloud cloud) {
    final a = cloud.level.clamp(0.0, 1.0);
    if (a <= 0) return;
    final size = math.max(cloud.w, cloud.h);
    // нарастает из середины; расходясь, клубы растут и чуть всплывают
    final grow = (0.6 + 0.4 * a) * (1 + 0.25 * cloud.spread);
    final lift = Offset(0, -0.12 * cloud.h * cloud.spread);
    final beat = 2 * math.pi * cloud.age / BathCloud.boil;
    if (cloud.core > 0) {
      _paintSteam(
        canvas,
        cloud.c + lift,
        size * cloud.core * grow,
        a,
        dense: true,
      );
    }
    for (final lobe in cloud.lobes) {
      final breathe = 1 + 0.04 * math.sin(beat + lobe.phase);
      _paintSteam(
        canvas,
        cloud.c +
            lift +
            Offset(
              math.cos(lobe.angle) * cloud.w * lobe.reach,
              math.sin(lobe.angle) * cloud.h * lobe.reach,
            ),
        size * lobe.size * grow * breathe,
        a,
        dense: true,
      );
    }
  }

  void _paintSpark(Canvas canvas, BathSpark s) {
    if (s.age <= 0) return;
    // вспыхивает за 0,18 с, гаснет последние 0,35 с, между — мерцает
    final rise = Curves.easeOut.transform((s.age / 0.18).clamp(0.0, 1.0));
    final a = rise * ((s.life - s.age) / 0.35).clamp(0.0, 1.0);
    if (a <= 0) return;
    final r = s.r * (0.5 + 0.5 * rise) * (1 + 0.1 * math.sin(s.age * 14));
    canvas.drawCircle(
      s.p,
      r * 2.2,
      Paint()
        ..shader = ui.Gradient.radial(s.p, r * 2.2, [
          Color.fromRGBO(255, 252, 225, 0.5 * a),
          const Color.fromRGBO(255, 252, 225, 0),
        ]),
    );
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final ray = i.isEven ? r : r * 0.22;
      final angle = i * math.pi / 4 - math.pi / 2 + s.spin;
      final p = s.p + Offset(math.cos(angle), math.sin(angle)) * ray;
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = Color.fromRGBO(255, 255, 255, a));
  }
}

/// Рисует [BathFx] — весь или один слой ([BathFxLayer]); перерисовка — по
/// её тику, без пересборки сцены.
class BathFxPainter extends CustomPainter {
  BathFxPainter(this.fx, {this.layer = BathFxLayer.all}) : super(repaint: fx);

  final BathFx fx;
  final BathFxLayer layer;

  @override
  void paint(Canvas canvas, Size size) => fx.paint(canvas, layer: layer);

  @override
  bool shouldRepaint(BathFxPainter old) => old.fx != fx || old.layer != layer;
}
