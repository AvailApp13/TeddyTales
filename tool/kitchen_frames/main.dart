// Стенд раскадровки мишки за кухонным столом (список по TestFlight 12.12,
// пункты 5 и 7). Только для проверки по кадрам, в приложение не входит и
// сервера не касается: кухня (кадр 941 × 1672) и настоящие виджеты
// приложения — «ребёнок» за столом ([KitchenBear]) и малыш стадий 1–2
// ([KitchenBaby]), мальчик и девочка.
//
// Сборка (папка вывода — любая, не build/web приложения):
//   flutter build web --release -t tool/kitchen_frames/main.dart \
//     --base-href /kf/ --dart-define=RIVE_NATIVE_WASM_HOST= -o <папка>/kf
// Раздача: python3 -m http.server 8170 --bind 127.0.0.1 (из <папка>),
// адрес http://127.0.0.1:8170/kf/?hero=boy&look=child
// Съёмка — tool/kitchen_frames/shoot.py (ручные часы стенда UX).
//
// Параметры адреса: hero=boy|girl, look=child|newborn|baby,
// mood=normal|happy|sad|hungry|sleepy|dirty, trait=active|curious|…,
// bare=1 — кухня без мишка, crop=x0,y0 — показать кадр с этого места (px
// кадра; окно — размер страницы).
// Управление из страницы (window.*): ttShow('chew'), ttTap(), ttMeal('love',
// savor), ttRefuse(), ttBottle(), ttMood('sad'), ttTrait('calm').
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rive/rive.dart' show RiveNative;
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/kitchen_baby.dart';
import 'package:teddy_tales/widgets/kitchen_bear.dart';
import 'package:teddy_tales/widgets/kitchen_scene.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await RiveNative.init().timeout(const Duration(seconds: 20));
  } on Object catch (e) {
    debugPrint('[kf] Rive не поднялся: $e');
  }
  runApp(const _KitchenFrames());
}

T _pick<T extends Enum>(List<T> values, String? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

class _KitchenFrames extends StatefulWidget {
  const _KitchenFrames();

  @override
  State<_KitchenFrames> createState() => _KitchenFramesState();
}

/// Способ поесть — задан стендом (true — «Смакует» → «Жуёт»).
class _Way implements math.Random {
  _Way(this.savor);

  bool savor;

  @override
  bool nextBool() => savor;

  @override
  double nextDouble() => 0.5;

  @override
  int nextInt(int max) => 0;
}

class _KitchenFramesState extends State<_KitchenFrames> {
  final BearFaceCue _cue = BearFaceCue();
  final _Way _way = _Way(false);
  late BearSkin _hero;
  late String _look;
  late BearMood _mood;
  late BearTrait _trait;
  KitchenMeal? _meal;
  int _mealId = 0;
  int _pet = 0;
  int _refuse = 0;
  int _bottle = 0;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    final q = Uri.base.queryParameters;
    _hero = _pick(BearSkin.values, q['hero'], BearSkin.boy);
    _look = q['look'] ?? 'child';
    _mood = _pick(BearMood.values, q['mood'], BearMood.normal);
    _trait = _pick(BearTrait.values, q['trait'], BearTrait.active);
    final w = globalContext;
    w.setProperty(
      'ttShow'.toJS,
      ((JSString name) {
        final face = BearFace.values
            .where((f) => f.name == name.toDart)
            .firstOrNull;
        if (face != null) _cue.show(face);
      }).toJS,
    );
    w.setProperty('ttTap'.toJS, (() => _cue.tap()).toJS);
    w.setProperty(
      'ttMeal'.toJS,
      ((JSString mood, JSBoolean savor) {
        _way.savor = savor.toDart;
        setState(
          () => _meal = KitchenMeal(
            id: ++_mealId,
            mood: _pick(KitchenMood.values, mood.toDart, KitchenMood.happy),
          ),
        );
      }).toJS,
    );
    w.setProperty('ttPet'.toJS, (() => setState(() => _pet++)).toJS);
    w.setProperty('ttRefuse'.toJS, (() => setState(() => _refuse++)).toJS);
    w.setProperty('ttBottle'.toJS, (() => setState(() => _bottle++)).toJS);
    w.setProperty(
      'ttMood'.toJS,
      ((JSString m) => setState(
        () => _mood = _pick(BearMood.values, m.toDart, BearMood.normal),
      )).toJS,
    );
    w.setProperty(
      'ttTrait'.toJS,
      ((JSString t) => setState(
        () => _trait = _pick(BearTrait.values, t.toDart, BearTrait.active),
      )).toJS,
    );
    // сколько раз мишка доиграл (по нему съёмка ждёт конца клипа)
    w.setProperty('ttDone'.toJS, (() => _done.toJS).toJS);
  }

  @override
  Widget build(BuildContext context) {
    final baby = _look != 'child';
    // crop=x0,y0 — окно на кадр кухни (px кадра 941 × 1672 = 2 × лог. px):
    // кадр стоит в своём размере, на экране только его кусок от (x0, y0) —
    // холст страницы меньше, съёмка быстрее.
    final crop = Uri.base.queryParameters['crop']
        ?.split(',')
        .map(double.parse)
        .toList();
    Widget frame = AspectRatio(aspectRatio: 941 / 1672, child: _scene(baby));
    if (crop != null) {
      frame = ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 941 / 2,
          maxWidth: 941 / 2,
          minHeight: 1672 / 2,
          maxHeight: 1672 / 2,
          child: Transform.translate(
            offset: Offset(-crop[0] / 2, -crop[1] / 2),
            child: SizedBox(width: 941 / 2, height: 1672 / 2, child: frame),
          ),
        ),
      );
    } else {
      frame = Center(child: frame);
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ColoredBox(color: Colors.black, child: frame),
    );
  }

  Widget _scene(bool baby) => Stack(
    fit: StackFit.expand,
    children: [
      Image.asset(RoomKind.kitchen.asset, fit: BoxFit.fill),
      // bare=1 — одна кухня, без мишка (фон для замеров)
      if (Uri.base.queryParameters['bare'] == '1')
        const SizedBox.shrink()
      else if (baby)
        KitchenBaby(
          cue: _cue,
          mood: _mood,
          trait: _trait,
          skin: _hero,
          newborn: _look == 'newborn',
          meal: _meal,
          pet: _pet,
          refuse: _refuse,
          bottle: _bottle,
          random: _way,
          onDone: () => _done++,
        )
      else
        KitchenBear(
          cue: _cue,
          mood: _mood,
          trait: _trait,
          skin: _hero,
          meal: _meal,
          pet: _pet,
          refuse: _refuse,
          random: _way,
          onDone: () => _done++,
        ),
    ],
  );
}
