import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Где лежат картинки шторки и её кольца — доли кадра комнаты 941 × 1672
/// (печатает инструмент нарезки ванной).
class BathCurtainSpec {
  const BathCurtainSpec({
    required this.rodAsset,
    required this.leftAsset,
    required this.rightAsset,
    required this.rod,
    required this.left,
    required this.right,
    required this.leftRings,
    required this.rightRings,
    required this.ringWidth,
    required this.stopLeft,
    required this.stopRight,
  });

  final String rodAsset;
  final String leftAsset;
  final String rightAsset;

  /// Штанга с наконечниками, левая и правая половинки (кольца — в
  /// картинках половинок, сверху).
  final Rect rod;
  final Rect left;
  final Rect right;

  /// Середины колец — доли ширины своей половинки, от левого края картинки.
  final List<double> leftRings;
  final List<double> rightRings;

  /// Ширина кольца, доля ширины кадра.
  final double ringWidth;

  /// Докуда собираются кольца: внутренние концы штанги у наконечников,
  /// доли ширины кадра.
  final double stopLeft;
  final double stopRight;
}

/// Шторка ванной из двух половинок (заказчик 03.12).
///
/// «Она цельная, а раздвигается с середины — как такое может быть?» —
/// поэтому две половинки, каждая на своих кольцах; левая заходит на правую
/// внахлёст, у обеих подшитый край, на правую падает тень кромки левой.
///
/// Как открывается ([open] = 1): кольца едут по штанге к стенам. Тянут за
/// кромку — первыми трогаются кольца у середины, собираются друг к другу и
/// уже вместе подталкивают следующие; у стены остаётся пачка колец. Само
/// кольцо не тянется: картинка у кольца переносится целиком, сжимается
/// только ткань между кольцами — она уходит складкой (одна волна между
/// двумя кольцами: гребень светлее, ложбина темнее, тем глубже, чем сильнее
/// собрано), подол волнится. Низ отстаёт от верха ([lag] на всю высоту),
/// после остановки шторка докачивается и успокаивается, как балдахин над
/// колыбелью ([swayHz], [swayDamp]); кольца — с лёгкой инерцией.
///
/// Слои снизу вверх: правая половинка → левая → тень кромки → штанга.
/// Касаний не ловит.
class BathCurtain extends StatefulWidget {
  const BathCurtain({
    super.key,
    required this.spec,
    required this.frame,
    this.open = 0,
    this.duration = openTime,
  });

  final BathCurtainSpec spec;

  /// Кадр комнаты на сцене (941 × 1672 в своих координатах).
  final Rect frame;

  /// 0 — закрыта, 1 — открыта. Меняется — шторка едет за [duration].
  final double open;
  final double duration;

  /// Полное открытие или закрытие, с.
  static const double openTime = 1.3;

  /// Низ отстаёт от верха на столько, с.
  static const double lag = 0.16;

  /// Докачивание после остановки: частота и затухание.
  static const double swayHz = 1.15;
  static const double swayDamp = 0.16;

  /// Сколько px кадра уходит в сторону подол на самом сильном толчке.
  static const double swayMax = 9;

  /// Шаг собранных колец — доля ширины кольца.
  static const double bunchGap = 1.12;

  /// Где кольцо при открытии [p] (0…1) — px кадра; только расчёт, без
  /// инерции и сетки — для проверок и для отставания низа.
  static List<double> ringsAt(
    BathCurtainSpec spec,
    double p, {
    required bool leftPanel,
  }) {
    final rings = leftPanel ? spec.leftRings : spec.rightRings;
    final rect = leftPanel ? spec.left : spec.right;
    final n = rings.length;
    final w = spec.ringWidth * 941 * bunchGap;
    final closed = [for (final u in rings) (rect.left + u * rect.width) * 941];
    if (leftPanel) {
      // ведущее кольцо — последнее (у середины), едет к левой стене
      final stop = spec.stopLeft * 941 + spec.ringWidth * 941 / 2;
      final open = [for (var i = 0; i < n; i++) stop + i * w];
      final lead = closed[n - 1] + (open[n - 1] - closed[n - 1]) * p;
      return [
        for (var i = 0; i < n - 1; i++)
          math.max(open[i], _smin(closed[i], lead - (n - 1 - i) * w, 2.5)),
        lead,
      ];
    }
    final stop = spec.stopRight * 941 - spec.ringWidth * 941 / 2;
    final open = [for (var i = 0; i < n; i++) stop - (n - 1 - i) * w];
    final lead = closed[0] + (open[0] - closed[0]) * p;
    return [
      lead,
      for (var i = 1; i < n; i++)
        math.min(open[i], -_smin(-closed[i], -(lead + i * w), 2.5)),
    ];
  }

  /// Мягкий минимум: на стыке «стоит — поехал» нет излома.
  static double _smin(double a, double b, double k) {
    final m = math.min(a, b);
    return m - k * math.log(math.exp((m - a) / k) + math.exp((m - b) / k));
  }

  @override
  State<BathCurtain> createState() => _BathCurtainState();
}

class _BathCurtainState extends State<BathCurtain>
    with SingleTickerProviderStateMixin {
  // Тикер создаётся сразу: ленивый создавался бы в `dispose` у шторки,
  // которая так ни разу и не поехала (закрытая под сценой купания), — а там
  // искать предков уже нельзя.
  late final Ticker _ticker;
  final List<(ImageStream, ImageStreamListener)> _streams = [];
  ui.Image? _rod;
  ui.Image? _left;
  ui.Image? _right;

  double _t = 0;
  Duration _last = Duration.zero;

  // ход открытия: от [_from] к [_to] за [_dur], с [_start]
  double _from = 0;
  double _to = 0;
  double _start = 0;
  double _dur = 1;

  /// Открытие в прошлом — для отставания низа (время, доля).
  final List<(double, double)> _history = [];

  /// Кольца с инерцией: положение и скорость, px кадра.
  late List<double> _lx;
  late List<double> _lv;
  late List<double> _rx;
  late List<double> _rv;

  /// Докачивание подола: отклонение (px кадра) и скорость, по половинке.
  double _swayL = 0, _swayLv = 0, _swayR = 0, _swayRv = 0;
  double _leadL = 0, _leadLv = 0, _leadR = 0, _leadRv = 0;

  bool _still = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _from = _to = widget.open;
    final s = widget.spec;
    _lx = BathCurtain.ringsAt(s, _to, leftPanel: true);
    _rx = BathCurtain.ringsAt(s, _to, leftPanel: false);
    _lv = List.filled(_lx.length, 0);
    _rv = List.filled(_rx.length, 0);
    _leadL = _lx.last;
    _leadR = _rx.first;
    _load(s.rodAsset, (i) => _rod = i);
    _load(s.leftAsset, (i) => _left = i);
    _load(s.rightAsset, (i) => _right = i);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(BathCurtain old) {
    super.didUpdateWidget(old);
    if (widget.open != _to) {
      _from = _progress(_t);
      _to = widget.open;
      _start = _t;
      _dur = math.max(0.2, widget.duration * (_to - _from).abs());
      if (_still) {
        _from = _to;
        _snap();
      } else if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    }
  }

  void _snap() {
    final s = widget.spec;
    _lx = BathCurtain.ringsAt(s, _to, leftPanel: true);
    _rx = BathCurtain.ringsAt(s, _to, leftPanel: false);
    _lv = List.filled(_lx.length, 0);
    _rv = List.filled(_rx.length, 0);
    _swayL = _swayLv = _swayR = _swayRv = 0;
    setState(() {});
  }

  double _progress(double t) {
    final u = ((t - _start) / _dur).clamp(0.0, 1.0);
    return _from + (_to - _from) * Curves.easeInOutCubic.transform(u);
  }

  double _progressAgo(double ago) {
    final at = _t - ago;
    for (var i = _history.length - 1; i >= 0; i--) {
      if (_history[i].$1 <= at) {
        if (i == _history.length - 1) return _history[i].$2;
        final (t0, p0) = _history[i];
        final (t1, p1) = _history[i + 1];
        final k = ((at - t0) / math.max(t1 - t0, 1e-6)).clamp(0.0, 1.0);
        return p0 + (p1 - p0) * k;
      }
    }
    return _history.isEmpty ? _progress(_t) : _history.first.$2;
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      1 / 30,
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
    );
    _last = elapsed;
    if (dt <= 0) return;
    _t += dt;
    final p = _progress(_t);
    _history.add((_t, p));
    while (_history.length > 2 && _history[1].$1 < _t - 0.6) {
      _history.removeAt(0);
    }
    final s = widget.spec;
    // кольца догоняют свои места: пружина почти без колебаний
    void follow(List<double> x, List<double> v, List<double> to) {
      const w = 34.0, z = 0.85;
      for (var i = 0; i < x.length; i++) {
        final a = w * w * (to[i] - x[i]) - 2 * z * w * v[i];
        v[i] += a * dt;
        x[i] += v[i] * dt;
      }
    }

    follow(_lx, _lv, BathCurtain.ringsAt(s, p, leftPanel: true));
    follow(_rx, _rv, BathCurtain.ringsAt(s, p, leftPanel: false));
    // докачивание подола: толчок — ускорение ведущего кольца
    final lvL = (_lx.last - _leadL) / dt;
    final lvR = (_rx.first - _leadR) / dt;
    final accL = (lvL - _leadLv) / dt, accR = (lvR - _leadRv) / dt;
    _leadL = _lx.last;
    _leadLv = lvL;
    _leadR = _rx.first;
    _leadRv = lvR;
    const om = 2 * math.pi * BathCurtain.swayHz;
    const ze = BathCurtain.swayDamp;
    void osc(
      double acc,
      void Function(double x, double v) set,
      double x,
      double v,
    ) {
      final a = -om * om * x - 2 * ze * om * v - acc * 0.012;
      v += a * dt;
      x += v * dt;
      x = x.clamp(-BathCurtain.swayMax, BathCurtain.swayMax);
      set(x, v);
    }

    osc(
      accL,
      (x, v) {
        _swayL = x;
        _swayLv = v;
      },
      _swayL,
      _swayLv,
    );
    osc(
      accR,
      (x, v) {
        _swayR = x;
        _swayRv = v;
      },
      _swayR,
      _swayRv,
    );
    final moving = _t - _start < _dur + BathCurtain.lag + 0.1;
    final settled =
        !moving &&
        _swayL.abs() < 0.05 &&
        _swayR.abs() < 0.05 &&
        _swayLv.abs() < 0.1 &&
        _swayRv.abs() < 0.1;
    setState(() {});
    if (settled) _ticker.stop();
  }

  @override
  void dispose() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rod = _rod, left = _left, right = _right;
    if (rod == null || left == null || right == null) {
      return const SizedBox.shrink();
    }
    final s = widget.spec;
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _CurtainPainter(
          spec: s,
          frame: widget.frame,
          rod: rod,
          left: left,
          right: right,
          leftRings: List.of(_lx),
          rightRings: List.of(_rx),
          leftLow: BathCurtain.ringsAt(
            s,
            _progressAgo(BathCurtain.lag),
            leftPanel: true,
          ),
          rightLow: BathCurtain.ringsAt(
            s,
            _progressAgo(BathCurtain.lag),
            leftPanel: false,
          ),
          swayL: _swayL,
          swayR: _swayR,
        ),
      ),
    );
  }
}

class _CurtainPainter extends CustomPainter {
  _CurtainPainter({
    required this.spec,
    required this.frame,
    required this.rod,
    required this.left,
    required this.right,
    required this.leftRings,
    required this.rightRings,
    required this.leftLow,
    required this.rightLow,
    required this.swayL,
    required this.swayR,
  });

  final BathCurtainSpec spec;
  final Rect frame;
  final ui.Image rod, left, right;
  final List<double> leftRings, rightRings, leftLow, rightLow;
  final double swayL, swayR;

  static const int rows = 28;
  static const int colsPerGap = 8;

  /// px кадра → px сцены.
  Offset _p(double x, double y) => Offset(
    frame.left + x / 941 * frame.width,
    frame.top + y / 1672 * frame.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    _panel(
      canvas,
      right,
      spec.right,
      spec.rightRings,
      rightRings,
      rightLow,
      swayR,
      leftPanel: false,
    );
    _panel(
      canvas,
      left,
      spec.left,
      spec.leftRings,
      leftRings,
      leftLow,
      swayL,
      leftPanel: true,
    );
    _edgeShadow(canvas);
    final r = spec.rod;
    canvas.drawImageRect(
      rod,
      Rect.fromLTWH(0, 0, rod.width.toDouble(), rod.height.toDouble()),
      Rect.fromPoints(
        _p(r.left * 941, r.top * 1672),
        _p(r.right * 941, r.bottom * 1672),
      ),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  /// Верх половинки: x кадра для доли u ширины картинки, по местам колец.
  /// У кольца картинка переносится целиком (±половина кольца), между
  /// кольцами ткань сжимается равномерно; край у стены — за первым
  /// кольцом в той же мере, кромка у середины — за последним целиком.
  static double _xAt(
    double u,
    Rect rect,
    List<double> ringsU,
    List<double> ringsX,
    double halfU,
  ) {
    final w = rect.width * 941;
    final n = ringsU.length;
    // опорные точки (u, x): края колец
    final us = <double>[];
    final xs = <double>[];
    for (var i = 0; i < n; i++) {
      us
        ..add(ringsU[i] - halfU)
        ..add(ringsU[i] + halfU);
      xs
        ..add(ringsX[i] - halfU * w)
        ..add(ringsX[i] + halfU * w);
    }
    if (u <= us.first) {
      // от края картинки до первого кольца — сжатие как в первом промежутке
      final k = n > 1
          ? ((xs[2] - xs[1]) / ((us[2] - us[1]) * w)).clamp(0.05, 1.0)
          : 1.0;
      return xs.first - (us.first - u) * w * k;
    }
    if (u >= us.last) {
      final k = n > 1
          ? ((xs[xs.length - 2] - xs[xs.length - 3]) /
                    ((us[us.length - 2] - us[us.length - 3]) * w))
                .clamp(0.05, 1.0)
          : 1.0;
      return xs.last + (u - us.last) * w * k;
    }
    for (var j = 0; j < us.length - 1; j++) {
      if (u <= us[j + 1]) {
        final t = (u - us[j]) / math.max(us[j + 1] - us[j], 1e-9);
        return xs[j] + (xs[j + 1] - xs[j]) * t;
      }
    }
    return xs.last;
  }

  void _panel(
    Canvas canvas,
    ui.Image img,
    Rect rect,
    List<double> ringsU,
    List<double> ringsTop,
    List<double> ringsLow,
    double sway, {
    required bool leftPanel,
  }) {
    final halfU = spec.ringWidth / rect.width / 2;
    final n = ringsU.length;
    // столбцы сетки: края картинки, края колец и по [colsPerGap] между ними
    final cuts = <double>[0];
    for (var i = 0; i < n; i++) {
      cuts
        ..add((ringsU[i] - halfU).clamp(0.0, 1.0))
        ..add((ringsU[i] + halfU).clamp(0.0, 1.0));
    }
    cuts.add(1);
    final us = <double>[];
    for (var j = 0; j < cuts.length - 1; j++) {
      final a = cuts[j], b = cuts[j + 1];
      final ring = j.isOdd; // промежуток внутри кольца
      final k = ring ? 1 : colsPerGap;
      for (var c = 0; c < k; c++) {
        us.add(a + (b - a) * c / k);
      }
    }
    us.add(1);
    final cols = us.length;
    // сжатие и фаза складки по столбцу (по верху)
    final w = rect.width * 941;
    final top = rect.top * 1672, h = rect.height * 1672;
    final xTop = [for (final u in us) _xAt(u, rect, ringsU, ringsTop, halfU)];
    final xLow = [for (final u in us) _xAt(u, rect, ringsU, ringsLow, halfU)];
    final comp = List<double>.filled(cols, 1);
    final phase = List<double>.filled(cols, 0);
    for (var c = 0; c < cols; c++) {
      final a = math.max(c - 1, 0), b = math.min(c + 1, cols - 1);
      final du = (us[b] - us[a]) * w;
      comp[c] = du > 1e-6 ? ((xTop[b] - xTop[a]) / du).clamp(0.05, 1.0) : 1;
      // фаза в промежутке между кольцами: 0 у кольца, 0,5 посередине
      var ph = 0.0;
      for (var i = 0; i < n - 1; i++) {
        final lo = ringsU[i] + halfU, hi = ringsU[i + 1] - halfU;
        if (us[c] >= lo && us[c] <= hi) {
          ph = (us[c] - lo) / math.max(hi - lo, 1e-9);
        }
      }
      phase[c] = ph;
    }
    // тень складки по столбцу: гребень светлее, ложбина темнее; собранная
    // ткань в тени (доля затемнения 0…0,45)
    final dark = List<double>.filled(cols, 0);
    for (var c = 0; c < cols; c++) {
      final fold = 1 - comp[c];
      final valley = 0.5 - 0.5 * math.cos(2 * math.pi * phase[c]);
      final shade = (1 - fold * (0.07 + 0.20 * valley)).clamp(0.55, 1.0);
      dark[c] = 1 - shade;
    }
    // какая доля половинки ездит: у стены — нет, у кромки — вся
    final positions = <Offset>[];
    final tex = <Offset>[];
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      final lagK = math.pow(v, 1.15).toDouble();
      final swing = math.pow(v, 1.6).toDouble();
      for (var c = 0; c < cols; c++) {
        final u = us[c];
        final ride = leftPanel ? u : 1 - u;
        var x = xTop[c] + (xLow[c] - xTop[c]) * lagK + sway * swing * ride;
        // подол волной там, где ткань собрана
        final fold = 1 - comp[c];
        final y =
            top +
            v * h +
            fold * 4.0 * math.sin(2 * math.pi * phase[c]) * math.pow(v, 6);
        x += fold * 1.5 * math.sin(2 * math.pi * phase[c]) * v;
        positions.add(_p(x, y));
        tex.add(Offset(u * img.width, v * img.height));
      }
    }
    final idx = <int>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final a = r * cols + c;
        idx.addAll([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols]);
      }
    }
    // Ткань — сеткой ровно как одеяло во «Сне», балдахин колыбели и кухня
    // (srcOver, без цвета вершин). Тень складок — отдельным слоем поверх
    // ткани (srcATop: только там, где ткань), а не цветом вершин с
    // BlendMode.modulate: так в Safari на iPhone (CanvasKit, WebGL) ткань
    // рисовалась полосами и треугольниками, закрытая шторка — серым
    // полотном (заказчик 05.12, снимки IMG_3364–3365). В Chromium обе
    // записи совпадали, поэтому на стенде этого не было видно.
    var bounds = Rect.fromPoints(positions.first, positions.first);
    for (final p in positions) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
    }
    canvas.saveLayer(bounds.inflate(2), Paint());
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..shader = ui.ImageShader(
        img,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
      );
    canvas.drawVertices(
      ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: tex,
        indices: Uint16List.fromList(idx),
      ),
      BlendMode.srcOver,
      paint,
    );
    _foldShade(canvas, positions, cols, dark);
    canvas.restore();
  }

  /// Тень складок поверх ткани: полоса на каждый столбец сетки (вдоль всех
  /// рядов — столбцы наклоняются, пока низ отстаёт), чёрный с долей
  /// [dark] плавно от одного края полосы к другому. srcATop — то же, что
  /// прежний цвет вершин с modulate: цвет ткани × (1 − dark).
  void _foldShade(
    Canvas canvas,
    List<Offset> positions,
    int cols,
    List<double> dark,
  ) {
    final mid = (rows ~/ 2) * cols;
    for (var c = 0; c < cols - 1; c++) {
      final d0 = dark[c], d1 = dark[c + 1];
      if (d0 < 0.004 && d1 < 0.004) continue;
      final a = positions[mid + c], b = positions[mid + c + 1];
      if ((b.dx - a.dx).abs() < 0.05) continue;
      final path = Path()..moveTo(positions[c].dx, positions[c].dy);
      for (var r = 1; r <= rows; r++) {
        final p = positions[r * cols + c];
        path.lineTo(p.dx, p.dy);
      }
      for (var r = rows; r >= 0; r--) {
        final p = positions[r * cols + c + 1];
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          // соседние полосы стыкуются без сглаживания — иначе на стыках
          // светлые нитки (край ткани сглажен самим слоем)
          ..isAntiAlias = false
          ..blendMode = BlendMode.srcATop
          ..shader = ui.Gradient.linear(a, Offset(b.dx, a.dy), [
            Color.fromRGBO(0, 0, 0, d0),
            Color.fromRGBO(0, 0, 0, d1),
          ]),
      );
    }
  }

  /// Тень кромки левой половинки на правой — пока они внахлёст.
  void _edgeShadow(Canvas canvas) {
    final halfU = spec.ringWidth / spec.left.width / 2;
    final edgeL = _xAt(1, spec.left, spec.leftRings, leftRings, halfU);
    final halfR = spec.ringWidth / spec.right.width / 2;
    final edgeR = _xAt(0, spec.right, spec.rightRings, rightRings, halfR);
    final overlap = ((edgeL - edgeR) / 10).clamp(0.0, 1.0);
    if (overlap <= 0) return;
    final top = spec.left.top * 1672 + spec.left.height * 1672 * 0.05;
    final bottom = spec.left.bottom * 1672;
    final a = _p(edgeL, top), b = _p(edgeL + 9, bottom);
    canvas.drawRect(
      Rect.fromPoints(a, b),
      Paint()
        ..shader = ui.Gradient.linear(a, Offset(b.dx, a.dy), [
          Color.fromARGB((46 * overlap).round(), 40, 50, 80),
          const Color.fromARGB(0, 40, 50, 80),
        ]),
    );
  }

  @override
  bool shouldRepaint(_CurtainPainter old) => true;
}
