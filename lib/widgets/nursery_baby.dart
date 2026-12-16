import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../bear/baby_idle.dart';
import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import '../game/bear_figure.dart';
import 'baby_body.dart';
import 'figure_hit.dart';
import 'room_scene_backdrop.dart';

/// Малыш в игровой (заказчик 01.12, показ Ирине; ТЗ аниматора: стадия 1 —
/// «голова крупная, глаза чаще закрыты, движения минимальные», стадия 2 —
/// «сидит и ползает»; ползание — вместе с ходьбой, задача #28).
///
/// Оба сидят на полу анфас (лист D, 01) на одном месте: мишка не лежит на
/// полу нигде (заказчик 06.12, окончательно — лежачей позы больше нет).
///
/// Покой — свой по возрасту ([BabyIdle], КП 4.2, заказчик 12.12):
/// - новорождённый ([BabyLook.newborn]) дремлет: глаза чаще прикрыты — в
///   обычном и радостном настроении сонная петля (опускается только верхнее
///   веко), клевок раз в 24 с, зевок раз в 36 с, дышит 6 с и на 40 % тише,
///   радость — «дремотная улыбка»; своих разбивок нет;
/// - малыш ([BabyLook.sitting]) бодрствует: дышит 4,5 с, петли настроения
///   «ребёнка», в обычном — чистый покой без характера; разбивки —
///   «Прислушался» и «Встряхнулся» раз в 20–40 с.
///
/// Новорождённый и малыш — один и тот же экземпляр (у главного экрана —
/// один ключ): при смене стадии меняется только настроение головы, без
/// затухания двух одинаковых фигур друг в друге.
///
/// Малышка девочки (заказчик 12.12: «Вариант №1») — тот же виджет с
/// [skin] девочки: её голова рига, её тело ([BabyBody.sitAssetOf]), её
/// фигура для касаний; место, рост и свой покой ([BabyIdle]) те же.
///
/// Слои: тень на полу → тело (вырезка, дышит от вдоха самого рига,
/// [RiveBearTrial.breath]) → голова Rive-мишка без тела. Касания ловит
/// голова (тап — реакция, ласка, щекотка — как у «ребёнка») и тело —
/// только по своей фигуре (U-22, заказчик 06.12): тап по телу — та же
/// реакция и «погладить», мимо малыша — к вещам под ним.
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
    this.holdStill = false,
    this.probe = '',
    this.skin = BearSkin.boy,
    this.lift,
    this.shadow,
  });

  final BabyLook look;

  /// Чей малыш: голова рига, тело и фигура для касаний. Смена героя
  /// плиткой — новый экземпляр (ключ на главном экране с героем): своя
  /// голова держится до конца затухания ([RiveBearTrial.keepSkin]).
  final BearSkin skin;
  final RoomFrame frame;
  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;
  final VoidCallback? onTap;
  final VoidCallback? onDone;

  /// Голова своих движений не начинает ([RiveBearTrial.holdStill]): идёт
  /// сцена вокруг малыша — смена подгузника в ванной (`BathBaby`).
  final bool holdStill;

  /// Подъём тела и головы вверх, px сцены (горшок в ванной, `BathPotty`):
  /// тень остаётся на полу. `null` — на месте.
  final ValueListenable<double>? lift;

  /// Прозрачность тени на полу (1 — как всегда): под горшком тень тает,
  /// иначе легла бы на него. `null` — как всегда.
  final ValueListenable<double>? shadow;

  /// Съёмка замеров (`kBabyProbe`): `head` — одна голова крупно на
  /// пурпурном фоне, `check` — малыш на пурпурном фоне без комнаты.
  final String probe;

  /// Пикселей на единицу артборда головы малыша в игровой: [BabyBody.
  /// headScale] от «ребёнка» (у того рост комнаты — весь артборд 1024).
  static double unit(RoomFrame frame) =>
      BabyBody.headScale * frame.bearHeight / 1024;

  /// Линия пола малыша на сцене — там же, где стоят стопы «ребёнка»
  /// ([BabyBody.childFeet]; край его артборда, [RoomFrame.standY], ниже).
  static double floorY(RoomFrame frame) =>
      frame.standY - (1024 - BabyBody.childFeet) * frame.bearHeight / 1024;

  /// Начало артборда головы на сцене: на вертикали мишки комнаты,
  /// ступнями на линии пола.
  static Offset origin(RoomFrame frame) {
    final u = unit(frame);
    return Offset(
      frame.bearCenterX - BabyBody.sitCenterX * u,
      floorY(frame) - BabyBody.sitFeet * u,
    );
  }

  /// Точка артборда головы на сцене.
  static Offset toScene(RoomFrame frame, Offset artboard) =>
      origin(frame) + artboard * unit(frame);

  /// Куда тянется хвостик облачка-реплики: левый бок капюшона на уровне
  /// ушей, как у «ребёнка».
  static Offset tailPoint(RoomFrame frame) =>
      toScene(frame, const Offset(312, 246));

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

  /// Голова загрузилась и пошла (риг первый раз записал вдох). До этого
  /// тело и тень не показываются: файл рига грузится не мгновенно, и малыш
  /// появлялся бы на миг без головы (проверка 01.12).
  bool _headReady = false;

  /// Тап по нарисованному телу: голова отвечает той же реакцией, что на
  /// тап по ней самой ([RiveBearTrial.touch]).
  final ValueNotifier<int> _touch = ValueNotifier(0);

  void _touchBody() {
    _touch.value++;
    widget.onTap?.call();
  }

  @override
  void initState() {
    super.initState();
    _breath.addListener(_onBreath);
  }

  void _onBreath() {
    _breath.removeListener(_onBreath);
    if (mounted) setState(() => _headReady = true);
  }

  @override
  void dispose() {
    _breath.dispose();
    _touch.dispose();
    super.dispose();
  }

  /// Свой покой по возрасту: что показать при настоящем настроении, решает
  /// [BabyIdle] (новорождённый в обычном и радостном — дремлет).
  BabyIdle get _baby => widget.look == BabyLook.newborn
      ? BabyIdle.newbornRoom
      : BabyIdle.sittingRoom;

  Widget _head() => RiveBearTrial(
    cue: widget.cue,
    trait: widget.trait,
    mood: widget.mood,
    baby: _baby,
    skin: widget.skin,
    keepSkin: true,
    seated: true,
    headOnly: true,
    // тело малыша — картинка на виду: сердце «Любви» на груди горит (список
    // по TestFlight 12.12, п. 13)
    heartOnBody: true,
    holdStill: widget.holdStill,
    breath: _breath,
    onTap: widget.onTap,
    onDone: widget.onDone,
    hitFigureOnly: true,
    touch: _touch,
  );

  /// Тело и голова подняты на [NurseryBaby.lift] (тень — нет).
  Widget _lifted(Widget child) => switch (widget.lift) {
    null => child,
    final lift => ValueListenableBuilder<double>(
      valueListenable: lift,
      child: child,
      builder: (context, l, child) => l == 0
          ? child!
          : Transform.translate(offset: Offset(0, -l), child: child),
    ),
  };

  /// Тень на полу — с прозрачностью [NurseryBaby.shadow].
  Widget _fade(Widget child) => switch (widget.shadow) {
    null => child,
    final shadow => ValueListenableBuilder<double>(
      valueListenable: shadow,
      child: child,
      builder: (context, o, child) =>
          o >= 1 ? child! : Opacity(opacity: o.clamp(0.0, 1.0), child: child),
    ),
  };

  /// Тело и тень проявляются, когда голова готова ([_headReady]).
  Widget _withHead(Widget child) => AnimatedOpacity(
    opacity: _headReady ? 1 : 0,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (widget.probe == 'head') return _probeHead(c.biggest);
        final u = NurseryBaby.unit(widget.frame);
        final o = NurseryBaby.origin(widget.frame);
        final rect = BabyBody.place(o, u, BabyBody.sitBox);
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
                child: _withHead(
                  _fade(
                    Image.asset(
                      BabyBody.sitShadowAssetOf(widget.skin),
                      fit: BoxFit.fill,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: _lifted(
                FigureHit.mask(
                  mask: widget.skin == BearSkin.girl
                      ? babySitGirlFigure
                      : babySitFigure,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _touchBody,
                    child: _withHead(
                      ValueListenableBuilder<double>(
                        valueListenable: _breath,
                        builder: (context, b, child) =>
                            BabyBody.sitBody(breath: b, child: child!),
                        child: Image.asset(
                          BabyBody.sitAssetOf(widget.skin),
                          fit: BoxFit.fill,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(rect: head, child: _lifted(_head())),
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
