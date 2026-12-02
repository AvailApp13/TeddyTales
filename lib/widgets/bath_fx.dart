import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Пузырь мыльной пены: всплывает, покачиваясь, и тает.
class BathBubble {
  BathBubble(this.p, this.v, this.r, this.life, this.phase);

  Offset p;
  Offset v;
  final double r;
  final double life;
  final double phase;
  double age = 0;
}

/// Капля: летит дугой и падает.
class BathDrop {
  BathDrop(this.p, this.v, this.r, this.life);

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
    : lobes = [
        for (var i = 0; i < lobeCount; i++)
          (
            angle: i / lobeCount * 2 * math.pi + random.nextDouble() * 0.5,
            reach: 0.3 + random.nextDouble() * 0.5,
            size: 0.4 + random.nextDouble() * 0.16,
            phase: random.nextDouble() * 2 * math.pi,
          ),
      ];

  static const int lobeCount = 12;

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

/// Пар, пузыри, брызги и искорки ванной — одна модель, один тик сцены, без
/// размытия и тяжёлых эффектов: круги с радиальными градиентами. Не больше
/// [maxBubbles] пузырей, [maxDrops] капель и [maxSparks] искорок.
class BathFx extends ChangeNotifier {
  static const int maxBubbles = 40;
  static const int maxDrops = 90;
  static const int maxSparks = 16;

  /// Пузырь: наибольший радиус и наибольший увод к середине (покачивание),
  /// px кадра 941 × 1672.
  static const double bubbleMaxR = 14;
  static const double bubbleMaxSway = 9;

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

  final List<BathBubble> _bubbles = [];
  final List<BathDrop> _drops = [];
  final List<BathPuff> _puffs = [];
  final List<BathSpark> _sparks = [];
  BathCloud? _cloud;

  bool get idle =>
      _bubbles.isEmpty &&
      _drops.isEmpty &&
      _puffs.isEmpty &&
      _sparks.isEmpty &&
      _cloud == null;

  /// Долгое облако сейчас — для проверок.
  BathCloud? get cloudNow => _cloud;

  /// Искорки сейчас (и те, что ещё ждут своей секунды) — для проверок.
  List<BathSpark> get sparksNow => List.unmodifiable(_sparks);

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

  /// Пузырь из пены (или из точки [from] — у лапок). Уплывает вверх и
  /// наружу от мордочки, покачиваясь не шире [bubbleMaxSway].
  void bubble({Offset? from}) {
    final bands = foam;
    if (bands == null) return;
    if (_bubbles.length >= maxBubbles) return;
    final Offset p;
    if (from != null) {
      p = from;
    } else {
      final band = bands[random.nextInt(bands.length)];
      p = Offset(
        band.left + random.nextDouble() * band.width,
        band.top + random.nextDouble() * band.height,
      );
    }
    final out = p.dx < centre ? -1.0 : 1.0;
    _bubbles.add(
      BathBubble(
        p,
        Offset(
          out * random.nextDouble() * 12 * unit,
          -(32 + random.nextDouble() * 34) * unit,
        ),
        (5 + random.nextDouble() * (bubbleMaxR - 5)) * unit,
        2.2 + random.nextDouble() * 1.6,
        random.nextDouble() * 2 * math.pi,
      ),
    );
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
    for (final s in _sparks) {
      s.age += dt;
    }
    _sparks.removeWhere((s) => s.age >= s.life);
    _cloud?.age += dt;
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
    final cloud = _cloud;
    if (cloud != null) _paintCloud(canvas, cloud);
    for (final s in _sparks) {
      _paintSpark(canvas, s);
    }
  }

  void _paintBubble(Canvas canvas, BathBubble b) {
    // появляется за 0,25 с, тает последние 0,6 с
    final grow = (b.age / 0.25).clamp(0.0, 1.0);
    final a = grow * ((b.life - b.age) / 0.6).clamp(0.0, 1.0);
    if (a <= 0) return;
    final r = b.r * (0.7 + 0.3 * grow);
    canvas.drawCircle(
      b.p,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          b.p,
          r,
          [
            Color.fromRGBO(255, 255, 255, 0.05 * a),
            Color.fromRGBO(225, 240, 255, 0.18 * a),
            Color.fromRGBO(255, 255, 255, 0.75 * a),
          ],
          const [0.0, 0.78, 1.0],
        ),
    );
    canvas.drawCircle(
      b.p + Offset(-r * 0.35, -r * 0.38),
      r * 0.22,
      Paint()..color = Color.fromRGBO(255, 255, 255, 0.85 * a),
    );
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
    _paintSteam(canvas, cloud.c + lift, size * 0.78 * grow, a, dense: true);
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

/// Рисует [BathFx]; перерисовка — по её тику, без пересборки сцены.
class BathFxPainter extends CustomPainter {
  BathFxPainter(this.fx) : super(repaint: fx);

  final BathFx fx;

  @override
  void paint(Canvas canvas, Size size) => fx.paint(canvas);

  @override
  bool shouldRepaint(BathFxPainter old) => old.fx != fx;
}
