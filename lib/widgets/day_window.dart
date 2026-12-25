import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Вид за окном игровой — «Двор» (заказчик 08.12, вариант Б), живой.
///
/// Улица посчитана в Blender той же камерой и тем же солнцем, что и комната
/// (`tool/nursery3d/outdoor_yard.py`), и лежит отдельными слоями
/// (`tool/nursery3d/window_pack.py` → `assets/rooms/nursery/window/`).
/// Снизу вверх:
///
///   небо (его альфа — маска стекла) → ореол солнца (складывается со
///   светом, «дышит» 6 с) → облака (плывут вправо, лента без шва) →
///   ласточки (пара раз в 12–20 с) → город (даль и улица) → двор (кусты
///   качаются, забор — нет) → дерево (качается от ствола).
///
/// Слой стоит над стенами и полом, но под мебелью и мишкой; всё, что не
/// стекло, отрезает маска в альфе неба: рама и переплёт комнаты остаются
/// поверх, на стену не вылезает ничего. Статичный кадр вида (облака на
/// месте, ореол в полную силу, дерево в покое) запечён и в картинку комнаты
/// по умолчанию — пока слои грузятся, окно уже такое же.
///
/// Числа — в пикселях кадра 941 × 1672 (паспорт: `docs/nursery3d.md`,
/// «Окно»). Новый вид за окном — те же слои с теми же именами и рамкой,
/// код не меняется.
///
/// Батарея: кадры рисуются не чаще [idleFps] в секунду, пока в окне нет
/// ласточек (ветер и облака медленные), и с частотой экрана только на
/// время их пролёта. Окно есть только в игровой — в других комнатах его
/// нет совсем; в фоне, под закрывающим экраном (TickerMode) и при
/// «уменьшить движение» часы стоят, кадр статичный.
class DayWindow extends StatefulWidget {
  const DayWindow({super.key});

  /// Кадр комнаты, px.
  static const double frameWidth = 941;
  static const double frameHeight = 1672;

  /// Стекло окна: ближний край (u 106,7, v 174,9…743,1) и дальний
  /// (u 220,6, v 269,5…738,2), px кадра — по 3D-камере (`scene.py`).
  static const List<Offset> glass = [
    Offset(106.7, 174.9),
    Offset(220.6, 269.5),
    Offset(220.6, 738.2),
    Offset(106.7, 743.1),
  ];

  /// Рамка слоёв (стекло с запасом на качание дерева), px кадра. Картинки
  /// слоёв — вдвое крупнее ([layerScale]).
  static const Rect layerRect = Rect.fromLTRB(101, 170, 227, 748);
  static const double layerScale = 2;

  /// Лента облаков — во всю ширину кадра (период петли), по высоте —
  /// только где сквозь стекло видно небо, px кадра.
  static const double cloudTop = 176;
  static const double cloudBottom = 578;

  /// Облака плывут вправо, px кадра в секунду.
  static const double cloudSpeed = 0.8;

  /// Ореол солнца: период «дыхания» и прозрачность.
  static const double glowPeriod = 6.0;
  static const double glowMin = 0.64;
  static const double glowMax = 1.0;

  /// Дерево двора: качается от ствола (там, где он уходит в землю).
  static const Offset treePivot = Offset(292, 753);
  static const double treePeriod = 3.6;

  /// Размах у верха кроны, px кадра.
  static const double treeAmp = 2.4;

  /// Верх кроны в кадре — там размах полный.
  static const double treeTop = 338;

  /// Кусты двора: качаются от земли у забора; сам забор (ниже
  /// [bushFenceV]) стоит.
  static const Offset bushPivot = Offset(150, 745);
  static const double bushPeriod = 2.9;
  static const double bushAmp = 0.7;
  static const double bushFenceV = 700;

  /// Ласточки: пара раз в [pairEvery]…[pairEvery] + [pairSpread] с; первая —
  /// через [firstPair] с после входа в игровую.
  static const double pairEvery = 12;
  static const double pairSpread = 8;
  static const double firstPair = 3;

  /// Пролёт одной ласточки, с.
  static const double flight = 1.5;

  /// Кадры взмаха в ленте `swallows.webp`: 6 взмахов и планирование.
  static const int swallowFrames = 7;

  /// Кадров в секунду без ласточек.
  static const double idleFps = 20;

  static const String dir = 'assets/rooms/nursery/window';
  static const String sky = '$dir/sky.webp';
  static const String sunGlow = '$dir/sun_glow.webp';
  static const String clouds = '$dir/clouds.webp';
  static const String swallows = '$dir/swallows.webp';
  static const String town = '$dir/town.webp';
  static const String yard = '$dir/yard.webp';
  static const String tree = '$dir/tree.webp';

  /// Все слои снизу вверх.
  static const List<String> layers = [
    sky,
    sunGlow,
    clouds,
    swallows,
    town,
    yard,
    tree,
  ];

  /// Покачивание дерева в точке (u, v) кадра в момент [t], px кадра.
  static double treeShift(double u, double v, double t) {
    final h = ((treePivot.dy - v) / (treePivot.dy - treeTop)).clamp(0.0, 1.0);
    if (h == 0) return 0;
    final ph = 2 * math.pi * t / treePeriod;
    final main = treeAmp * math.sin(ph) * math.pow(h, 1.3);
    // Трепет листвы: мелкая волна, бегущая по кроне (кратна периоду —
    // кадр через 3,6 с тот же).
    final flutter =
        0.45 *
        math.sin(ph * 2 + u * 0.09 + v * 0.12) *
        math.sin(v * 0.042 - ph) *
        h;
    return main + flutter;
  }

  /// Покачивание кустов двора, px кадра; забор стоит.
  static double bushShift(double u, double v, double t) {
    if (v >= bushFenceV) return 0;
    final h = ((bushPivot.dy - v) / 420).clamp(0.0, 1.2);
    return bushAmp *
        math.sin(2 * math.pi * t / bushPeriod + 1.3) *
        math.pow(h, 1.3);
  }

  /// Прозрачность ореола солнца в момент [t].
  static double glowAt(double t) =>
      (glowMin + glowMax) / 2 +
      (glowMax - glowMin) / 2 * math.sin(2 * math.pi * t / glowPeriod);

  @override
  State<DayWindow> createState() => _DayWindowState();
}

/// Одна ласточка: откуда, куда (px кадра), когда вылетела, сколько летит.
class _Swallow {
  const _Swallow({
    required this.from,
    required this.to,
    required this.born,
    required this.flight,
    required this.size,
    required this.phase,
  });

  final Offset from;
  final Offset to;
  final double born;
  final double flight;

  /// Ширина спрайта, px кадра (размах крыльев — около половины).
  final double size;

  /// Сдвиг фазы взмаха — чтобы пара не махала хором.
  final int phase;
}

class _DayWindowState extends State<DayWindow>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);

  /// Секунды с входа в игровую — часы всего окна.
  final ValueNotifier<double> _time = ValueNotifier(0);
  final List<_Swallow> _birds = [];
  final math.Random _dice = math.Random();
  double _nextPair = DayWindow.firstPair;
  double _lastFrame = -1;
  bool _still = false;

  final Map<String, ImageInfo> _images = {};
  final List<(ImageStream, ImageStreamListener)> _streams = [];
  final Map<String, ImageShader> _shaders = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_streams.isEmpty) _resolve();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still && (_ticker.isActive || still)) return;
    _still = still;
    if (still) {
      _ticker.stop();
      _birds.clear();
      _time.value = 0;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _resolve() {
    final config = createLocalImageConfiguration(context);
    for (final path in DayWindow.layers) {
      final stream = AssetImage(path).resolve(config);
      final listener = ImageStreamListener((info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        _images.remove(path)?.dispose();
        _shaders.remove(path);
        _images[path] = info;
        setState(() {});
      }, onError: (_, _) {});
      stream.addListener(listener);
      _streams.add((stream, listener));
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    for (final info in _images.values) {
      info.dispose();
    }
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    if (t >= _nextPair) {
      _spawnPair(t);
      _nextPair =
          t + DayWindow.pairEvery + _dice.nextDouble() * DayWindow.pairSpread;
    }
    _birds.removeWhere((b) => t - b.born > b.flight);
    // Пока ласточек нет, хватает [DayWindow.idleFps]: ветер и облака
    // медленные. Пролёт — с частотой экрана.
    if (_birds.isNotEmpty || t - _lastFrame >= 1 / DayWindow.idleFps) {
      _lastFrame = t;
      _time.value = t;
    }
  }

  /// Пара ласточек через окно: чаще слева направо, чуть вверх; вторая —
  /// ниже и на треть секунды позже. Пути — как в утверждённой раскадровке
  /// (из-за дома к дереву), с разбросом.
  void _spawnPair(double t) {
    final right = _dice.nextInt(4) != 0;
    final dy = (_dice.nextDouble() - 0.5) * 60;
    final rise = 50 + _dice.nextDouble() * 40;
    for (var k = 0; k < 2; k++) {
      final y0 = 470 + dy + 35 * k;
      final a = Offset(88 - 8.0 * k, y0);
      final b = Offset(250 - 8.0 * k, y0 - rise + 15 * k);
      _birds.add(
        _Swallow(
          from: right ? a : b,
          to: right ? b : a,
          born: t + k * (0.3 + _dice.nextDouble() * 0.2),
          flight: DayWindow.flight + 0.12 * k + _dice.nextDouble() * 0.1,
          size: 26 + 4.0 * k,
          phase: k * 3,
        ),
      );
    }
  }

  ImageShader? _shader(String path) {
    final img = _images[path]?.image;
    if (img == null) return null;
    return _shaders[path] ??= ImageShader(
      img,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = DayWindow.layers.every(_images.containsKey);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: ready
              ? _DayPainter(
                  time: _time,
                  still: _still,
                  birds: _birds,
                  image: (p) => _images[p]!.image,
                  shader: _shader,
                )
              : null,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _DayPainter extends CustomPainter {
  _DayPainter({
    required this.time,
    required this.still,
    required this.birds,
    required this.image,
    required this.shader,
  }) : super(repaint: time);

  final ValueNotifier<double> time;
  final bool still;
  final List<_Swallow> birds;
  final ui.Image Function(String) image;
  final ImageShader? Function(String) shader;

  static final Paint _atop = Paint()
    ..blendMode = BlendMode.srcATop
    ..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final t = still ? 0.0 : time.value;
    final r = DayWindow.layerRect;
    canvas.save();
    // Дальше всё — в пикселях кадра.
    canvas.scale(size.width / DayWindow.frameWidth);
    canvas.clipRect(r);
    canvas.saveLayer(r, Paint());

    // Небо: его альфа — стекло. Всё выше кладётся только туда, где оно.
    _blit(canvas, image(DayWindow.sky), r, Paint()..filterQuality = _q);
    _blit(
      canvas,
      image(DayWindow.sunGlow),
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..filterQuality = _q
        ..color = Color.fromRGBO(
          0,
          0,
          0,
          still ? DayWindow.glowMax : DayWindow.glowAt(t),
        ),
    );

    // Облака: лента на весь кадр, петля без шва — две копии подряд.
    final clouds = image(DayWindow.clouds);
    final drift = (DayWindow.cloudSpeed * t) % DayWindow.frameWidth;
    for (final k in const [-1, 0]) {
      final left = drift + k * DayWindow.frameWidth;
      final dst = Rect.fromLTRB(
        left,
        DayWindow.cloudTop,
        left + DayWindow.frameWidth,
        DayWindow.cloudBottom,
      );
      if (dst.overlaps(r)) _blit(canvas, clouds, dst, _atop);
    }

    if (!still) _swallows(canvas, t);

    _blit(canvas, image(DayWindow.town), r, _atop);
    final yard = shader(DayWindow.yard);
    final tree = shader(DayWindow.tree);
    if (still || yard == null) {
      _blit(canvas, image(DayWindow.yard), r, _atop);
    } else {
      _warp(
        canvas,
        image(DayWindow.yard),
        yard,
        4,
        24,
        (u, v) => DayWindow.bushShift(u, v, t),
      );
    }
    if (still || tree == null) {
      _blit(canvas, image(DayWindow.tree), r, _atop);
    } else {
      _warp(
        canvas,
        image(DayWindow.tree),
        tree,
        10,
        48,
        (u, v) => DayWindow.treeShift(u, v, t),
      );
    }

    canvas.restore(); // saveLayer
    canvas.restore();
  }

  static const FilterQuality _q = FilterQuality.medium;

  void _blit(Canvas canvas, ui.Image img, Rect dst, Paint paint) {
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      dst,
      paint,
    );
  }

  /// Слой сеткой, каждая вершина сдвинута по горизонтали на [shift](u, v):
  /// ветки гнутся от ствола, а не едут картинкой целиком.
  void _warp(
    Canvas canvas,
    ui.Image img,
    ImageShader shader,
    int cols,
    int rows,
    double Function(double u, double v) shift,
  ) {
    final r = DayWindow.layerRect;
    final n = (cols + 1) * (rows + 1);
    final pos = Float32List(n * 2);
    final tex = Float32List(n * 2);
    var k = 0;
    for (var j = 0; j <= rows; j++) {
      final fy = j / rows;
      final v = r.top + fy * r.height;
      for (var i = 0; i <= cols; i++) {
        final fx = i / cols;
        final u = r.left + fx * r.width;
        pos[k] = u + shift(u, v);
        pos[k + 1] = v;
        tex[k] = fx * img.width;
        tex[k + 1] = fy * img.height;
        k += 2;
      }
    }
    final idx = Uint16List(cols * rows * 6);
    k = 0;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final a = j * (cols + 1) + i;
        final b = a + cols + 1;
        idx
          ..[k] = a
          ..[k + 1] = a + 1
          ..[k + 2] = b
          ..[k + 3] = a + 1
          ..[k + 4] = b + 1
          ..[k + 5] = b;
        k += 6;
      }
    }
    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      pos,
      textureCoordinates: tex,
      indices: idx,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.srcATop,
    );
    vertices.dispose();
  }

  /// Ласточки: взмахи 14 кадров в секунду, в середине пути — планирует,
  /// путь — лёгкой дугой вверх, клюв по ходу полёта.
  void _swallows(Canvas canvas, double t) {
    if (birds.isEmpty) return;
    final sheet = image(DayWindow.swallows);
    final fw = sheet.width / DayWindow.swallowFrames;
    final fh = sheet.height.toDouble();
    for (final b in birds) {
      final s = (t - b.born) / b.flight;
      if (s < 0 || s > 1) continue;
      final p =
          Offset.lerp(b.from, b.to, s)! - Offset(0, 10 * math.sin(math.pi * s));
      final glide = s > 0.45 && s < 0.8;
      final frame = glide ? 6 : ((t * 14).floor() + b.phase) % 6;
      final d = b.to - b.from;
      final leftward = d.dx < 0;
      final ang = math.atan2(d.dy, d.dx.abs());
      canvas.save();
      canvas.translate(p.dx, p.dy);
      if (leftward) canvas.scale(-1, 1);
      canvas.rotate(ang);
      final w = b.size;
      final h = b.size * fh / fw;
      canvas.drawImageRect(
        sheet,
        Rect.fromLTWH(frame * fw, 0, fw, fh),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        _atop,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DayPainter old) =>
      old.still != still || old.image != image;
}
