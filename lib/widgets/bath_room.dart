import 'dart:async';

import 'package:flutter/material.dart';

import '../game/bath_layers.dart';
import 'bath_curtain.dart';

/// Ванная из слоёв (заказчик 03.12: «ванная сама чем-то перекрыта, чтобы
/// сразу не было видно пены» — шторка; ванная из 3D, как игровая).
///
/// Слои снизу вверх (`lib/game/bath_layers.dart`): фон [bathBase] (его
/// рисует `RoomSceneBackdrop`) → сменные стена и пол с отделкой
/// ([surfaces]) → мишка в ванне → борт ванны с пеной [bathTubFront] →
/// шторка [bathCurtain] → умывальник и унитаз → коврик → мишка на коврике.
/// Купание (`BathScene`) рисует всё это само, с мишком между слоями;
/// [BathRoomLayers] — те же слои без мишка, со шторкой закрытой.
abstract final class BathRoom {
  /// Картинки слоёв поверх фона, которые нужны всегда (сменные стены и
  /// полы — только выбранные).
  static List<String> get assets => [
    bathTubFront.asset,
    bathFrontSink.asset,
    bathFrontToilet.asset,
    if (bathRug case final rug?) rug.asset,
    bathCurtain.rodAsset,
    bathCurtain.leftAsset,
    bathCurtain.rightAsset,
  ];

  /// Картинки, которые держатся раскодированными всё время работы
  /// приложения (см. [warmUp]).
  static final Map<String, (ImageStream, ImageStreamListener)> _kept = {};

  /// Раскодировать картинки слоёв заранее и держать их, пока приложение
  /// открыто (~8 МБ): шторка рисует себя, только когда все её картинки
  /// готовы, и без этого при входе в ванную на миг показывалась ванна с
  /// пеной. Кэш картинок вытесняет старое (игровая — десятки слоёв), а
  /// картинку, у которой есть слушатель, он не выбрасывает.
  static Future<void> warmUp(BuildContext context, {List<String>? extra}) {
    final config = createLocalImageConfiguration(context);
    final waits = <Future<void>>[];
    for (final asset in [...assets, ...?extra]) {
      if (_kept.containsKey(asset)) continue;
      final done = Completer<void>();
      final stream = AssetImage(asset).resolve(config);
      final listener = ImageStreamListener(
        (_, _) {
          if (!done.isCompleted) done.complete();
        },
        onError: (_, _) {
          if (!done.isCompleted) done.complete();
        },
      );
      stream.addListener(listener);
      _kept[asset] = (stream, listener);
      waits.add(done.future);
    }
    return Future.wait(waits);
  }

  /// Место слоя на сцене: доли кадра 941 × 1672 → px сцены.
  static Rect place(Rect frame, Rect layer) => Rect.fromLTWH(
    frame.left + layer.left * frame.width,
    frame.top + layer.top * frame.height,
    layer.width * frame.width,
    layer.height * frame.height,
  );

  /// Картинка слоя на его месте.
  static Widget layer(Rect frame, BathLayer layer, {Key? key}) =>
      Positioned.fromRect(
        key: key,
        rect: place(frame, layer.rect),
        child: Image.asset(
          layer.asset,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      );

  /// Сменная стена, пол и отделка поверх фона — если выбраны не по
  /// умолчанию (фон и есть вид по умолчанию). Нет таких в
  /// `bath_layers.dart` — ничего.
  static List<Widget> surfaces(Rect frame, {String? wall, String? floor}) {
    final w = wall == null ? null : bathWalls[wall];
    final f = floor == null ? null : bathFloors[floor];
    final trim = bathTrim;
    return [
      if (w != null) layer(frame, w, key: const ValueKey('bath-wall')),
      if (f != null) layer(frame, f, key: const ValueKey('bath-floor')),
      if ((w != null || f != null) && trim != null)
        layer(frame, trim, key: const ValueKey('bath-trim')),
    ];
  }

  /// Где шторка бывает целиком — штанга и обе половинки с запасом на
  /// покачивание подола ([BathCurtain.swayMax]), доли кадра.
  static Rect get curtainFootprint {
    final s = bathCurtain;
    final r = s.rod.expandToInclude(s.left).expandToInclude(s.right);
    const dx = (BathCurtain.swayMax + 6) / 941;
    const dy = 4 / 1672;
    return Rect.fromLTRB(r.left - dx, r.top - dy, r.right + dx, r.bottom + dy);
  }
}

/// Ванная без мишка, шторка закрыта: слои поверх фона для всех случаев,
/// когда купания нет на экране, — малыш на коврике (`BathBaby`), мишка спит
/// в другой комнате. Лежит и под сценой купания: пока сцены меняются
/// затуханием, ванна с пеной сквозь них не просвечивает. Касаний не ловит.
class BathRoomLayers extends StatelessWidget {
  const BathRoomLayers({super.key, required this.frame, this.wall, this.floor});

  /// Кадр ванной на сцене.
  final Rect frame;

  /// Выбранные стена и пол (ключи `bathWalls`, `bathFloors`); `null` — вид
  /// по умолчанию.
  final String? wall;
  final String? floor;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ...BathRoom.surfaces(frame, wall: wall, floor: floor),
          BathRoom.layer(
            frame,
            bathTubFront,
            key: const ValueKey('bath-tub-front'),
          ),
          Positioned.fill(
            key: const ValueKey('bath-curtain'),
            child: BathCurtain(spec: bathCurtain, frame: frame),
          ),
          BathRoom.layer(
            frame,
            bathFrontSink,
            key: const ValueKey('bath-sink'),
          ),
          BathRoom.layer(
            frame,
            bathFrontToilet,
            key: const ValueKey('bath-toilet'),
          ),
          if (bathRug case final rug?)
            BathRoom.layer(frame, rug, key: const ValueKey('bath-rug')),
        ],
      ),
    );
  }
}
