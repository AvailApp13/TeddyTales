// Подставной рантайм Rive для покадрового прогона художника мишка в тестах
// (список по TestFlight 12.12, п. 2 и 6).
//
// Нативный rive_native в тестах этой среды не грузится (нет
// `librive_native_plugin.so`), а на Mac-машине Codemagic роняет процесс.
// Поэтому ключи рига берутся из выгрузки сборки
// (`tool/rive/rig_keys.py` → `test/fixtures/rig_keys_<герой>.json`), а здесь
// по ним считаются значения каналов так же, как это делает Rive: значение
// ключа в момент времени (удержание, линейно, кубическая кривая) и смешивание
// `значение = прежнее · (1 − mix) + ключ · mix`. Художник мишка
// (`_TrialPainter`) работает с этим артбордом как с настоящим — все смеси
// приложения (покой, петли настроения, клипы, «Гладим», сон, малыш, гашение
// моргания) идут его же кодом.
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;

import 'package:rive/rive.dart';

/// Выгрузка рига: объекты (имя, родитель, поза покоя) и ключи анимаций.
class RigKeys {
  RigKeys._(this.raw);

  factory RigKeys.load(String path) => RigKeys._(
    jsonDecode(io.File(path).readAsStringSync()) as Map<String, dynamic>,
  );

  final Map<String, dynamic> raw;

  late final List<Map<String, dynamic>> objects = [
    for (final o in raw['objects'] as List) o as Map<String, dynamic>,
  ];

  late final Map<String, Map<String, dynamic>> animations = {
    for (final e in (raw['animations'] as Map<String, dynamic>).entries)
      e.key: e.value as Map<String, dynamic>,
  };
}

/// Каналы объекта в хранилище: x, y, поворот, масштаб x/y, прозрачность,
/// длина кости.
enum _Ch { x, y, rot, sx, sy, op, len }

_Ch? _channelOf(String tag, int key) => switch (key) {
  13 || 14 when tag == 'RootBone' || tag == 'Bone' => null,
  90 || 91 when tag != 'RootBone' => null,
  13 || 90 => _Ch.x,
  14 || 91 => _Ch.y,
  15 => _Ch.rot,
  16 => _Ch.sx,
  17 => _Ch.sy,
  18 => _Ch.op,
  89 => _Ch.len,
  _ => null,
};

class _Track {
  _Track(this.slot, this.frames, this.values, this.interp, this.ease);

  final int slot;
  final List<double> frames;
  final List<double> values;
  final List<int> interp;
  final List<List<double>?> ease;

  double valueAt(double frame) {
    final n = frames.length;
    if (frame <= frames.first) return values.first;
    if (frame >= frames[n - 1]) return values[n - 1];
    var lo = 0;
    var hi = n - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (frames[mid] <= frame) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    if (frames[hi] == frame) return values[hi];
    final type = interp[lo];
    if (type == 0) return values[lo];
    var f = (frame - frames[lo]) / (frames[hi] - frames[lo]);
    final e = ease[lo];
    if (type == 2 && e != null) f = _cubic(e, f);
    return values[lo] + (values[hi] - values[lo]) * f;
  }

  static double _cubic(List<double> e, double x) {
    final x1 = e[0], y1 = e[1], x2 = e[2], y2 = e[3];
    double bez(double s, double a, double b) =>
        3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s;
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final mid = (lo + hi) / 2;
      if (bez(mid, x1, x2) < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return bez((lo + hi) / 2, y1, y2);
  }
}

/// Артборд на хранилище каналов: значения пишут анимации и художник,
/// читают компоненты.
class SimArtboard implements Artboard {
  SimArtboard(this.keys) {
    final objs = keys.objects;
    _tag = [for (final o in objs) o['tag'] as String];
    _parent = [for (final o in objs) o['parent'] as int];
    _rest = List<double>.filled(objs.length * _Ch.values.length, 0);
    for (var i = 0; i < objs.length; i++) {
      final o = objs[i];
      double g(String k, double d) => (o[k] as num?)?.toDouble() ?? d;
      _rest[_slot(i, _Ch.x)] = g('x', 0);
      _rest[_slot(i, _Ch.y)] = g('y', 0);
      _rest[_slot(i, _Ch.rot)] = g('rotation', 0);
      _rest[_slot(i, _Ch.sx)] = g('scaleX', 1);
      _rest[_slot(i, _Ch.sy)] = g('scaleY', 1);
      _rest[_slot(i, _Ch.op)] = g('opacity', 1);
      _rest[_slot(i, _Ch.len)] = g('length', 0);
      final name = o['name'] as String;
      if (name.isNotEmpty) _byName.putIfAbsent(name, () => i);
    }
    values = List<double>.of(_rest);
    for (final e in keys.animations.entries) {
      final a = e.value;
      final tracks = <_Track>[];
      for (final p in a['props'] as List) {
        final oi = p[0] as int;
        final ch = _channelOf(_tag[oi], p[1] as int);
        if (ch == null) continue;
        tracks.add(
          _Track(
            _slot(oi, ch),
            [for (final f in p[2] as List) (f as num).toDouble()],
            [for (final v in p[3] as List) (v as num).toDouble()],
            [for (final t in p[4] as List) t as int],
            [
              for (final z in p[5] as List)
                z == null
                    ? null
                    : [for (final v in z as List) (v as num).toDouble()],
            ],
          ),
        );
      }
      _anims[e.key] = _AnimData(
        e.key,
        (a['d'] as num).toDouble(),
        (a['fps'] as num).toDouble(),
        a['loop'] as int,
        (a['speed'] as num).toDouble(),
        tracks,
      );
    }
  }

  final RigKeys keys;
  late final List<String> _tag;
  late final List<int> _parent;
  late final List<double> _rest;
  late List<double> values;
  final Map<String, int> _byName = {};
  final Map<String, _AnimData> _anims = {};

  static int _slot(int i, _Ch ch) => i * _Ch.values.length + ch.index;

  int? indexOf(String name) => _byName[name];

  double _get(int i, _Ch ch) => values[_slot(i, ch)];

  double valueOf(String name, String channel) {
    final i = _byName[name];
    if (i == null) return double.nan;
    return values[_slot(i, _Ch.values.byName(channel))];
  }

  double restOf(String name, String channel) {
    final i = _byName[name];
    if (i == null) return double.nan;
    return _rest[_slot(i, _Ch.values.byName(channel))];
  }

  /// Поставить канал объекта (проверка самой проверки).
  void setValue(String name, String channel, double value) {
    final i = _byName[name];
    if (i != null) values[_slot(i, _Ch.values.byName(channel))] = value;
  }

  /// Прозрачность объекта с родителями (как видит её экран).
  double renderOpacity(String name) {
    var i = _byName[name];
    if (i == null) return 0;
    var op = 1.0;
    while (i != null && i >= 0) {
      op *= values[_slot(i, _Ch.op)];
      final p = _parent[i];
      i = p < 0 ? null : p;
    }
    return op;
  }

  /// Мировая матрица объекта [i] (кости: x — длина родительской кости).
  Mat2D world(int i) {
    final chain = <int>[];
    var j = i;
    while (j >= 0) {
      chain.add(j);
      j = _parent[j];
    }
    var m = Mat2D();
    for (final k in chain.reversed) {
      final tag = _tag[k];
      var x = _get(k, _Ch.x);
      var y = _get(k, _Ch.y);
      if (tag == 'Bone') {
        final p = _parent[k];
        x = p >= 0 && (_tag[p] == 'Bone' || _tag[p] == 'RootBone')
            ? _get(p, _Ch.len)
            : 0;
        y = 0;
      }
      final r = _get(k, _Ch.rot);
      final c = math.cos(r), s = math.sin(r);
      final sx = _get(k, _Ch.sx), sy = _get(k, _Ch.sy);
      final l = Mat2D();
      l[0] = c * sx;
      l[1] = s * sx;
      l[2] = -s * sy;
      l[3] = c * sy;
      l[4] = x;
      l[5] = y;
      m = _mul(m, l);
    }
    return m;
  }

  static Mat2D _mul(Mat2D a, Mat2D b) {
    final m = Mat2D();
    m[0] = a[0] * b[0] + a[2] * b[1];
    m[1] = a[1] * b[0] + a[3] * b[1];
    m[2] = a[0] * b[2] + a[2] * b[3];
    m[3] = a[1] * b[2] + a[3] * b[3];
    m[4] = a[0] * b[4] + a[2] * b[5] + a[4];
    m[5] = a[1] * b[4] + a[3] * b[5] + a[5];
    return m;
  }

  @override
  String get name => keys.raw['artboard'] as String;

  @override
  Component? component(String name) {
    final i = _byName[name];
    return i == null ? null : _SimComponent(this, i);
  }

  @override
  Animation? animationNamed(String name) {
    final a = _anims[name];
    return a == null ? null : SimAnimation._(this, a);
  }

  @override
  bool advance(double seconds, {int flags = 9}) => false;

  @override
  bool updatePass() => false;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _AnimData {
  _AnimData(this.name, this.frames, this.fps, this.loop, this.speed, this.tracks);

  final String name;
  final double frames;
  final double fps;
  final int loop;
  final double speed;
  final List<_Track> tracks;
}

/// Экземпляр анимации — как `LinearAnimationInstance` Rive.
class SimAnimation implements Animation {
  SimAnimation._(this._board, this._data);

  final SimArtboard _board;
  final _AnimData _data;
  double _time = 0;

  @override
  String get name => _data.name;

  @override
  double get duration => _data.frames / _data.fps;

  @override
  double get time => _time;

  @override
  set time(double value) => _time = value;

  @override
  bool advance(double elapsedSeconds) {
    _time += elapsedSeconds * _data.speed;
    final end = duration;
    if (_data.loop == 1) {
      if (end > 0 && _time >= end) _time %= end;
      return true;
    }
    if (_time > end) {
      _time = end;
      return false;
    }
    return true;
  }

  @override
  void apply({double mix = 1.0}) {
    final frame = _time * _data.fps;
    final v = _board.values;
    for (final t in _data.tracks) {
      final k = t.valueAt(frame);
      v[t.slot] = mix == 1 ? k : v[t.slot] * (1 - mix) + k * mix;
    }
  }

  @override
  bool advanceAndApply(double elapsedSeconds) {
    final more = advance(elapsedSeconds);
    apply();
    return more;
  }

  @override
  double globalToLocalTime(double seconds) => seconds;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _SimComponent implements Component {
  _SimComponent(this._b, this._i);

  final SimArtboard _b;
  final int _i;

  double _g(_Ch ch) => _b.values[SimArtboard._slot(_i, ch)];
  void _s(_Ch ch, double v) => _b.values[SimArtboard._slot(_i, ch)] = v;

  @override
  double get x => _g(_Ch.x);
  @override
  set x(double value) => _s(_Ch.x, value);
  @override
  double get y => _g(_Ch.y);
  @override
  set y(double value) => _s(_Ch.y, value);
  @override
  double get rotation => _g(_Ch.rot);
  @override
  set rotation(double value) => _s(_Ch.rot, value);
  @override
  double get scaleX => _g(_Ch.sx);
  @override
  set scaleX(double value) => _s(_Ch.sx, value);
  @override
  double get scaleY => _g(_Ch.sy);
  @override
  set scaleY(double value) => _s(_Ch.sy, value);
  @override
  Mat2D get worldTransform => _b.world(_i);

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Одна видимая черта глаза: что это, насколько видна, где (y — вниз от
/// середины бусины покоя, px мира) и полутолщина.
class EyeMark {
  const EyeMark(this.kind, this.opacity, this.y, this.half);

  /// `bead` — бусина, `blink` — черта моргания покоя, `shut` — черта сна,
  /// `arc` — дужка.
  final String kind;
  final double opacity;
  final double y;
  final double half;

  @override
  String toString() =>
      '$kind(${opacity.toStringAsFixed(2)} @${y.toStringAsFixed(1)}'
      '±${half.toStringAsFixed(1)})';
}

/// Геометрия глаза в риге (`tool/rive/face_v2.py`): черта сна на SHUT_DY
/// ниже середины бусины, дужка — на ARC_DY, полувысота бусины BEAD_H,
/// срез веком в покое — на CUT_REST выше середины.
const double kShutDy = 4.5;
const double kArcDy = 14.0;
const double kBeadH = 17.0;
const double kCutRest = 22.0;

/// Видимые черты глаза [s] ('l' / 'r') в этом кадре.
List<EyeMark> eyeMarks(SimArtboard b, String s) {
  double v(String n, String c) => b.valueOf(n, c);
  double r(String n, String c) => b.restOf(n, c);
  final out = <EyeMark>[];
  // бусина и черта моргания — в обёртке e_bead_<s> (сдвиг выражения), под
  // узлом опускания e_bead_<s>_idle; бусину срезает веко (кости lc_<s>o/i)
  final wrap = 'e_bead_$s';
  final dy = v(wrap, 'y') - r(wrap, 'y') + v('e_bead_${s}_idle', 'y');
  final wsy = v(wrap, 'sy') * v('face_beadfade_$s', 'sy');
  final img = 'gaze_bead_${s}_img';
  final beadHalf = kBeadH * wsy * v(img, 'sy') / r(img, 'sy');
  final cut =
      -kCutRest -
      ((v('e_lc_${s}o', 'x') - r('e_lc_${s}o', 'x')) +
              (v('e_lc_${s}i', 'x') - r('e_lc_${s}i', 'x'))) /
          2;
  final top = math.max(dy - beadHalf, cut);
  final bottom = dy + beadHalf;
  if (bottom - top > 0.3) {
    out.add(
      EyeMark('bead', b.renderOpacity(img), (top + bottom) / 2,
          (bottom - top) / 2),
    );
  }
  out.add(EyeMark('blink', b.renderOpacity('face_blink_line_$s'), dy,
      1.3 * wsy));
  out.add(
    EyeMark(
      'shut',
      b.renderOpacity('shut_line_$s'),
      kShutDy - (v('e_shut_${s}m', 'x') - r('e_shut_${s}m', 'x')),
      1.3,
    ),
  );
  out.add(
    EyeMark(
      'arc',
      b.renderOpacity('face_arc_$s'),
      kArcDy - 0.75 * (v('e_arc_$s', 'x') - r('e_arc_$s', 'x')),
      1.6,
    ),
  );
  return [for (final m in out) if (m.opacity > 0.02 && m.half > 0.15) m];
}

/// Две черты в глазу — то, на что жаловался заказчик (список по TestFlight
/// 12.12, п. 2: «под закрытым глазом вторая, нижняя черта»). Пара видимых
/// меток (каждая видна не меньше [minOp]):
/// - одна над другой с просветом мехом не меньше [gap] px (у дужки — по её
///   середине: под поднятой дужкой просвет виден, даже если концы ниже);
/// - дужка и черта сна вместе (по замыслу их не бывает в одном глазу);
/// - дужка над бусиной, которая не сплющена в нить (полувысота > 2 px):
///   дужка по замыслу видна только над погасшей бусиной.
/// Черта сна или моргания поперёк сплющенной бусины без просвета — одна
/// тёмная черта (О2), не считается.
(EyeMark, EyeMark)? twoLines(
  List<EyeMark> marks, {
  double minOp = 0.2,
  double gap = 0.5,
}) {
  final seen = [for (final m in marks) if (m.opacity >= minOp) m];
  for (var i = 0; i < seen.length; i++) {
    for (var j = i + 1; j < seen.length; j++) {
      final a = seen[i], c = seen[j];
      final apart = (a.y - c.y).abs() - a.half - c.half;
      if (apart >= gap) return (a, c);
      final kinds = {a.kind, c.kind};
      if (kinds.containsAll(const ['arc', 'shut'])) return (a, c);
      if (kinds.containsAll(const ['arc', 'bead'])) {
        final bead = a.kind == 'bead' ? a : c;
        if (bead.half > 2) return (a, c);
      }
    }
  }
  return null;
}

/// FNV-1a 64 файла — как `tool/rive/rig_keys.py` (выгрузка от этого рига?).
String fnv1a(List<int> data) {
  var h = 0xcbf29ce484222325;
  const prime = 0x100000001b3;
  for (final b in data) {
    h ^= b;
    h *= prime; // целые Dart — 64 бита, умножение по модулю 2^64
  }
  String half(int v) => (v & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  return half(h >> 32) + half(h);
}

/// Глаз виден: хоть одна метка (бусина, черта, дужка) видна не меньше
/// [minOp] (О2: пустых кадров нет).
bool eyeShown(List<EyeMark> marks, {double minOp = 0.2}) =>
    marks.any((m) => m.opacity >= minOp);

/// Дужка или черта сна видна, но не во всю силу — бледный призрак закрытого
/// глаза (выбор вида кладёт выбранную метку в 1, остальные в 0). Черта
/// моргания покоя (`blink`) лежит на сплющенной бусине и проявляется вместе
/// с ней — её не считаем.
EyeMark? paleMark(List<EyeMark> marks, {double full = 0.95}) {
  for (final m in marks) {
    if ((m.kind == 'arc' || m.kind == 'shut') && m.opacity < full) return m;
  }
  return null;
}
