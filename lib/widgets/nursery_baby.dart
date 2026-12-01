import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import 'baby_body.dart';
import 'room_scene_backdrop.dart';

/// Малыш в игровой (заказчик 01.12, показ Ирине; ТЗ аниматора: стадия 1 —
/// «лежит, голова крупная, глаза чаще закрыты, движения минимальные»,
/// стадия 2 — «сидит и ползает»; ползание — вместе с ходьбой, задача #28).
///
/// - Новорождённый ([BabyLook.lying]) лежит на спине головой влево, как
///   на листе D: голова рига повёрнута по линии глаз вырезки
///   ([BabyBody.lieAngle]); глаза чаще прикрыты — в обычном и радостном
///   настроении покой сонный (опускается только верхнее веко).
/// - Малыш ([BabyLook.sitting]) сидит на полу анфас.
///
/// Слои: тень на полу → тело (вырезка, дышит от вдоха самого рига,
/// [RiveBearTrial.breath]) → голова Rive-мишка без тела. Касания ловит
/// голова (тап — реакция, ласка, щекотка — как у «ребёнка»); тело их не
/// ловит — тап по нему идёт в слой «погладить» под сценой.
class NurseryBaby extends StatefulWidget {
  const NurseryBaby({
    super.key,
    required this.look,
    required this.frame,
    required this.cue,
    required this.mood,
    required this.trait,
    this.onTap,
    this.onDone,
    this.probe = '',
  });

  final BabyLook look;
  final RoomFrame frame;
  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;
  final VoidCallback? onTap;
  final VoidCallback? onDone;

  /// Съёмка замеров (`kBabyProbe`): `head` — одна голова крупно на
  /// пурпурном фоне, `check` — малыш на пурпурном фоне без комнаты.
  final String probe;

  /// Пикселей на единицу артборда головы малыша в игровой: [BabyBody.
  /// headScale] от «ребёнка» (у того рост комнаты — весь артборд 1024).
  static double unit(RoomFrame frame) =>
      BabyBody.headScale * frame.bearHeight / 1024;

  /// Начало артборда головы на сцене шириной [sceneWidth]: сидящий — на
  /// вертикали мишки комнаты, попой на линии пола; лежащий — боком на
  /// линии пола, по возможности на той же вертикали, но целиком в экране.
  static Offset origin(RoomFrame frame, BabyLook look, double sceneWidth) {
    final u = unit(frame);
    if (look == BabyLook.lying) {
      final half = (BabyBody.lieRight - BabyBody.lieLeft) / 2 * u;
      final lo = 12 + half;
      final hi = sceneWidth - 12 - half;
      final cx = lo <= hi ? frame.bearCenterX.clamp(lo, hi) : sceneWidth / 2;
      final mid = (BabyBody.lieLeft + BabyBody.lieRight) / 2;
      return Offset(
        cx - mid * u,
        frame.standY - (BabyBody.lieFloor + BabyBody.lieBack) * u,
      );
    }
    return Offset(
      frame.bearCenterX - BabyBody.sitCenterX * u,
      frame.standY - BabyBody.sitFloor * u,
    );
  }

  /// Точка артборда на сцене: лёжа — с поворотом головы.
  static Offset toScene(
    RoomFrame frame,
    BabyLook look,
    double sceneWidth,
    Offset artboard,
  ) {
    final u = unit(frame);
    final o = origin(frame, look, sceneWidth);
    var p = artboard;
    if (look == BabyLook.lying) {
      final d = p - BabyBody.liePivot;
      final c = math.cos(BabyBody.lieAngle);
      final s = math.sin(BabyBody.lieAngle);
      p = BabyBody.liePivot + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
    }
    return o + p * u;
  }

  /// Куда тянется хвостик облачка-реплики: левый бок капюшона на уровне
  /// ушей, как у «ребёнка» (у лежащего — макушка: она слева, к облачку).
  static Offset tailPoint(RoomFrame frame, BabyLook look, double sceneWidth) =>
      toScene(
        frame,
        look,
        sceneWidth,
        look == BabyLook.lying
            ? const Offset(512, 150)
            : const Offset(312, 246),
      );

  static Future<void> warmUp(BuildContext context) => Future.wait([
    for (final asset in BabyBody.assets)
      precacheImage(AssetImage(asset), context),
  ]);

  @override
  State<NurseryBaby> createState() => _NurseryBabyState();
}

class _NurseryBabyState extends State<NurseryBaby> {
  /// Вдох мишка — пишет сам риг каждый кадр, тело дышит с ним.
  final ValueNotifier<double> _breath = ValueNotifier(0);

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  /// Новорождённый «глаза чаще закрыты» (ТЗ): в обычном и радостном
  /// настроении — сонный покой (тяжёлые верхние веки, медленное моргание);
  /// грусть, голод, сон — свои.
  BearMood get _mood =>
      widget.look == BabyLook.lying &&
          (widget.mood == BearMood.normal || widget.mood == BearMood.happy)
      ? BearMood.sleepy
      : widget.mood;

  Widget _head() => RiveBearTrial(
    cue: widget.cue,
    trait: widget.trait,
    mood: _mood,
    skin: BearSkin.boy,
    seated: true,
    headOnly: true,
    breath: _breath,
    onTap: widget.onTap,
    onDone: widget.onDone,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (widget.probe == 'head') return _probeHead(c.biggest);
        final look = widget.look;
        final lying = look == BabyLook.lying;
        final u = NurseryBaby.unit(widget.frame);
        final o = NurseryBaby.origin(widget.frame, look, c.maxWidth);
        final box = lying ? BabyBody.lieBox : BabyBody.sitBox;
        final rect = BabyBody.place(o, u, box);
        final head = Rect.fromLTWH(o.dx, o.dy, 1024 * u, 1024 * u);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.probe == 'check')
              const Positioned.fill(
                child: ColoredBox(color: Color(0xFFFF00FF)),
              ),
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: Image.asset(
                  lying ? BabyBody.lieShadowAsset : BabyBody.sitShadowAsset,
                  fit: BoxFit.fill,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: ValueListenableBuilder<double>(
                  valueListenable: _breath,
                  builder: (context, b, child) => lying
                      ? BabyBody.lieBody(breath: b, child: child!)
                      : BabyBody.sitBody(breath: b, child: child!),
                  child: Image.asset(
                    lying ? BabyBody.lieAsset : BabyBody.sitAsset,
                    fit: BoxFit.fill,
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: head,
              child: lying
                  ? Transform.rotate(
                      angle: BabyBody.lieAngle,
                      alignment: Alignment.topLeft,
                      origin: BabyBody.liePivot * u,
                      child: _head(),
                    )
                  : _head(),
            ),
          ],
        );
      },
    );
  }

  /// Замер: одна голова на всю ширину экрана, на пурпурном фоне.
  Widget _probeHead(Size size) {
    final side = size.width;
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFFFF00FF))),
        Positioned(
          left: 0,
          top: 110,
          width: side,
          height: side,
          child: _head(),
        ),
      ],
    );
  }
}
