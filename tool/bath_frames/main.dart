// Стенд кадров малыша в ванной (макет горшка, п. 26 docs/plan-2026-12-12.md).
// Только для съёмки макетов, в приложение не входит и сервера не касается:
// ванная (кадр 941 × 1672) и настоящие виджеты приложения — малыш стадии 2
// на коврике ([BathScene], `babyLook: sitting`), мальчик и девочка.
//
// Сборка (папка вывода — любая, не build/web приложения):
//   flutter build web --release -t tool/bath_frames/main.dart \
//     --base-href /bf/ --dart-define=RIVE_NATIVE_WASM_HOST= -o <папка>/bf
// Раздача: python3 -m http.server 8171 --bind 127.0.0.1 (из <папка>),
// адрес http://127.0.0.1:8171/bf/?hero=boy (окно 470 × 836 при dpr 2 —
// снимок ровно в px кадра).
//
// Параметры адреса: hero=boy|girl, bare=1 — ванная без малыша (фон),
// key=00ff00 — малыш на сплошном фоне этого цвета (вырезка хромакеем), на
// том же месте, что на коврике; look=newborn — новорождённый (иначе малыш
// стадии 2), room=nursery — место и рост малыша, как в игровой.
// Из страницы: ttShow('laugh') — эмоция по имени [BearFace]; ttPotty() —
// «Горшок» (п. 26: горшок вырастает, малыш садится, «Смех», уходит в пол).
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';
import 'package:rive/rive.dart' show RiveNative;
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/bath_layers.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/bath_room.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await RiveNative.init().timeout(const Duration(seconds: 20));
  } on Object catch (e) {
    debugPrint('[bf] Rive не поднялся: $e');
  }
  runApp(const _BathFrames());
}

class _BathFrames extends StatefulWidget {
  const _BathFrames();

  @override
  State<_BathFrames> createState() => _BathFramesState();
}

class _BathFramesState extends State<_BathFrames> {
  final BearFaceCue _cue = BearFaceCue();
  late final BearSkin _hero;
  late final bool _bare;
  late final Color? _key;
  late final BabyLook _look;
  late final RoomKind _room;
  int _potty = 0;

  @override
  void initState() {
    super.initState();
    final q = Uri.base.queryParameters;
    _hero = q['hero'] == 'girl' ? BearSkin.girl : BearSkin.boy;
    _bare = q['bare'] == '1';
    _look = q['look'] == 'newborn' ? BabyLook.newborn : BabyLook.sitting;
    _room = q['room'] == 'nursery' ? RoomKind.nursery : RoomKind.bath;
    final key = q['key'];
    _key = key == null ? null : Color(0xFF000000 | int.parse(key, radix: 16));
    globalContext.setProperty(
      'ttShow'.toJS,
      ((JSString name) {
        final face = BearFace.values
            .where((f) => f.name == name.toDart)
            .firstOrNull;
        if (face != null) _cue.show(face);
      }).toJS,
    );
    globalContext.setProperty(
      'ttPotty'.toJS,
      (() => setState(() => _potty++)).toJS,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, c) {
            final frame = RoomFrame.of(
              Size(c.maxWidth, c.maxHeight),
              _key == null ? RoomKind.bath : _room,
            );
            if (_key case final key?) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: key),
                  Positioned.fill(
                    child: NurseryBaby(
                      look: _look,
                      skin: _hero,
                      frame: frame,
                      cue: _cue,
                      mood: BearMood.normal,
                      trait: BearTrait.active,
                    ),
                  ),
                ],
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fromRect(
                  rect: frame.rect,
                  child: Image.asset(bathBase, fit: BoxFit.fill),
                ),
                if (_bare)
                  BathRoomLayers(frame: frame.rect)
                else
                  BathScene(
                    frame: frame,
                    cue: _cue,
                    skin: _hero,
                    babyLook: BabyLook.sitting,
                    tubScale: BabyBody.headScale,
                    potty: _potty,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
