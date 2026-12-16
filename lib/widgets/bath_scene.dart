import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bear/bear_rig_spec.dart';
import '../bear/rive_bear_trial.dart';
import '../game/baby_look.dart';
import '../game/bath_layers.dart';
import '../game/bath_potty.dart';
import '../game/bath_toilet.dart';
import '../game/room_camera.dart'
    show grownBearScale, kFirstStepsGrownBearScale;
import '../game/rig_clips.dart';
import 'bath_curtain.dart';
import 'bath_fx.dart';
import 'bath_room.dart';
import 'nursery_baby.dart';
import 'room_enter_glide.dart';
import 'room_scene_backdrop.dart';

/// Шаги купания ([BathScene]).
enum BathStep {
  /// Стоит на коврике, купания нет; шторка закрыта.
  stand,

  /// Пар у коврика: мишка тает.
  vanish,

  /// Мишка уже в ванне за закрытой шторкой; шторка раздвигается, из пены
  /// взлетают пузыри, пена взбухает.
  open,

  /// Щётка сама трёт спину: за мишком, у одного плеча, потом у другого;
  /// там взбухает пена и всплывают пузырики, мишка хохочет.
  scrubBack,

  /// Лапки вверх (мальчик), щётка трёт бока под мышками — сначала под
  /// одной лапкой, потом под другой; мишке щекотно. Девочка — без лапок,
  /// щётка трёт бока. Пока сверх КП скрыто ([BathScene.overKpShown]) —
  /// лапки и у мальчика остаются на бортике, щётка трёт бока.
  cheer,

  /// Лапки опущены, встряхивает головой — уши и капюшон хлопают, капли в
  /// стороны, — и улыбается среди пузырей.
  shake,

  /// Шторка задёргивается.
  close,

  /// Пар у коврика расходится: мишка снова стоит.
  rugIn,

  /// Отряхивается всем телом, «как собачка»: зажмурился, уши и капюшон
  /// хлопают, капли во все стороны.
  rugShake,
}

/// Учёт купания на главном экране: номер купания для [BathScene.run],
/// занята ли «Искупаться» ([busy]) и засчитано ли купание — ровно один
/// раз: дошло до конца ([finish]) или оборвано, когда мишка уже сидел в
/// ванне ([cancel]).
class BathTicket {
  /// Сколько раз начинали купание — растёт на каждом [start].
  int run = 0;

  /// Купание идёт.
  bool busy = false;

  /// Сколько купаний дошло до конца ([finish]) — по нему главный экран
  /// раскрывает ряд колец: видно, как выросла «Гигиена».
  int washes = 0;

  bool _soaked = false;

  /// Нажали «Искупаться»: `true` — купание началось; пока идёт — `false`.
  bool start() {
    if (busy) return false;
    run++;
    busy = true;
    _soaked = false;
    return true;
  }

  /// Мишка сел в ванну ([BathScene.onSoaked]).
  void soak() {
    if (busy) _soaked = true;
  }

  /// Мишка на коврике отряхнулся: `true` — засчитать купание.
  bool finish() {
    if (!busy) return false;
    busy = false;
    _soaked = false;
    washes++;
    return true;
  }

  /// Купание оборвали (ушли из ванной, уснул, сцену сняли): `true` —
  /// засчитать, мишка уже сидел в ванне. Повторный вызов — `false`.
  bool cancel() {
    if (!busy) return false;
    final soaked = _soaked;
    busy = false;
    _soaked = false;
    return soaked;
  }
}

/// Где щётка на секунде купания ([BathScene.brushAt]): середина щетины в
/// координатах артборда мишка в ванне (1024 × 1024), наклон (радианы, к
/// картинке `brush.webp`), зеркально ли рисовать картинку, видимость, слой —
/// за спиной мишка или перед его боком, — и сторона; [stroke] — ход мазка,
/// −1…1; [out] — насколько щётка вышла из пены (0 — целиком в ней, 1 — на
/// месте мазков).
@immutable
class BathBrushPose {
  const BathBrushPose({
    required this.head,
    required this.angle,
    required this.flip,
    required this.opacity,
    required this.front,
    required this.stroke,
    required this.right,
    required this.out,
  });

  final Offset head;
  final double angle;
  final bool flip;
  final double opacity;
  final bool front;
  final double stroke;

  /// Справа на экране.
  final bool right;
  final double out;
}

/// Как ходит щётка у одного бока: середина хода и сам ход (ед. артборда),
/// куда уходит, когда прячется, наклон к картинке, покачивание кисти,
/// частота мазков, слой, зеркальна ли картинка у левого бока, за сколько
/// секунд выходит и прячется, тает ли при этом и плавно ли трогается
/// ([smooth] — разгон и торможение по синусу, без рывка в первом кадре).
class _Stroke {
  const _Stroke({
    required this.anchor,
    required this.stroke,
    required this.arc,
    required this.dip,
    required this.angle,
    required this.rock,
    required this.hz,
    required this.front,
    this.mirror = false,
    this.inTime = 0.26,
    this.outTime = 0.24,
    this.fade = true,
    this.smooth = false,
  });

  final Offset anchor;
  final Offset stroke;
  final Offset arc;
  final Offset dip;
  final double angle;
  final double rock;
  final double hz;
  final bool front;
  final bool mirror;
  final double inTime;
  final double outTime;
  final bool fade;
  final bool smooth;
}

/// Ком пены, который «дышит» (заказчик 02.12: «пена играть как настоящая»;
/// 03.12: «пенка должна двигаться»): где он ([at], в единицах слоя — доля
/// ширины картинки борта или px кадра), полуширина [width] (в тех же
/// единицах), наибольший подъём [lift] (px кадра) и свой ритм — быстрый
/// [hz] ≈1 Гц и медленный [slowHz], каждый в своей фазе: комья ходят
/// вразнобой, а не одной длинной волной.
@immutable
class BathFoamLump {
  const BathFoamLump(
    this.at,
    this.width,
    this.lift, {
    required this.hz,
    required this.slowHz,
    required this.phase,
  });

  final double at;
  final double width;
  final double lift;
  final double hz;
  final double slowHz;
  final double phase;

  /// Подъём на секунде [t] в долях [lift], 0…1.
  double rise(double t) =>
      (0.5 +
              0.42 * math.sin(2 * math.pi * hz * t + phase) +
              0.2 * math.sin(2 * math.pi * slowHz * t + 1.7 * phase))
          .clamp(0.0, 1.0);

  /// Насколько ком тянет точку [u] слоя: 1 — середина кома.
  double reach(double u) {
    final d = (u - at) / width;
    return math.exp(-0.5 * d * d);
  }
}

/// Ванная: мишка на коврике и купание (заказчик 01.12–03.12; ТЗ
/// `act_wash` — умывание, брызги, отряхивание).
///
/// Ванна закрыта шторкой из двух половинок ([BathCurtain]; заказчик 03.12:
/// «ванная сама чем-то перекрыта, чтобы сразу не было видно пены»). Мишка
/// стоит на мордочке коврика — того же роста, что в других комнатах.
/// Нажали «Искупаться» ([run] вырос) — ≈11,7 с, из них ≈10 с мишка в ванне
/// (заказчик 03.12: «мало времени он находится в ванной… секунд 7–10»):
///
/// 1. [BathStep.vanish], [vanishTime]: мишка тает на коврике в облачке
///    пара и оказывается в ванне за закрытой шторкой (сидит по грудь в
///    пене, лапки на бортике) — купание засчитано ([onSoaked]);
/// 2. [BathStep.open], [openTime]: шторка раздвигается с середины, из
///    пены по всей ванне вырывается всплеск пузырей разных размеров (под
///    шторкой — она открывает их на ходу), в щели у подбородка пузырики
///    выпрыгивают из пены, пена взбухает и всё купание играет: комья гребня на переднем борту и пены у бортиков
///    поднимаются и расходятся вразнобой, ≈1 раз в секунду, до 6–10 px
///    кадра (сеткой, только вверх и наружу: просветов нет), у щётки —
///    сильнее; мишка хохочет («Смех»);
/// 3. [BathStep.scrubBack], [scrubTime]: щётка (`brush.webp`) сама трёт
///    спину — за мишком, видна у плеча: мазки вверх-вниз с дугой, сначала
///    у одного плеча, потом у другого; где трёт — взбухает пена и всплывают
///    мелкие пузырики;
/// 4. [BathStep.cheer], [cheerTime]: лапки вверх с согнутыми локтями
///    («Ура» `paw_cheer_both`, заказчик 02.12: «руки он поднимает как
///    палки… изгиба в локтях нет»; пока клипа в риге нет — прежний подъём
///    `paw_up_both`), щётка трёт бок под одной лапкой, потом под другой —
///    перед боком, под поднятой рукой, ручка уходит в пену перед грудью;
///    выходит из пены и уходит в неё; мишка в восторге («Восторг»);
/// 5. [BathStep.shake]: лапки опущены, пузыри разом взлетают, и мишка
///    радуется среди них («Радость», сразу за «Восторгом»; видна до шторки
///    и пока шторка задёргивается). Встряхивания в ванне нет (проверка
///    03.12: с закрытыми глазами читалось как «задремал»): мишка
///    встряхивается на коврике;
///
///    Пока сверх КП скрыто ([overKpShown] = `false`, заказчик 11.12,
///    `docs/over-kp.md`): «Ура» и подъём лапок, «Восторг» и «Радость» —
///    сверх КП. В шаге 4 лапки остаются на бортике, щётка так же трёт бока;
///    мимика — [kpFaces] и [kpFinalFace]: «Смех», «Любовь», в конце снова
///    «Смех» (заказчик 11.12). Шаги и сроки — те же.
/// 6. [BathStep.close], [closeTime]: шторка задёргивается, пузыри, до
///    которых дошла ткань, лопаются;
/// 7. [BathStep.rugIn] и [BathStep.rugShake]: пар у коврика — мишка снова
///    стоит и отряхивается всем телом, «как собачка» (заказчик 01.12).
///    Тогда — [onWashed]: гигиена и монеты по серверной механике
///    (`BearController.washBear`, `record_care('wash')`).
///
/// Мишка один ([RiveBearTrial]): его коробка переезжает с коврика в ванну
/// и обратно (ключ [bearKey] — тот же элемент, файл не грузится заново,
/// дыхание не прерывается). Эмоции идут цепочкой по настоящему концу
/// клипов ([RiveBearTrial.onDone]) — следующая начинается, когда прежняя
/// доиграла, а не обрывает её; встряхивание ждёт, пока доиграет последняя.
/// Сроки — только страховка, если мишка так и не доиграл.
///
/// Только готовые клипы рига, ни один не меняется (два рта, нижнее веко,
/// воротник — правила заказчика): «Смех» `emo_laugh`, «Восторг»
/// `emo_delight`, «Встряхнулся» `idle_bonus_5`, «Радость» `emo_joy`,
/// лапки — слоем рук
/// ([BearArmPose]). «Всем телом» на коврике и докачка головы в ванне —
/// качание коробки ([swayAt]).
///
/// Девочка — та же сцена: её риг, её клипы. ⚠ У девочки лапок пока нет
/// (дорожка «лапки девочки», `docs/paws/plan.md`, разд. 10) — без подъёма
/// лапок; щётка так же трёт спину и бока.
///
/// Слои снизу вверх: фон без шторки в месте шторки (под сценой лежит
/// [BathRoomLayers] с закрытой шторкой — сквозь открытую она не видна) →
/// стена и пол на выбор → щётка за спиной → пена у бортиков (вырез фона,
/// играет; щётка за спиной ныряет в неё) → мишка в ванне → клубы пены и
/// щётка у бока → пена над ручкой → передний борт с пеной (ручка щётки у
/// бока уходит под него) → пузыри и капли из ванны (под шторкой: она их
/// прячет и, раздвигаясь, открывает) → шторка → умывальник и унитаз →
/// коврик → мишка на коврике → пар и брызги с коврика. Касаний не ловит
/// ничего, кроме стоящего мишка, — и тот только когда купания нет.
/// Пузыри к мордочке не подходят ([faceZone]).
///
/// Сцену сняли посреди купания (ушли из комнаты любым путём, уснул,
/// обустройство) — [onAbort]: главный экран засчитывает купание, если
/// мишка уже сидел в ванне. Системная настройка «убрать анимацию» — только
/// переходы прозрачностью: шторка без хода, без щётки, пара и частиц.
class BathScene extends StatefulWidget {
  const BathScene({
    super.key,
    required this.frame,
    required this.cue,
    this.mood = BearMood.normal,
    this.trait = BearTrait.active,
    this.skin = BearSkin.boy,
    this.grownScale = kFirstStepsGrownBearScale,
    this.run = 0,
    this.wall,
    this.floor,
    this.onSoaked,
    this.onWashed,
    this.onAbort,
    this.onTap,
    this.onDone,
    this.onStep,
    this.overKpShown = kOverKpShown,
    this.babyLook,
    this.tubScale = 1,
    this.potty = 0,
    this.onPottyCredit,
    this.onPottyDone,
    this.toilet = 0,
    this.onToiletCredit,
    this.onToiletDone,
    this.enterFrom,
  });

  /// Где «ребёнок» стоял в прошлой комнате (та же сцена), `null` — не
  /// важно: при входе он оттуда за 0,3 с доезжает до своего места на коврике
  /// (п. 33, `RoomEnterGlide`). Малыша не касается.
  final Rect? enterFrom;

  /// Счётчик «В туалет» (п. 29, 34, заказчик 16.12; [BathToilet]): вырос —
  /// «ребёнок» стадий 3–5 (мальчик и девочка) садится на унитаз в облачке
  /// пара. Только «ребёнок» ([babyLook] — `null`) и когда купания и горшка
  /// нет; пока сценка идёт, новые нажатия не считаются.
  final int toilet;

  /// Посидел — гигиена (тем же уходом, что горшок и подгузник).
  final VoidCallback? onToiletCredit;

  /// Снова стоит на своём месте — кнопка свободна.
  final VoidCallback? onToiletDone;

  /// Счётчик «Горшок» (п. 26, заказчик 16.12; [BathPotty]): вырос —
  /// малыш стадии 2 садится на горшок. Только при [babyLook] «сидит» и
  /// когда купания нет; пока сценка идёт, новые нажатия не считаются.
  final int potty;

  /// Сценка на «Смехе» — гигиена (тем же уходом, что подгузник).
  final VoidCallback? onPottyCredit;

  /// Горшок ушёл в пол — кнопка свободна.
  final VoidCallback? onPottyDone;

  /// Купание малыша стадии 2 (КП 4.3, 5.2; заказчик 12.12: «Да, делай
  /// купание малыша» — по раскадровке `docs/baby-stage.md`, «Купание малыша
  /// стадии 2»): на коврике сидит малыш ([NurseryBaby], как в `BathBaby`),
  /// в ванне за шторкой — целый риг мальчика ростом [tubScale] от «ребёнка»
  /// (0,8 — как голова малыша, `BabyBody.headScale`), подбородок на прежней
  /// линии пены, лапки под пеной (на бортик не ложатся). Шаги, сроки,
  /// пена, пузыри и мимика по КП — те же, что у «ребёнка»; щётка — того же
  /// размера, по плечам малыша; на коврике «Встряхнулся» сидя (головой, без
  /// качания всем телом). Риг в ванне ставится на время купания и слышит
  /// эмоции вместе с малышом на коврике. Кофту не снимаем (одежда — в
  /// конце). `null` — купается «ребёнок».
  final BabyLook? babyLook;

  /// Рост мишка в ванне — доля прежнего, вокруг подбородка ([tubChin]).
  final double tubScale;

  /// Подбородок мишка в ванне, артборд 1024 — опора [tubScale].
  static const Offset tubChin = Offset(513, 523);

  /// Кадр ванной на сцене — от него все места: коврик, ванна, слои.
  final RoomFrame frame;

  /// Играть ли сверх КП (заказчик 11.12, `docs/over-kp.md`): «Ура» и
  /// подъём лапок, «Восторг», «Радость». По умолчанию — общий переключатель
  /// [kOverKpShown]; тесты подставляют своё.
  final bool overKpShown;

  final BearFaceCue cue;
  final BearMood mood;
  final BearTrait trait;

  /// Герой (КП 2.4); проверочная плитка ленты ([BearFaceCue.hero]) его
  /// подменяет.
  final BearSkin skin;

  /// Рост стоящего «ребёнка», доля общего роста ([grownBearScale]: по
  /// стадии 0,80 / 0,88 / 0,95 — мальчик с 08.12, девочка с 12.12). По
  /// умолчанию — как «Первые шаги», 0,80.
  final double grownScale;

  /// Счётчик «Искупаться»: вырос — купание. Пока купание идёт, новые
  /// нажатия не считаются.
  final int run;

  /// Выбранные стена и пол ванной (ключи `bathWalls`, `bathFloors`);
  /// `null` — вид по умолчанию.
  final String? wall;
  final String? floor;

  /// Мишка сел в ванну — купание засчитывается, даже если из ванной
  /// сейчас уйдут.
  final VoidCallback? onSoaked;

  /// Купание кончилось: мишка на коврике отряхнулся.
  final VoidCallback? onWashed;

  /// Сцену сняли, пока купание шло. Приходит после кадра, в котором её
  /// сняли: в самом `dispose` дерево перестраивается, и звать оттуда
  /// главный экран нельзя.
  final VoidCallback? onAbort;

  /// Тап по стоящему мишке — сверх его собственной реакции на касание.
  /// ⚠ ждёт согласования: главный экран его пока не задаёт — «Любовь» и
  /// монеты за касание в ванной не идут (как до 01.12, проверка 17.11).
  final VoidCallback? onTap;

  /// Мишка доиграл, пока купания нет ([RiveBearTrial.onDone], `BearLife`).
  final VoidCallback? onDone;

  /// Шаг сменился — для проверок.
  final ValueChanged<BathStep>? onStep;

  /// Коробка мишка в ванне (артборд 1024 × 1024), доли кадра 941 × 1672.
  /// ⚠ показать заказчику: в ванне мишка мельче, чем за столом на кухне
  /// (0.50 против 0.625 артборда на кадр) — так выходит по камере.
  ///
  /// Размер — по камере (`RoomCamera`): середина ванны по глубине — на
  /// линии пола ≈0.698 (перед ванны 0.725, задняя стена 0.675), там всё в
  /// (0.698 − 0.44) / (0.87 − 0.44) = 0.60 от стоящего на коврике; стоящий —
  /// артборд в 836 px кадра, в ванне ≈502 → 512 px, масштаб 0.50 (кухня —
  /// 0.625: там стол ближе). Середина — середина ванны (x 487), смеситель за
  /// мишкой. Капюшон — y ≈610, в 75 px под нижней полкой; подбородок —
  /// ≈863, ниже — пена.
  static const double tubLeft = 231 / 941;
  static const double tubTop = 590 / 1672;
  static const double tubSide = 512 / 941;

  /// Передний борт ванны с пеной — доли кадра (`bath_layers.dart`).
  static Rect get tubFront => bathTubFront.rect;
  static String get tubFrontAsset => bathTubFront.asset;

  /// Щётка (`tool/rooms/cut_bath_v2.py`, исходник — ElevenLabs): картинка
  /// и середина щетины и конец ручки в долях картинки
  /// (`assets_src/rooms/bath_v2/brush.json`).
  static const String brushAsset = 'assets/rooms/bath/brush.webp';
  static const Size brushSize = Size(447, 258);
  static const Offset brushHead = Offset(0.792, 0.1798);
  static const Offset brushTail = Offset(0.085, 0.8217);

  /// Длина щётки от щетины до конца ручки — ед. артборда мишка в ванне
  /// (≈145 px кадра: щетина — в пятую часть мордочки).
  static const double brushLength = 290;

  /// Пена, которая играет, — гребень на переднем борту: доли картинки
  /// борта по ширине (где пена есть целиком и где сходит на нет) и по
  /// высоте (до какой доли гребень поднимается целиком и докуда сетка
  /// гнётся). Замер `tub_front.png`: гребень пены — x 0,29–0,70 (верх —
  /// y 0,14–0,21), верх бортика под пеной — y ≈0,31: ниже сетка не гнётся,
  /// бортик остаётся прямым.
  static const double foamFrom = 0.25;
  static const double foamFull = 0.33;
  static const double foamFullTo = 0.66;
  static const double foamTo = 0.72;
  static const double foamTop = 0.2;
  static const double foamBand = 0.31;

  /// Комья гребня (проверка 03.12: «пена стоит» — колыхалась одна кромка
  /// на 0–3 px): доли ширины картинки борта; середина — под подбородком —
  /// поднимается меньше, чтобы пена не наползала на мордочку.
  static const List<BathFoamLump> crestLumps = [
    BathFoamLump(0.335, 0.03, 12, hz: 1.05, slowHz: 0.41, phase: 0.3),
    BathFoamLump(0.385, 0.032, 8, hz: 0.86, slowHz: 0.29, phase: 2.1),
    BathFoamLump(0.44, 0.03, 7, hz: 1.22, slowHz: 0.53, phase: 4.4),
    BathFoamLump(0.505, 0.034, 8, hz: 0.93, slowHz: 0.37, phase: 1.2),
    BathFoamLump(0.575, 0.03, 10, hz: 1.14, slowHz: 0.47, phase: 3.3),
    BathFoamLump(0.63, 0.034, 12, hz: 0.81, slowHz: 0.33, phase: 5.2),
    BathFoamLump(0.675, 0.026, 10, hz: 1.28, slowHz: 0.58, phase: 0.9),
  ];

  /// Пена по бокам ванны — та, что на фоне [bathBase] (под мишком): сцена
  /// вырезает её из фона ([BathSideFoam]) и гнёт сеткой поверх фона, под
  /// мишком. Место, px кадра 941 × 1672: от левого края ванны до правого,
  /// сверху — с запасом над пеной, снизу — бортик.
  static const Rect sideFoamRect = Rect.fromLTRB(196, 800, 788, 945);

  /// Боковая пена поднимается целиком выше [sideFoamTop] и не гнётся ниже
  /// [sideFoamRim] (верх бортика, px кадра).
  static const double sideFoamTop = 866;
  static const double sideFoamRim = 918;

  /// Комья боковой пены, px кадра: слева и справа от мишка (под лапками
  /// они тоже ходят — лапок не задевают, мишка нарисован поверх).
  static const List<BathFoamLump> sideLumps = [
    BathFoamLump(225, 18, 7, hz: 0.97, slowHz: 0.36, phase: 1.7),
    BathFoamLump(263, 20, 10, hz: 1.18, slowHz: 0.49, phase: 4.0),
    BathFoamLump(305, 22, 10, hz: 0.84, slowHz: 0.31, phase: 0.4),
    BathFoamLump(348, 18, 8, hz: 1.09, slowHz: 0.55, phase: 2.8),
    BathFoamLump(626, 20, 9, hz: 0.91, slowHz: 0.43, phase: 3.6),
    BathFoamLump(668, 22, 10, hz: 1.25, slowHz: 0.27, phase: 5.5),
    BathFoamLump(712, 20, 10, hz: 0.88, slowHz: 0.52, phase: 2.2),
    BathFoamLump(752, 18, 7, hz: 1.13, slowHz: 0.39, phase: 0.8),
  ];

  /// Комья расходятся в стороны от своей середины на такую долю подъёма.
  static const double foamSpread = 0.3;

  /// Откуда клубы пены берут пену ([BathFx.useFoam]) — окно картинки
  /// борта, доли её ширины и высоты: гребень, где пена целиком, без
  /// прозрачного края и без бортика (замер `bath3d/tub_front.webp`: пена
  /// непрозрачна в x 0,33–0,65 при y 0,19–0,30).
  static const Rect foamSample = Rect.fromLTRB(0.336, 0.193, 0.641, 0.304);

  /// Сила игры пены: всё купание — 1; пока открывается шторка, пена
  /// взбухает до [foamSwell]; пока мишка встряхивается — плещется до
  /// [foamSlosh]; ком рядом со щёткой — сильнее до [foamBoost] раза.
  static const double foamSwell = 1.25;
  static const double foamSlosh = 1.2;
  static const double foamBoost = 1.4;

  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Насколько гнётся узел сетки борта в точке ([u], [v]) картинки: 1 —
  /// гребень пены, 0 — бортик и всё ниже [foamBand].
  static double foamWeight(double u, double v) =>
      _smooth(foamFrom, foamFull, u) *
      (1 - _smooth(foamFullTo, foamTo, u)) *
      (1 - _smooth(foamTop, foamBand, v));

  /// Насколько гнётся узел сетки боковой пены на высоте [y] (px кадра).
  static double sideFoamWeight(double y) =>
      1 - _smooth(sideFoamTop, sideFoamRim, y);

  /// Сдвиг узла сетки пены (px кадра) в точке [u] слоя (в единицах
  /// [lumps]), где сетка гнётся с силой [weight] (0…1), на секунде [t]:
  /// каждый ком поднимается и чуть расходится в стороны от своей середины.
  /// Только вверх и наружу — край пены никогда не отступает, просвета нет.
  /// [level] — общая сила (0 — пена стоит), [boost] — во сколько раз
  /// сильнее этот ком.
  static Offset foamShift(
    List<BathFoamLump> lumps,
    double u,
    double weight,
    double t, {
    double level = 1,
    double Function(BathFoamLump lump)? boost,
  }) {
    if (weight <= 0 || level <= 0) return Offset.zero;
    var dx = 0.0;
    var dy = 0.0;
    for (final k in lumps) {
      final g = k.reach(u);
      if (g < 1e-3) continue;
      final a = k.lift * k.rise(t) * g * (boost?.call(k) ?? 1);
      dy -= a;
      dx += a * foamSpread * (u - k.at) / k.width;
    }
    return Offset(dx, dy) * (weight * level);
  }

  /// Лапки на бортике (мальчик): кадр подъёма лапок `paw_up_both`, где обе
  /// руки на 30° (поза P30 лестницы, `docs/paws/plan.md`) — рукав, отворот
  /// и угол кофты на ней свои.
  static const double armsRest = 0.172;
  static const String armsClip = 'paw_up_both';

  /// «Ура» с локтями (заказчик 02.12): клип `paw_cheer_both` рига мальчика
  /// (`tool/paws/arm_clips.py`, `cheer_theta`): подъём плеча 0,05–0,8 с до
  /// 92°, оседание к 85° с локтем 62°, два взмаха 1,12–2,08 с, опускание
  /// 2,12–2,95 с (правая рука отстаёт на 2 кадра).
  /// Сцена играет его с [cheerFrom] — там лапки «Ура» стоят там же, где в
  /// позе на бортике (плечи 20,6° и 15,4°, локти уже согнуты на 20° и 10°,
  /// лапа на месте; на бортике руки прямые на 28° и 17°), до [cheerHoldAt]
  /// (взмахи кончились, руки на 85°), стоит [cheerHold] с — щётка трёт под
  /// мышками — и опускает до [cheerTo] (плечи 29° и 36°, локти почти
  /// прямые — как в конце прежнего подъёма). Секунды подобраны питоновским
  /// рендером рига: разница с позой на бортике и с концом прежнего подъёма
  /// там меньше всего. (Прежние 0,218 / 2,05 / 2,576 были под черновик
  /// клипа 03.12; у нынешнего на 0,218 с руки на 9° и 6° — в начале «Ура»
  /// лапки прыгали с бортика вниз, проверка 05.12.) Клипа в риге нет — тот
  /// же ход прежним подъёмом ([armsRest] → [upHoldAt] → [upTo]: руки на
  /// 100°, «как палки»).
  static const String cheerClip = 'paw_cheer_both';
  static const double cheerFrom = 0.296;
  static const double cheerHoldAt = 2.12;
  static const double cheerTo = 2.506;
  static const double upHoldAt = 2.0;
  static const double upTo = 2.45;
  static const double cheerHold = 0.55;

  /// Ход лапок в шаге [BathStep.cheer]: клип, откуда, где держит и докуда.
  static ({String clip, double from, double holdAt, double to}) cheerArms(
    bool cheerInRig,
  ) => cheerInRig
      ? (clip: cheerClip, from: cheerFrom, holdAt: cheerHoldAt, to: cheerTo)
      : (clip: armsClip, from: armsRest, holdAt: upHoldAt, to: upTo);

  /// Отряхивание на коврике «как собачка» (заказчик 01.12): «Встряхнулся»
  /// рига (зажмурился, уши и капюшон хлопают) — и вся коробка мишка
  /// быстро качается вокруг стоп: наклон-сдвиг [rugSway], [swayHz] раз в
  /// секунду, с [rugSwayFrom] по [rugSwayTo] секунду клипа. Клип
  /// начинается с паром у коврика ([BathStep.rugIn]), пока мишка ещё не
  /// виден: эмоция, которую он доигрывал в ванне за шторкой, уходит в покой
  /// невидимо; качаться начинает, когда уже проявился.
  static const double rugSway = 0.034;
  static const double swayHz = 6.5;
  static const double rugSwayFrom = 0.3;
  static const double rugSwayTo = 1.45;

  /// Вокруг чего качается коробка: стопы стоящего и линия бортика ванны
  /// (в ванне коробка не качается — встряхивания там нет, проверка 03.12).
  static const Alignment rugPivot = Alignment(0, 0.92);
  static const Alignment tubPivot = Alignment(0, 0.27);

  /// Слой, который качает коробку мишка, — для проверок.
  static const Key swayKey = ValueKey('bath-bear-sway');

  /// Слои сцены снизу вверх — для проверок.
  static const Key baseKey = ValueKey('bath-base');
  static const Key brushBackKey = ValueKey('bath-brush-back');
  static const Key sideFoamKey = ValueKey('bath-side-foam');
  static const Key bearKey = ValueKey('bath-bear');
  static const Key foamKey = ValueKey('bath-foam');
  static const Key foamFrontKey = ValueKey('bath-foam-front');
  static const Key tubFrontKey = ValueKey('bath-tub-front');
  static const Key fxTubKey = ValueKey('bath-fx-tub');
  static const Key curtainKey = ValueKey('bath-curtain');
  static const Key sinkKey = ValueKey('bath-sink');
  static const Key toiletKey = ValueKey('bath-toilet');
  static const Key pottyKey = ValueKey('bath-potty');
  static const Key toiletBearKey = ValueKey('bath-toilet-bear');
  static const Key rugKey = ValueKey('bath-rug');
  static const Key fxKey = ValueKey('bath-fx');

  /// Наклон-сдвиг коробки на секунде [t] качания от [from] до [to]:
  /// доля высоты, на которую верх уходит вбок. Нарастает за первые 12 %
  /// срока, с 45 % плавно затухает; вне срока — ноль.
  static double swayAt(
    double t, {
    required double from,
    required double to,
    required double amp,
    double hz = swayHz,
  }) {
    if (t <= from || t >= to) return 0;
    final u = (t - from) / (to - from);
    final rise = Curves.easeOut.transform((u / 0.12).clamp(0.0, 1.0));
    final fall =
        1 - Curves.easeInOut.transform(((u - 0.45) / 0.55).clamp(0.0, 1.0));
    return amp * rise * fall * math.sin(2 * math.pi * hz * (t - from));
  }

  /// Откуда всплывают пузыри пены сами по себе — две полосы по бокам от
  /// головы, px кадра 941 × 1672: гребень пены у бортика слева и справа.
  static const List<Rect> foamBands = [
    Rect.fromLTRB(268, 845, 372, 885),
    Rect.fromLTRB(602, 845, 706, 885),
  ];

  /// Капюшон и мордочка мишка в ванне, px кадра: пузыри к ним не подходят
  /// (проверка 01.12: кольцо пузыря лежало на глазу или на рту).
  static const Rect faceZone = Rect.fromLTRB(400, 600, 575, 870);

  /// Пузырь: наибольший радиус и наибольший увод вбок, px кадра.
  static const double bubbleMaxR = BathFx.bubbleMaxR;
  static const double bubbleMaxSway = BathFx.bubbleMaxSway;

  /// Где ручка щётки у бока уходит в пену — край гребня на борту, px кадра
  /// (левый бок; правый — зеркально по середине ванны): там над ручкой
  /// взбухает пена ([BathFxLayer.surface]) — ручка не лежит на пене, а
  /// уходит в неё.
  static const Offset collarSpot = Offset(389, 884);

  /// Где у кромки пены взбухают клубы, пока открывается шторка, px кадра:
  /// края гребня и пена у бортиков (мордочку не задевают; низ клуба уходит
  /// за бортик — пена набегает из ванны, а не лежит на бортике).
  static const List<Offset> swellSpots = [
    Offset(386, 900),
    Offset(590, 896),
    Offset(268, 902),
    Offset(706, 900),
  ];

  /// Всплеск пузырей, пока открывается шторка (проверка 03.12: «из ванны
  /// ничего не всплывает»): всё время хода шторки ([burstTime]) — пузырь
  /// каждые [burstEvery] с из пены по всей ванне слева и справа от
  /// мордочки, и ещё у каждой кромки ткани каждые [edgeEvery] с — там, где
  /// ванна только что открылась. Больше средних и больших (доли — до
  /// [burstSmall] мелкие, до [burstMid] средние), всплывают в [burstBoost]
  /// раза быстрее обычного. Они в слое под шторкой ([BathFxLayer.tub]):
  /// шторка, раздвигаясь, открывает их — пузыри движутся вместе с ходом
  /// шторки. В щели у подбородка — с [hopFrom] с мелкие пузырики
  /// выпрыгивают из пены перед грудью и лопаются, не доходя до мордочки.
  static const double burstTime = openTime;
  static const double burstEvery = 0.04;
  static const double edgeEvery = 0.035;
  static const double burstSmall = 0.25;
  static const double burstMid = 0.68;
  static const double burstBoost = 1.8;
  static const double hopFrom = 0.12;
  static const double hopEvery = 0.05;

  /// Откуда всплеск — пена у бортиков, px кадра (по x — от бортика до
  /// мордочки и от мордочки до бортика).
  static const double burstLeft = 262;
  static const double burstRight = 712;

  /// «Радость» — столько пузырей разом взлетают из пены у бортиков.
  static const int cheerBubbles = 16;

  /// Шаги, с: мишка тает на коврике и проявляется на нём; шторка
  /// открывается ([BathCurtain.openTime]); щётка за спиной; лапки вверх и
  /// щётка у боков; шторка закрывается (низ догоняет верх через
  /// [BathCurtain.lag]).
  static const double vanishTime = 0.35;
  static const double appearTime = 0.4;
  static const double openTime = BathCurtain.openTime;
  static const double scrubTime = 2.5;
  static const double cheerTime = 2.95;
  static const double closeTime = 1.0;
  static const double closeStep = closeTime + BathCurtain.lag + 0.04;

  /// Щётка у боков в шаге [BathStep.cheer] — пока лапки подняты.
  static const double sidesFrom = 0.4;
  static const double sidesTo = 2.35;

  /// «Восторг» доиграл — мишка радуется среди пузырей ([finalFace]),
  /// через столько секунд шторка начинает задёргиваться: последняя эмоция
  /// видна и до шторки, и пока шторка едет (≈1 с, мордочку она закрывает
  /// последней) — проверка 03.12: «Радость» была видна всего ≈0,5 с.
  static const double settleTime = 1.1;
  static const double girlSettleTime = 1.1;

  /// Эмоции в ванне по очереди — каждая, когда доиграла прежняя (заказчик
  /// 03.12: «в это время он радуется, разные эмоции»; проверка 03.12:
  /// «Смех» и «Щекотка» — одно лицо, конец — лицо покоя): хохочет с первой
  /// секунды (с пара на коврике) — пока открывается шторка и трёт спину;
  /// «Восторг» (глаза открыты, рот растёт по прыжкам, плечи вверх — лист
  /// «Восторг — руки вверх»), пока лапки подняты и трут под мышками —
  /// если до конца лапок ещё больше [faceRoom] с; сразу за ним «Радость»
  /// ([finalFace]: бровки вверх, «Ах!» и «хи») — среди пузырей, пока
  /// задёргивается шторка. Это — со сверх КП ([overKpShown]).
  static const List<BearFace> overKpFaces = [BearFace.laugh, BearFace.delight];
  static const BearFace overKpFinalFace = BearFace.joy;
  static const double faceRoom = 1.2;

  /// По КП (пока сверх КП скрыто, заказчик 11.12, `docs/over-kp.md`):
  /// «Восторг» и «Радость» — сверх КП. Хохочет №2 «Смехом» (радость по КП
  /// 4.8), пока открывается шторка и трёт спину; потом №10 «Любовь»
  /// (проявление любви по КП 4.8, 3,6 с); в конце, среди пузырей и пока
  /// задёргивается шторка, — снова «Смех».
  ///
  /// Решение заказчика 11.12: в ванне «Смех», потом №10 «Любовь» (обе —
  /// эмоции КП 4.8, `emo_love` 3,6 с у обоих героев): пауз нет, в ванне
  /// ≈9,6–9,8 с. «Улыбку» (№1, сверх КП) здесь не берём.
  static const List<BearFace> kpFaces = [BearFace.laugh, BearFace.tenderness];
  static const BearFace kpFinalFace = BearFace.laugh;

  /// Второй вариант купания (КП 4.7, заказчик 12.12: «Да, все действия»):
  /// те же две эмоции КП в другом порядке — «Любовь» (тёплая вода, ещё на
  /// коврике в паре) → «Смех» (щётка трёт) → «Любовь» среди пузырей. Длина
  /// та же (3,6 + 4,2 = 4,2 + 3,6), в ванне ≈9,6–9,8 с. Наугад поровну, не
  /// больше двух одинаковых подряд, первое купание после запуска — по
  /// [kpFaces] (`cue.variety.bath`). «Улыбку» в ванне не берём (11.12).
  static const List<BearFace> kpFaces2 = [BearFace.tenderness, BearFace.laugh];
  static const BearFace kpFinalFace2 = BearFace.tenderness;

  /// Мимика купания по общему переключателю [kOverKpShown].
  static const List<BearFace> faces = kOverKpShown ? overKpFaces : kpFaces;
  static const BearFace finalFace = kOverKpShown
      ? overKpFinalFace
      : kpFinalFace;

  /// Страховка эмоций, которые ждут конца клипа, с (клипы: «Смех»
  /// 4,0–4,2, «Любовь» 3,6, «Восторг» и «Радость» 3,0, «Улыбка» 2,8, «Встряхнулся»
  /// 1,4–2,0).
  static double faceLimit(BearFace face) => switch (face) {
    BearFace.laugh => 4.8,
    BearFace.delight || BearFace.joy => 3.6,
    BearFace.love => 3.4,
    BearFace.tenderness => 4.2,
    BearFace.bonusShake => shakeLimit,
    _ => face.hold + 0.6,
  };
  static const double shakeLimit = 2.6;

  /// Щётка за спиной: у плеча (вне капюшона), мазки вверх-вниз с дугой;
  /// ручка вверх и наружу. Выходит из пены и уходит в неё вдоль ручки
  /// (проверка 03.12: появлялась целиком за кадр, исчезала полупрозрачным
  /// призраком в воздухе): не тает, трогается плавно; в начале и в конце
  /// каждой стороны вся щётка с петлёй — ниже y 935 кадра, за бортом,
  /// пеной у бортиков и мишком.
  static const _Stroke _back = _Stroke(
    anchor: Offset(272, 556),
    stroke: Offset(12, -56),
    arc: Offset(-12, 6),
    dip: Offset(190, 430),
    angle: 1.617,
    rock: 0.16,
    hz: 3.0,
    front: false,
    inTime: 0.42,
    outTime: 0.4,
    fade: false,
    smooth: true,
  );

  /// Щётка у бока под мышкой (проверка 03.12: ручка лежала поверх боковой
  /// пены и обрезалась бортиком): перед боком, под поднятой рукой, щетиной
  /// к телу; ручка — вниз и внутрь, в пену перед грудью (гребень на борту
  /// её закрывает), как будто щётку держат под пеной. Мазки — вдоль тела,
  /// вниз-внутрь и обратно, почти по ручке. Выходит из пены и уходит в неё
  /// же вдоль ручки — не тает. Картинка у левого бока зеркальная.
  static const _Stroke _side = _Stroke(
    anchor: Offset(246, 516),
    stroke: Offset(20, 17),
    arc: Offset(-6, 4),
    dip: Offset(186, 116),
    angle: 0.04,
    rock: 0.06,
    hz: 2.6,
    front: true,
    mirror: true,
    inTime: 0.3,
    outTime: 0.28,
    fade: false,
  );

  /// Щётка на секунде [t] шага [step]: у левого по экрану бока первая
  /// половина срока, у правого — вторая; вне шагов со щёткой — `null`.
  static BathBrushPose? brushAt(BathStep step, double t) {
    final (stroke, from, to) = switch (step) {
      BathStep.scrubBack => (_back, 0.0, scrubTime),
      BathStep.cheer => (_side, sidesFrom, sidesTo),
      _ => (null, 0.0, 0.0),
    };
    if (stroke == null || t < from || t >= to) return null;
    final half = (to - from) / 2;
    final right = t - from >= half;
    final local = t - from - (right ? half : 0);
    final vin = (stroke.smooth ? Curves.easeInOutSine : Curves.easeOutCubic)
        .transform((local / stroke.inTime).clamp(0, 1));
    final vout = (stroke.smooth ? Curves.easeInOutSine : Curves.easeInCubic)
        .transform(
          ((local - (half - stroke.outTime)) / stroke.outTime).clamp(0, 1),
        );
    final vis = vin * (1 - vout);
    final w = 2 * math.pi * stroke.hz * local;
    final s = math.sin(w);
    // плавная щётка начинает и кончает мазать вместе с выходом из пены:
    // пока прячется, ходит только по своему пути в пену
    final amp = stroke.smooth ? vis : 1.0;
    var head =
        stroke.anchor +
        (stroke.stroke * s + stroke.arc * math.cos(w / 2)) * amp +
        stroke.dip * (1 - vis);
    var angle = stroke.angle + stroke.rock * s * amp;
    if (right) {
      head = Offset(1024 - head.dx, head.dy);
      angle = -angle;
    }
    return BathBrushPose(
      head: head,
      angle: angle,
      flip: stroke.mirror ? !right : right,
      opacity: stroke.fade
          ? (vis * 1.5).clamp(0.0, 1.0)
          : (vis > 0 ? 1.0 : 0.0),
      front: stroke.front,
      stroke: s,
      right: right,
      out: vis,
    );
  }

  /// Конец ручки щётки в позе [pose] — точка артборда мишка в ванне.
  static Offset brushTailAt(BathBrushPose pose) {
    final d = Offset(
      (brushTail.dx - brushHead.dx) * brushSize.width,
      (brushTail.dy - brushHead.dy) * brushSize.height,
    );
    final base = math.atan2(d.dy, pose.flip ? -d.dx : d.dx);
    final a = base + pose.angle;
    return pose.head + Offset(math.cos(a), math.sin(a)) * brushLength;
  }

  /// Заранее раскодировать все слои ванной и щётку — иначе шторка и борт
  /// на долю секунды запаздывали бы и показалась бы ванна с пеной.
  static Future<void> warmUp(BuildContext context) => Future.wait([
    precacheImage(const AssetImage(bathBase), context),
    BathRoom.warmUp(context, extra: const [brushAsset]),
  ]);

  @override
  State<BathScene> createState() => _BathSceneState();
}

/// Щётка на сцене: середина щетины (px сцены), наклон, зеркально ли,
/// видимость, px сцены на px картинки и слой.
typedef _BrushDraw = ({
  Offset head,
  double angle,
  bool flip,
  double opacity,
  double scale,
  bool front,
});

class _BathSceneState extends State<BathScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  final List<(ImageStream, ImageStreamListener)> _streams = [];
  ui.Image? _brushImage;
  ui.Image? _tubImage;
  BathSideFoam? _sideFoam;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _load(BathScene.brushAsset, (i) => _brushImage = i);
    _load(bathTubFront.asset, (i) {
      _tubImage = i;
      const s = BathScene.foamSample;
      _fx.useFoam(
        i,
        Rect.fromLTRB(
          s.left * i.width,
          s.top * i.height,
          s.right * i.width,
          s.bottom * i.height,
        ),
      );
    });
    _load(bathBase, (i) {
      BathSideFoam.of(bathBase, i).then((foam) {
        if (!mounted || foam == null) return;
        _sideFoam = foam;
        _art.value++;
      });
    });
  }

  void _load(String asset, void Function(ui.Image) done) {
    final stream = AssetImage(asset).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      done(info.image);
      _art.value++;
    });
    stream.addListener(listener);
    _streams.add((stream, listener));
  }

  BathStep _step = BathStep.stand;

  /// Сколько идёт текущий шаг, с.
  double _stepT = 0;

  /// Сколько мишка в ванне, с (с начала [BathStep.open]).
  double _tubT = 0;

  /// Мишка в ванне (коробка, посадка, слой под бортом).
  bool _inTub = false;

  /// Шторка: куда едет (0 — закрыта, 1 — открыта) и за сколько.
  double _curtain = 0;
  double _curtainTime = BathCurtain.openTime;

  /// Мишка доиграл — эмоция, которая этого ждала, кончилась.
  /// Обрабатывается в тике сцены: обратный вызов приходит из кадра рига.
  bool _done = false;

  /// Эмоция, конца которой ждёт сцена, сколько она идёт и какая по счёту в
  /// [_faceList].
  BearFace? _face;
  double _faceT = 0;
  int _faceIdx = 0;

  /// Слой рук — новое значение запускает его у мишка.
  BearArmPose? _arms;
  int _serial = 0;

  /// Лапки «Ура» уже опускаются.
  bool _lowering = false;

  /// В риге мальчика есть «Ура» с локтями ([RigClips]); не узнали —
  /// прежний подъём.
  bool _cheerInRig = false;

  /// На какой секунде шага мишка доиграл «встряхнулся» в ванне — от неё
  /// считается пауза с улыбкой; `null` — ещё играет.
  double? _doneAt;

  /// Девочка ли купается — решается в начале купания.
  bool _girl = false;

  /// Поднимает ли мишка лапки в шаге [BathStep.cheer]: мальчик, и только
  /// если сверх КП показано ([BathScene.overKpShown]; заказчик 11.12 —
  /// «Ура» и подъём лапок сверх КП). Иначе лапки остаются на бортике.
  bool get _pawsUp => !_girl && widget.babyLook == null && widget.overKpShown;

  /// Второй вариант мимики этого купания ([BathScene.kpFaces2]) —
  /// выбирается в начале купания.
  bool _second = false;

  /// Мимика купания: со сверх КП или по КП ([BathScene.kpFaces], вторым
  /// вариантом — [BathScene.kpFaces2]).
  List<BearFace> get _faceList => widget.overKpShown
      ? BathScene.overKpFaces
      : _second
      ? BathScene.kpFaces2
      : BathScene.kpFaces;
  BearFace get _finalFace => widget.overKpShown
      ? BathScene.overKpFinalFace
      : _second
      ? BathScene.kpFinalFace2
      : BathScene.kpFinalFace;

  /// Сколько мишка виден (0…1) — переходы под паром.
  final ValueNotifier<double> _bearOpacity = ValueNotifier(1);

  /// Наклон-сдвиг коробки мишка — отряхивание ([BathScene.swayAt]).
  final ValueNotifier<double> _sway = ValueNotifier(0);
  late final Listenable _look = Listenable.merge([_bearOpacity, _sway]);

  /// Щётка на сцене; `null` — её нет.
  final ValueNotifier<_BrushDraw?> _brush = ValueNotifier(null);

  /// Пена: время, сила игры ([BathScene.foamShift], 0 — стоит) и где по x
  /// (px кадра) трёт щётка — ком рядом с ней играет сильнее.
  final ValueNotifier<_FoamNow> _foam = ValueNotifier((
    t: 0,
    level: 0,
    brushX: null,
  ));
  double _foamClock = 0;

  /// Картинки загрузились — перерисовать слои, которые их рисуют.
  final ValueNotifier<int> _art = ValueNotifier(0);

  /// Пар, пузыри, пена, брызги — перерисовка каждый кадр без пересборки
  /// сцены.
  final BathFx _fx = BathFx();

  bool get _busy => _step != BathStep.stand;

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    // мишка на унитазе — заранее, чтобы проявился с первого кадра сценки
    if (widget.babyLook == null && !_toiletCached) {
      _toiletCached = true;
      for (final sit in [BathToilet.boy, BathToilet.girl]) {
        for (final a in [sit.bodyAsset, sit.headAsset]) {
          precacheImage(AssetImage(a), context, onError: (_, _) {});
        }
      }
    }
  }

  bool _toiletCached = false;

  @override
  void didUpdateWidget(BathScene old) {
    super.didUpdateWidget(old);
    if (widget.run != old.run &&
        !_busy &&
        _pottyMs == null &&
        _toiletMs == null) {
      _start();
    }
    if (widget.potty != old.potty &&
        !_busy &&
        _pottyMs == null &&
        _toiletMs == null &&
        widget.babyLook == BabyLook.sitting) {
      _startPotty();
    }
    if (widget.toilet != old.toilet &&
        !_busy &&
        _pottyMs == null &&
        _toiletMs == null &&
        widget.babyLook == null &&
        widget.cue.heroOr(widget.skin) == BearSkin.boy) {
      _startToilet();
    }
  }

  // --- «В туалет» (п. 29) ---------------------------------------------------

  /// Сценка туалета идёт: миллисекунды от нажатия; `null` — нет.
  double? _toiletMs;

  /// То же для слоя мишка на унитазе: −1 — слоя нет.
  final ValueNotifier<double> _toiletT = ValueNotifier(-1);
  bool _toiletCredited = false;
  bool _toiletBack = false;

  void _startToilet() {
    _toiletMs = 0;
    _toiletT.value = 0;
    _toiletCredited = _toiletBack = false;
    // тает на своём месте в паре — как перед ванной
    if (!_still) _fx.steam(_standBox, source: true);
    final u = _frameRect.width / 941;
    // облачко — у пояса сидящего: ниже на столько же, на сколько ниже пояс
    final dy = _toiletPlace.cloudDy;
    _fx.cloudOf(
      _pottyPoint(BathToilet.cloudCentre.dx, BathToilet.cloudCentre.dy + dy),
      w: BathToilet.cloudW * u,
      h: BathToilet.cloudH * u,
      puffs: [
        for (final (x, y, r) in BathToilet.lobes)
          (_pottyPoint(x, y + dy), r * u),
      ],
    );
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// Шаг сценки туалета: облачко, мишок на унитазе, гигиена, обратно.
  void _toiletStep(double dt) {
    final ms = _toiletMs;
    if (ms == null) return;
    final now = ms + dt * 1000;
    _toiletMs = now;
    _toiletT.value = now;
    final cloud = _fx.cloudNow;
    if (cloud != null) {
      final (level, spread) = BathToilet.cloudAt(now);
      cloud
        ..level = level
        ..spread = _still ? 0 : spread;
    }
    if (!_toiletCredited && now >= BathToilet.creditAt) {
      _toiletCredited = true;
      widget.onToiletCredit?.call();
    }
    if (!_toiletBack && now >= BathToilet.standAt) {
      _toiletBack = true;
      if (!_still) _fx.steam(_standBox, source: false);
    }
    if (now >= BathToilet.length) {
      _toiletMs = null;
      _toiletT.value = -1;
      _fx.clearCloud();
      widget.onToiletDone?.call();
    }
  }

  /// Чей мишка на унитазе (герой на экране) и где он: размер — от
  /// стоящего ×0,92, сиденье на крышке ([BathToilet.place]).
  ToiletSit get _toiletSit => BathToilet.of(_babySkin);

  ToiletPlace get _toiletPlace => BathToilet.place(
    _toiletSit,
    stand: widget.frame.grownBearBox(widget.grownScale),
    frame: _frameRect,
    sceneWidth: widget.frame.scene.width,
  );

  /// Мишка на унитазе в момент [ms]: картинка (тело и голова) его героя,
  /// дышит от сиденья, голова наклоняется вокруг шеи. Низ закрывает
  /// облачко ([BathToilet.lobes], слой пара над сценой).
  Widget _toiletBear(Rect frame, double ms) {
    final o = BathToilet.sitOpacity(ms);
    // «Убрать анимацию»: пара нет (BathFx), а без облачка видна посадка на
    // крышку — мишка только тает на своём месте и проявляется снова
    if (o <= 0 || _still) return const SizedBox.shrink();
    final tilt = _still ? 0.0 : BathToilet.headTilt(ms);
    final grow = _still ? 0.0 : BathToilet.breathAt(ms);
    Widget img(String asset) => Image.asset(
      asset,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
    final sit = _toiletSit;
    return Positioned.fromRect(
      key: BathScene.toiletBearKey,
      rect: _toiletPlace.rect,
      child: IgnorePointer(
        child: Opacity(
          opacity: o,
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.diagonal3Values(1, 1 + grow, 1),
            child: Stack(
              fit: StackFit.expand,
              children: [
                img(sit.bodyAsset),
                Transform.rotate(
                  angle: tilt,
                  alignment: Alignment(
                    sit.neck.dx * 2 - 1,
                    sit.neck.dy * 2 - 1,
                  ),
                  child: img(sit.headAsset),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Сценка горшка идёт: миллисекунды от нажатия; `null` — горшка нет.
  double? _pottyMs;
  final ValueNotifier<double> _pottyScale = ValueNotifier(0);
  final ValueNotifier<double> _babyLift = ValueNotifier(0);
  final ValueNotifier<double> _babyShadow = ValueNotifier(1);
  bool _pottyListen = false;
  bool _pottyLaugh = false;
  bool _pottyAway = false;

  void _startPotty() {
    _pottyMs = 0;
    _pottyListen = _pottyLaugh = _pottyAway = false;
    if (!_still) _pottySparks(up: false);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// Горшок на коврике ростом [scale]: дно всё время на полу — растёт и
  /// уходит в пол вокруг середины низа дна ([BathPotty.base]).
  Widget _potty(Rect frame, double scale) {
    final layer = BathPotty.of(_babySkin);
    final rect = BathRoom.place(frame, layer.rect);
    final base = _pottyPoint(BathPotty.base.dx, BathPotty.base.dy);
    return Positioned.fromRect(
      key: BathScene.pottyKey,
      rect: rect,
      child: IgnorePointer(
        child: Transform.scale(
          scale: scale,
          alignment: Alignment(
            (base.dx - rect.left) / rect.width * 2 - 1,
            (base.dy - rect.top) / rect.height * 2 - 1,
          ),
          child: Image.asset(
            layer.asset,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }

  /// Точка кадра 941 × 1672 на сцене.
  Offset _pottyPoint(double x, double y) =>
      _frameRect.topLeft +
      Offset(x * _frameRect.width / 941, y * _frameRect.height / 1672);

  /// Искорки: вокруг дна на коврике (горшок появляется и уходит) или
  /// вверх вокруг малыша («Смех»).
  void _pottySparks({required bool up}) {
    final u = _unit;
    const ring = [
      (300.0, 1430.0, 22.0),
      (640.0, 1420.0, 18.0),
      (250.0, 1330.0, 14.0),
      (690.0, 1320.0, 16.0),
      (470.0, 1480.0, 15.0),
      (340.0, 1480.0, 12.0),
      (600.0, 1475.0, 12.0),
    ];
    const rise = [
      (300.0, 1060.0, 20.0),
      (640.0, 1000.0, 24.0),
      (250.0, 1180.0, 14.0),
      (700.0, 1140.0, 16.0),
      (560.0, 900.0, 14.0),
      (380.0, 930.0, 13.0),
    ];
    for (final (i, (x, y, r)) in (up ? rise : ring).indexed) {
      _fx.spark(_pottyPoint(x, y), r: r * u, delay: i * 0.05);
    }
  }

  /// Шаг сценки горшка ([BathPotty]): рост, подъём малыша, эмоции, гигиена.
  void _pottyStep(double dt) {
    final ms = _pottyMs;
    if (ms == null) return;
    final now = ms + dt * 1000;
    _pottyMs = now;
    final scale = BathPotty.scaleAt(now);
    _pottyScale.value = scale;
    _babyLift.value =
        BathPotty.lift(scale, _babySkin) * _frameRect.height / 1672;
    _babyShadow.value = (1 - scale * 2).clamp(0.0, 1.0);
    if (!_pottyListen && now >= BathPotty.listenAt) {
      _pottyListen = true;
      widget.cue.show(BearFace.bonusListen);
    }
    if (!_pottyLaugh && now >= BathPotty.laughAt) {
      _pottyLaugh = true;
      widget.cue.show(BearFace.laugh);
      if (!_still) _pottySparks(up: true);
      widget.onPottyCredit?.call();
    }
    if (!_pottyAway && now >= BathPotty.awayAt) {
      _pottyAway = true;
      if (!_still) _pottySparks(up: false);
    }
    if (now >= BathPotty.length) {
      _pottyMs = null;
      _pottyScale.value = 0;
      _babyLift.value = 0;
      _babyShadow.value = 1;
      widget.onPottyDone?.call();
    }
  }

  @override
  void dispose() {
    // Сцену сняли посреди купания — сказать главному экрану после кадра:
    // сейчас дерево перестраивается.
    final abort = widget.onAbort;
    if ((_busy || _pottyMs != null || _toiletMs != null) && abort != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => abort());
    }
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _ticker.dispose();
    _bearOpacity.dispose();
    _sway.dispose();
    _brush.dispose();
    _foam.dispose();
    _art.dispose();
    _pottyScale.dispose();
    _toiletT.dispose();
    _babyLift.dispose();
    _babyShadow.dispose();
    _fx.dispose();
    super.dispose();
  }

  void _start() {
    _girl = widget.cue.heroOr(widget.skin) == BearSkin.girl;
    if (_pawsUp) {
      RigClips.has(kBoyFaceV2Asset, BathScene.cheerClip).then((v) {
        if (mounted) _cheerInRig = v;
      });
    }
    _second = !widget.overKpShown && widget.cue.variety.bath.pickSecond();
    _faceIdx = 0;
    _face = null;
    _go(BathStep.vanish);
    // хохочет с самого начала — ещё на коврике, пока тает в паре: первые
    // 0,3 с «Смеха» — мягкий переход от покоя, а когда шторка открывает
    // мордочку, он уже смеётся вовсю (вторым вариантом — так же «Любовь»)
    final first = _faceList.first;
    if (widget.babyLook != null) {
      // у малыша риг в ванне ставится этой же сборкой ([_busy]) и слушает
      // эмоции с первого своего кадра: смех — кадром позже, тогда его
      // услышат оба (малыш на коврике и риг в ванне)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == BathStep.vanish && _face == null) _play(first);
      });
    } else {
      _play(first);
    }
    if (!_still) _fx.steam(_standBox, source: true);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _go(BathStep step) {
    _step = step;
    _stepT = 0;
    _doneAt = null;
    _lastBeat = -1;
    _lastBubble = 0;
    _lastHalf = -1;
    widget.onStep?.call(step);
  }

  /// Эмоция, конца которой ждёт сцена.
  void _play(BearFace face) {
    widget.cue.show(face);
    _face = face;
    _faceT = 0;
    _done = false;
  }

  void _bearDone() {
    if (_busy) {
      _done = true;
    } else {
      widget.onDone?.call();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      0.1,
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
    );
    _last = elapsed;
    _stepT += dt;
    if (_inTub) _tubT += dt;
    _faces(dt);
    _pottyStep(dt);
    _toiletStep(dt);
    _advance();
    _brushNow();
    _fx.step(dt, _particlesOn);
    _bearOpacity.value = _opacity() * _toiletStand();
    _sway.value = _swayNow();
    _foamClock += dt;
    _foam.value = (t: _foamClock, level: _foamLevel(), brushX: _brushX());
    if (!_busy && _fx.idle && _pottyMs == null && _toiletMs == null) {
      _ticker.stop();
    }
  }

  /// Стоящий мишка во время сценки туалета: тает и снова проявляется.
  double _toiletStand() {
    final ms = _toiletMs;
    return ms == null ? 1 : BathToilet.standOpacity(ms);
  }

  bool get _particlesOn => !_still;

  /// Эмоция доиграла (или вышел её срок) — следующая по очереди, пока
  /// мишка радуется в ванне и до конца лапок есть время.
  void _faces(double dt) {
    final face = _face;
    if (face == null) return;
    _faceT += dt;
    if (!_done && _faceT < BathScene.faceLimit(face)) return;
    _face = null;
    _done = false;
    final happy = switch (_step) {
      BathStep.open || BathStep.scrubBack || BathStep.cheer => true,
      _ => false,
    };
    final left =
        BathScene.openTime + BathScene.scrubTime + BathScene.cheerTime - _tubT;
    final faces = _faceList;
    if (happy && _faceIdx + 1 < faces.length && left > BathScene.faceRoom) {
      _faceIdx++;
      _play(faces[_faceIdx]);
    }
  }

  /// Шаги купания: шторка, щётка и лапки — по времени; встряхивание и конец
  /// — по концу клипа.
  void _advance() {
    switch (_step) {
      case BathStep.stand:
        break;
      case BathStep.vanish:
        if (_stepT >= BathScene.vanishTime) {
          // в ванне, за закрытой шторкой: лапки на бортике (решение
          // заказчика 01.12, A1). Это неподвижный кадр клипа плитки №48
          // `paw_up_both` с рукавом `aop_*` — играет и пока сверх КП скрыто
          // (поза купания, КП 4.3 «умывание», не жест лапками).
          // ⚠ ждёт согласования (заказчик 11.12, `docs/over-kp.md`, «Что
          // оставлено как было»): если позу тоже считать сверх КП —
          // `_arms = _pawsUp ? BearArmPose(…) : null`, мальчик в ванне без
          // слоя рук, как девочка.
          setState(() {
            _inTub = true;
            _tubT = 0;
            _arms = _girl || widget.babyLook != null
                ? null
                : BearArmPose(
                    BathScene.armsClip,
                    at: BathScene.armsRest,
                    serial: ++_serial,
                  );
            _curtain = 1;
            _curtainTime = BathScene.openTime;
          });
          // пузыри, вспышки и капли из ванны — под шторкой: закрытая их
          // прячет, открываясь — показывает
          _fx
            ..foam = [
              for (final band in BathScene.foamBands) _frameRectOf(band),
            ]
            ..centre = _scene(BathScene.faceZone.center).dx
            ..face = _frameRectOf(BathScene.faceZone)
            ..behind = true;
          _swelled.clear();
          _lastHop = 0;
          _lastEdge = 0;
          widget.onSoaked?.call();
          _go(BathStep.open);
        }
      case BathStep.open:
        _openFx();
        if (_stepT >= BathScene.openTime) _go(BathStep.scrubBack);
      case BathStep.scrubBack:
        _scrubFx();
        if (_stepT >= BathScene.scrubTime) {
          _go(BathStep.cheer);
          _lowering = false;
          // лапки вверх — сверх КП: пока скрыто, остаются на бортике
          if (_pawsUp) {
            final a = BathScene.cheerArms(_cheerInRig);
            setState(
              () => _arms = BearArmPose(
                a.clip,
                at: a.from,
                to: a.holdAt,
                serial: ++_serial,
              ),
            );
          }
        }
      case BathStep.cheer:
        final arms = _arms;
        if (_pawsUp && !_lowering && arms != null) {
          final a = BathScene.cheerArms(arms.clip == BathScene.cheerClip);
          if (_stepT >= a.holdAt - a.from + BathScene.cheerHold) {
            _lowering = true;
            setState(
              () => _arms = BearArmPose(
                a.clip,
                at: a.holdAt,
                to: a.to,
                serial: ++_serial,
              ),
            );
          }
        }
        _scrubFx();
        // лапки опущены, щётка ушла — и «Восторг» доиграл: сразу «Радость»
        // среди пузырей (проверка 03.12: «Встряхнулся» в ванне с
        // закрытыми глазами читался как «задремал», и вместе с переходами
        // набиралось ≈2 с без радости)
        if (_stepT >= BathScene.cheerTime && _face == null) {
          _go(BathStep.shake);
          _doneAt = 0;
          _play(_finalFace);
          _cheers();
        }
      case BathStep.shake:
        // радуется среди пузырей ([BathScene.finalFace]: видна, пока
        // задёргивается шторка), потом шторка
        _shakeFx();
        final doneAt = _doneAt;
        final settle = _girl ? BathScene.girlSettleTime : BathScene.settleTime;
        if (doneAt != null && _stepT - doneAt >= settle) {
          _go(BathStep.close);
          setState(() {
            _curtain = 0;
            _curtainTime = BathScene.closeTime;
          });
        }
      case BathStep.close:
        _closeFx();
        if (_stepT >= BathScene.closeStep) {
          // за задёрнутой шторкой — на коврик, в облачке пара
          setState(() {
            _inTub = false;
            _arms = null;
          });
          _fx
            ..foam = null
            ..face = null
            ..behind = false;
          if (!_still) _fx.steam(_standBox, source: false);
          _go(BathStep.rugIn);
          // «как собачка»: зажмурился, уши и капюшон хлопают — клип рига;
          // всем телом — качание коробки ([_swayNow]). Начинается, пока
          // мишка ещё не виден: «Радость», которую он доигрывал в ванне за
          // шторкой, уходит в покой невидимо.
          _play(BearFace.bonusShake);
        }
      case BathStep.rugIn:
        _rugShakeFx();
        if (_stepT >= BathScene.appearTime) _go(BathStep.rugShake);
      case BathStep.rugShake:
        _rugShakeFx();
        if (_face == null) {
          _go(BathStep.stand);
          setState(() => _arms = null);
          widget.onWashed?.call();
        }
    }
  }

  /// Видимость мишка по шагу: тает на коврике за [BathScene.vanishTime],
  /// в ванне виден сразу (за шторкой), на коврике проявляется за 0,3 с.
  double _opacity() {
    switch (_step) {
      case BathStep.vanish:
        final u = ((_stepT - 0.05) / (BathScene.vanishTime - 0.05)).clamp(
          0.0,
          1.0,
        );
        return 1 - Curves.easeInOut.transform(u);
      case BathStep.rugIn:
        return Curves.easeInOut.transform((_stepT / 0.3).clamp(0.0, 1.0));
      default:
        return 1;
    }
  }

  /// Наклон-сдвиг коробки сейчас: на коврике — отряхивание всем телом. В
  /// ванне встряхивания больше нет (проверка 03.12) — коробка не качается.
  /// «Убрать анимацию» — без качания.
  double _swayNow() {
    if (_still) return 0;
    return switch (_step) {
      BathStep.rugIn || BathStep.rugShake => BathScene.swayAt(
        _rugT,
        from: BathScene.rugSwayFrom,
        to: BathScene.rugSwayTo,
        amp: BathScene.rugSway,
      ),
      _ => 0,
    };
  }

  /// Сила игры пены: нарастает, пока открывается шторка (взбухает до
  /// [BathScene.foamSwell]), всё купание — 1, пока мишка радуется среди
  /// пузырей — плещется сильнее, стихает, пока шторка закрывается.
  double _foamLevel() {
    if (_still || !_inTub) return 0;
    return switch (_step) {
      BathStep.open => () {
        final u = (_stepT / BathScene.openTime).clamp(0.0, 1.0);
        return Curves.easeOut.transform(u) +
            (BathScene.foamSwell - 1) * math.sin(math.pi * u);
      }(),
      BathStep.shake =>
        1 +
            (BathScene.foamSlosh - 1) *
                math.sin(math.pi * (_stepT / 1.2).clamp(0.0, 1.0)),
      BathStep.close => 1 - (_stepT / BathScene.closeTime).clamp(0.0, 1.0),
      _ => 1,
    };
  }

  /// Сколько идёт «Встряхнулся» на коврике, с: клип начинается с паром у
  /// коврика ([BathStep.rugIn]).
  double get _rugT => switch (_step) {
    BathStep.rugIn => _stepT,
    BathStep.rugShake => _stepT + BathScene.appearTime,
    _ => 0,
  };

  /// Где по x (px кадра) щётка сейчас трёт; `null` — щётки нет.
  double? _brushX() {
    final b = _brush.value;
    if (b == null) return null;
    return _framePoint(b.head).dx;
  }

  /// Щётка сейчас — на сцене, в слое за мишком или перед ним.
  void _brushNow() {
    final pose = _still || !_inTub ? null : BathScene.brushAt(_step, _stepT);
    if (pose == null || pose.opacity <= 0) {
      _brush.value = null;
      return;
    }
    final box = _box;
    // щётка — вещь: у малыша ([BathScene.tubScale]) того же размера
    final k = math.min(box.width, box.height) / 1024 / widget.tubScale;
    final img = BathScene.brushSize;
    final d = Offset(
      (BathScene.brushTail.dx - BathScene.brushHead.dx) * img.width,
      (BathScene.brushTail.dy - BathScene.brushHead.dy) * img.height,
    ).distance;
    _brush.value = (
      head: _artPoint(pose.head),
      angle: pose.angle,
      flip: pose.flip,
      opacity: pose.opacity,
      scale: BathScene.brushLength / d * k,
      front: pose.front,
    );
  }

  // --- Частицы по ходу купания ---------------------------------------------
  // Места — точки артборда мишка (1024 × 1024) в его нынешней коробке или
  // px кадра 941 × 1672.

  double _lastBubble = 0;
  double _lastHop = 0;
  double _lastEdge = 0;
  int _lastBeat = -1;
  int _lastHalf = -1;
  final Set<int> _swelled = {};

  /// Шторка открывается: из пены по всей ванне вырывается всплеск пузырей
  /// разных размеров ([BathScene.burstTime]) — они под шторкой, и шторка,
  /// раздвигаясь, открывает их на ходу; у кромок ткани, где ванна только
  /// что открылась, пузыри вырываются гуще; в щели у подбородка мелкие
  /// пузырики выпрыгивают из пены перед грудью и лопаются, не доходя до
  /// мордочки; у кромки пены, где уже открыто, взбухают клубы.
  void _openFx() {
    if (_stepT >= BathScene.openTime) return;
    final face = BathScene.faceZone;
    final r = _fx.random;
    void burst(double a, double b) {
      final k = r.nextDouble();
      _fx.bubble(
        from: _scene(
          Offset(a + r.nextDouble() * (b - a), 872 + r.nextDouble() * 30),
        ),
        size: k < BathScene.burstSmall ? 0 : (k < BathScene.burstMid ? 1 : 2),
        boost: BathScene.burstBoost,
      );
    }

    // где ткань уже ушла — внизу (низ отстаёт на [BathCurtain.lag])
    final p = Curves.easeInOutCubic.transform(
      ((_stepT - BathCurtain.lag) / BathScene.openTime).clamp(0.0, 1.0),
    );
    final gapL = BathCurtain.ringsAt(bathCurtain, p, leftPanel: true).last + 10;
    final gapR =
        BathCurtain.ringsAt(bathCurtain, p, leftPanel: false).first - 10;
    final faceL = face.left - 16;
    final faceR = face.right + 16;
    // всплеск по всей ванне — ровным темпом, сколько бы ни длился кадр
    while (_lastBubble + BathScene.burstEvery <= _stepT &&
        _lastBubble < BathScene.burstTime) {
      _lastBubble += BathScene.burstEvery;
      if (r.nextBool()) {
        burst(BathScene.burstLeft, faceL);
      } else {
        burst(faceR, BathScene.burstRight);
      }
    }
    // у кромок: ванна открылась — пузыри вырываются оттуда
    while (_lastEdge + BathScene.edgeEvery <= _stepT) {
      _lastEdge += BathScene.edgeEvery;
      if (gapL < faceL && gapL > BathScene.burstLeft - 30) {
        burst(
          math.max(BathScene.burstLeft - 30, gapL),
          math.min(faceL, gapL + 40),
        );
      }
      if (gapR > faceR && gapR < BathScene.burstRight + 30) {
        burst(
          math.max(faceR, gapR - 40),
          math.min(BathScene.burstRight + 30, gapR),
        );
      }
    }
    if (_stepT >= BathScene.hopFrom &&
        _stepT - _lastHop >= BathScene.hopEvery) {
      _lastHop = _stepT;
      _fx.bubble(
        from: _scene(
          Offset(
            face.left + 20 + r.nextDouble() * (face.width - 40),
            894 + r.nextDouble() * 10,
          ),
        ),
        low: true,
      );
    }
    for (var i = 0; i < BathScene.swellSpots.length; i++) {
      final spot = BathScene.swellSpots[i];
      if (_swelled.contains(i) || spot.dx < gapL || spot.dx > gapR) continue;
      _swelled.add(i);
      _fx.foamPuff(_scene(spot), r: (20 + r.nextDouble() * 6) * _unit);
    }
  }

  /// Сколько ещё лапки подняты в шаге [BathStep.cheer], с; `null` — лапки
  /// не поднимаются (другой шаг, девочка — у неё лапок пока нет, сверх КП
  /// скрыто — лапки на бортике).
  double? _clothLeft() {
    final arms = _arms;
    if (_step != BathStep.cheer || !_pawsUp || arms == null) return null;
    final a = BathScene.cheerArms(arms.clip == BathScene.cheerClip);
    return math.max(0.0, a.holdAt - a.from + BathScene.cheerHold - _stepT);
  }

  /// Щётка трёт: на каждый разворот мазка — клуб пены и пузырики из-под
  /// щетины (за спиной — у края плеча, у бока — у щетины), между — мелкие
  /// пузырики; из пены по бокам — пузыри сами по себе.
  void _scrubFx() {
    final pose = BathScene.brushAt(_step, _stepT);
    final r = _fx.random;
    // щётка не тает — пена и пузырики, только когда щетина вышла из пены
    if (pose != null && pose.out > 0.6) {
      final from = _step == BathStep.cheer ? BathScene.sidesFrom : 0.0;
      final to = _step == BathStep.cheer
          ? BathScene.sidesTo
          : BathScene.scrubTime;
      final half = (to - from) / 2;
      final local = (_stepT - from) % half;
      final hz = _step == BathStep.cheer
          ? BathScene._side.hz
          : BathScene._back.hz;
      final turn = (2 * hz * local + 0.5).floor();
      // за спиной щетина касается тела чуть ниже середины щётки; у бока —
      // щетина смотрит к телу, вверх и внутрь
      final side = pose.right ? -1.0 : 1.0;
      final contact = _artPoint(
        pose.head +
            (pose.front ? Offset(side * 12, -16) : Offset(side * -6, 14)),
      );
      // за спиной щетина видна в верхней половине мазка — пена там же
      final seen = pose.front || pose.stroke > -0.2;
      if (turn != _lastHalf) {
        _lastHalf = turn;
        // у бока — пена над ручкой там, где она уходит в пену гребня
        if (pose.front && turn.isOdd) {
          const spot = BathScene.collarSpot;
          // у малыша щётка у бока ближе к середине — на столько же, на
          // сколько он сам мельче ([BathScene.tubScale])
          final sx = _tubCentreX + (spot.dx - _tubCentreX) * widget.tubScale;
          final x = pose.right ? 2 * _tubCentreX - sx : sx;
          _fx.foamPuff(
            _scene(
              Offset(
                x + (r.nextDouble() - 0.5) * 12,
                spot.dy + (r.nextDouble() - 0.5) * 6,
              ),
            ),
            r: (17 + r.nextDouble() * 4) * _unit,
            life: 1.2 + r.nextDouble() * 0.3,
            front: true,
          );
        }
        // пена — на каждый второй разворот: комья не громоздятся
        // столбиком; на ткани пена ниже и шире и, оседая, сползает
        // Пена на рукаве живёт, пока лапка поднята (проверка 03.12):
        // лапка опускается — клуб остался бы висеть в воздухе над ней.
        final left = _clothLeft();
        if (seen && turn.isEven && (left == null || left >= 1.0)) {
          _fx.foamPuff(
            contact + Offset((r.nextDouble() - 0.5) * 24, 4) * _unit,
            r: (16 + r.nextDouble() * 6) * _unit,
            life: left == null
                ? null
                : math.min(left + 0.1, 1.6 + r.nextDouble() * 0.8),
            squash: 0.8,
            slide: 10 * _unit,
          );
        }
        _fx
          ..bubble(from: contact, size: 0)
          ..bubble(from: contact, size: r.nextDouble() < 0.35 ? 1 : 0);
        _fx.splash(contact, count: 1, side: pose.right ? 1 : -1);
      }
      if (_stepT - _lastBubble >= 0.11 || _stepT < _lastBubble) {
        _lastBubble = _stepT;
        _fx.bubble(from: contact, size: 0);
      }
    }
    // пузыри из пены по бокам — сами по себе
    final beat = (_stepT / 0.26).floor();
    if (beat != _lastBeat) {
      _lastBeat = beat;
      _fx.bubble();
    }
  }

  void _shakeFx() {
    final t = _stepT;
    // радуется — пузыри вокруг, больше средних и больших (проверка 03.12:
    // «к концу пузырей почти не остаётся»)
    if (t - _lastBubble >= 0.06 || t < _lastBubble) {
      _lastBubble = t;
      final k = _fx.random.nextDouble();
      _fx.bubble(size: k < 0.35 ? 0 : (k < 0.8 ? 1 : 2));
    }
  }

  /// «Радость» — пузыри разом взлетают из пены по обе стороны: мишка
  /// радуется среди пузырей.
  void _cheers() {
    final r = _fx.random;
    for (var i = 0; i < BathScene.cheerBubbles; i++) {
      final k = r.nextDouble();
      _fx.bubble(size: k < 0.25 ? 0 : (k < 0.7 ? 1 : 2), boost: 1.4);
    }
  }

  /// Шторка закрывается: пузыри, до которых дошла ткань, лопаются.
  void _closeFx() {
    final p =
        1 -
        Curves.easeInOutCubic.transform(
          (_stepT / BathScene.closeTime).clamp(0.0, 1.0),
        );
    final gapL = BathCurtain.ringsAt(bathCurtain, p, leftPanel: true).last;
    final gapR = BathCurtain.ringsAt(bathCurtain, p, leftPanel: false).first;
    final s = bathCurtain;
    final top = s.rod.top * 1672;
    final bottom = s.left.bottom * 1672;
    final wallL = s.stopLeft * 941;
    final wallR = s.stopRight * 941;
    _fx.popWhere((q) {
      final f = _framePoint(q);
      if (f.dy < top || f.dy > bottom) return false;
      return (f.dx > wallL && f.dx < gapL + 6) ||
          (f.dx < wallR && f.dx > gapR - 6);
    });
  }

  void _rugShakeFx() {
    final t = _rugT;
    // пока коробка качается — капли со всего силуэта в обе стороны
    final beat = ((t - BathScene.rugSwayFrom) / 0.07).floor();
    if (t > BathScene.rugSwayFrom &&
        t < BathScene.rugSwayTo - 0.15 &&
        beat != _lastBeat) {
      _lastBeat = beat;
      final r = _fx.random;
      for (final side in const [-1.0, 1.0]) {
        // точка на краю силуэта с этой стороны: голова или тело
        final head = r.nextDouble() < 0.5;
        final a = (r.nextDouble() - 0.5) * math.pi;
        final p = head
            ? Offset(512 + side * 250 * math.cos(a), 300 + 240 * math.sin(a))
            : Offset(512 + side * 200 * math.cos(a), 700 + 220 * math.sin(a));
        _fx.splash(_artPoint(p), count: 3, side: side, wide: true);
      }
    }
  }

  // --- Места ---------------------------------------------------------------

  Rect get _frameRect => widget.frame.rect;

  double get _unit => _frameRect.width / 941;

  /// Середина ванны по x, px кадра.
  static const double _tubCentreX =
      (BathScene.tubLeft + BathScene.tubSide / 2) * 941;

  /// px кадра → px сцены и обратно.
  Offset _scene(Offset p) {
    final f = _frameRect;
    return Offset(
      f.left + p.dx / 941 * f.width,
      f.top + p.dy / 1672 * f.height,
    );
  }

  Offset _framePoint(Offset q) {
    final f = _frameRect;
    return Offset(
      (q.dx - f.left) / f.width * 941,
      (q.dy - f.top) / f.height * 1672,
    );
  }

  Rect _frameRectOf(Rect r) =>
      Rect.fromPoints(_scene(r.topLeft), _scene(r.bottomRight));

  /// Коробка стоящего мишка — как в игровой: стоит на линии пола кадра,
  /// ростом [BathScene.grownScale] от общего (по стадиям 0,80 / 0,88 /
  /// 0,95: мальчик — заказчик 08.12, девочка так же — 12.12), стопы
  /// на прежней линии ([RoomFrame.grownBearBox]). Пар садится по ней же. В
  /// ванне ([_tubBox]) — прежний размер: туда он уходит, растаяв в паре.
  /// Чей малыш стадии 2 (заказчик 12.12: малышка девочки купается так же):
  /// герой на экране. Смена героя плиткой — новая сцена (ключ на главном
  /// экране с героем), поэтому берётся при каждой сборке.
  BearSkin get _babySkin => widget.cue.heroOr(widget.skin);

  Rect get _standBox => widget.babyLook != null
      ? _babyBox
      : widget.frame.grownBearBox(widget.grownScale);

  /// Макет: коробка сидящего малыша — артборд его головы на сцене (пар
  /// садится по ней, как у стоящего).
  Rect get _babyBox {
    final o = NurseryBaby.origin(widget.frame);
    final u = NurseryBaby.unit(widget.frame);
    return Rect.fromLTWH(o.dx, o.dy, 1024 * u, 1024 * u);
  }

  /// Коробка мишка в ванне; малыш ([BathScene.tubScale]) — мельче вокруг
  /// подбородка: подбородок на той же линии пены.
  Rect get _tubBox {
    final f = _frameRect;
    final side = BathScene.tubSide * f.width;
    final full = Rect.fromLTWH(
      f.left + BathScene.tubLeft * f.width,
      f.top + BathScene.tubTop * f.height,
      side,
      side,
    );
    final s = widget.tubScale;
    if (s == 1) return full;
    final chin = full.topLeft + BathScene.tubChin * (side / 1024);
    return Rect.fromLTWH(
      chin.dx - BathScene.tubChin.dx * side * s / 1024,
      chin.dy - BathScene.tubChin.dy * side * s / 1024,
      side * s,
      side * s,
    );
  }

  Rect get _box => _inTub ? _tubBox : _standBox;

  /// Точка артборда мишка на сцене: артборд вписан в коробку по меньшей
  /// стороне и прижат к низу (`Fit.contain`, `Alignment.bottomCenter`).
  Offset _artPoint(Offset p) {
    final box = _box;
    final s = math.min(box.width, box.height) / 1024;
    return Offset(
      box.left + (box.width - 1024 * s) / 2 + p.dx * s,
      box.bottom - 1024 * s + p.dy * s,
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frameRect;
    _fx.unit = frame.width / 941;
    final bear = Positioned.fromRect(
      key: BathScene.bearKey,
      rect: _box,
      child: RoomEnterGlide(
        from: widget.babyLook == null ? widget.enterFrom : null,
        to: _box,
        child: IgnorePointer(
          ignoring: _busy || _toiletMs != null,
          child: ListenableBuilder(
            listenable: _look,
            builder: (context, child) => Opacity(
              opacity: _bearOpacity.value,
              child: Transform(
                key: BathScene.swayKey,
                alignment: _inTub ? BathScene.tubPivot : BathScene.rugPivot,
                // сдвиг вбок пропорционально высоте над опорой
                transform: Matrix4.identity()..setEntry(0, 1, _sway.value),
                child: child,
              ),
            ),
            child: RiveBearTrial(
              cue: widget.cue,
              trait: widget.trait,
              // в ванне и пока отряхивается — радость; потом настоящее
              mood: _busy ? BearMood.happy : widget.mood,
              skin: widget.skin,
              seated: _inTub,
              tuckArms: false,
              arms: _arms,
              onTap: widget.onTap,
              onDone: _bearDone,
            ),
          ),
        ),
      ),
    );
    final baby = widget.babyLook;
    // Малыш: риг в ванне стоит только на время купания (виден только в
    // ванне), на коврике — сидящий малыш; «доиграл» — только от того, кто
    // виден.
    final tubBear = baby == null
        ? bear
        : Positioned.fromRect(
            key: BathScene.bearKey,
            rect: _tubBox,
            child: IgnorePointer(
              child: Opacity(
                opacity: _inTub ? 1 : 0,
                child: RiveBearTrial(
                  cue: widget.cue,
                  trait: widget.trait,
                  mood: BearMood.happy,
                  skin: _babySkin,
                  keepSkin: true,
                  seated: true,
                  tuckArms: false,
                  onDone: () {
                    if (_inTub) _bearDone();
                  },
                ),
              ),
            ),
          );
    final rugBear = baby == null
        ? bear
        : Positioned.fill(
            key: const ValueKey('bath-rug-baby'),
            child: IgnorePointer(
              ignoring: _busy,
              child: ValueListenableBuilder<double>(
                valueListenable: _bearOpacity,
                builder: (context, o, child) =>
                    Opacity(opacity: _inTub ? 0 : o, child: child),
                child: NurseryBaby(
                  look: baby,
                  skin: _babySkin,
                  frame: widget.frame,
                  cue: widget.cue,
                  mood: _busy ? BearMood.happy : widget.mood,
                  trait: widget.trait,
                  holdStill: _busy || _pottyMs != null,
                  lift: _babyLift,
                  shadow: _babyShadow,
                  onTap: widget.onTap,
                  onDone: () {
                    if (!_inTub) _bearDone();
                  },
                ),
              ),
            ),
          );
    final footprint = BathRoom.place(frame, BathRoom.curtainFootprint);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Комната без шторки в месте шторки: под сценой лежат те же слои
        // с закрытой шторкой ([BathRoomLayers]) — открытая шторка не
        // должна их показывать.
        Positioned.fromRect(
          key: BathScene.baseKey,
          rect: frame,
          child: IgnorePointer(
            child: ClipRect(
              clipper: _Clip(footprint.shift(-frame.topLeft)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    bathBase,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                  ),
                  ...BathRoom.surfaces(
                    Offset.zero & frame.size,
                    wall: widget.wall,
                    floor: widget.floor,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          key: BathScene.brushBackKey,
          child: IgnorePointer(
            child: CustomPaint(painter: _BrushPainter(this, front: false)),
          ),
        ),
        // пена по бокам ванны играет — над фоном и щёткой за спиной (щётка
        // ныряет в пену), под мишком (лапки на бортике не закрывает)
        Positioned.fill(
          key: BathScene.sideFoamKey,
          child: IgnorePointer(
            child: CustomPaint(painter: _SideFoamPainter(this)),
          ),
        ),
        if (baby != null) ...[if (_busy) tubBear] else if (_inTub) bear,
        // щётка у бока и клубы пены — над мишком, под бортом: низ уходит
        // в пену ванны
        Positioned.fill(
          key: BathScene.foamKey,
          child: IgnorePointer(
            child: CustomPaint(
              painter: BathFxPainter(_fx, layer: BathFxLayer.foam),
              foregroundPainter: _BrushPainter(this, front: true),
            ),
          ),
        ),
        // пена вокруг ручки щётки у бока там, где она уходит в пену
        Positioned.fill(
          key: BathScene.foamFrontKey,
          child: IgnorePointer(
            child: CustomPaint(
              painter: BathFxPainter(_fx, layer: BathFxLayer.surface),
            ),
          ),
        ),
        Positioned.fill(
          key: BathScene.tubFrontKey,
          child: IgnorePointer(
            child: CustomPaint(painter: _TubFrontPainter(this)),
          ),
        ),
        // пузыри, вспышки и капли из ванны — над бортом, под шторкой:
        // закрытая их прячет, раздвигаясь — открывает на ходу
        Positioned.fill(
          key: BathScene.fxTubKey,
          child: IgnorePointer(
            child: CustomPaint(
              painter: BathFxPainter(_fx, layer: BathFxLayer.tub),
            ),
          ),
        ),
        Positioned.fill(
          key: BathScene.curtainKey,
          child: BathCurtain(
            spec: bathCurtain,
            frame: frame,
            open: _curtain,
            duration: _curtainTime,
          ),
        ),
        BathRoom.layer(frame, bathFrontSink, key: BathScene.sinkKey),
        BathRoom.layer(frame, bathFrontToilet, key: BathScene.toiletKey),
        if (bathRug case final rug?)
          BathRoom.layer(frame, rug, key: BathScene.rugKey),
        // горшок малыша (п. 26) — на коврике, под малышом
        // Слои сценок — во всю сцену ([Positioned.fill]): пустой слой без
        // места сжал бы Stack сцены в точку, и при свободных размерах от
        // AnimatedSwitcher главного экрана вся ванная (с мишком) уезжала
        // в правый нижний угол (найдено 16.12 на стенде).
        if (baby == BabyLook.sitting)
          Positioned.fill(
            child: ValueListenableBuilder<double>(
              valueListenable: _pottyScale,
              builder: (context, scale, _) => scale <= 0
                  ? const SizedBox.shrink()
                  : Stack(
                      clipBehavior: Clip.none,
                      children: [_potty(frame, scale)],
                    ),
            ),
          ),
        // мальчик на унитазе (п. 29) — над унитазом и ковриком; низ
        // закрывает облачко пара в слое [BathScene.fxKey]
        if (baby == null)
          Positioned.fill(
            child: ValueListenableBuilder<double>(
              valueListenable: _toiletT,
              builder: (context, ms, _) => ms < 0
                  ? const SizedBox.shrink()
                  : Stack(
                      clipBehavior: Clip.none,
                      children: [_toiletBear(frame, ms)],
                    ),
            ),
          ),
        if (baby != null) rugBear else if (!_inTub) bear,
        Positioned.fill(
          key: BathScene.fxKey,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: BathFxPainter(_fx, layer: BathFxLayer.air),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Прямоугольная обрезка по заданному месту.
class _Clip extends CustomClipper<Rect> {
  const _Clip(this.rect);

  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_Clip old) => old.rect != rect;
}

/// Щётка — в своём слое: за мишком ([front] = false) или перед боком.
class _BrushPainter extends CustomPainter {
  _BrushPainter(this.scene, {required this.front})
    : super(repaint: Listenable.merge([scene._brush, scene._art]));

  final _BathSceneState scene;
  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    final b = scene._brush.value;
    final img = scene._brushImage;
    if (b == null || img == null || b.front != front) return;
    final hx = BathScene.brushHead.dx * img.width;
    final hy = BathScene.brushHead.dy * img.height;
    // картинка может быть крупнее записанной в [BathScene.brushSize]
    final k = BathScene.brushSize.width / img.width;
    canvas
      ..save()
      ..translate(b.head.dx, b.head.dy)
      ..rotate(b.angle);
    if (b.flip) canvas.scale(-1, 1);
    canvas
      ..scale(b.scale * k)
      ..translate(-hx, -hy)
      ..drawImage(
        img,
        Offset.zero,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, b.opacity),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BrushPainter old) =>
      old.scene != scene || old.front != front;
}

/// Пена сейчас: время, сила игры и где по x (px кадра) трёт щётка.
typedef _FoamNow = ({double t, double level, double? brushX});

/// Ком рядом со щёткой играет сильнее — во сколько раз ([BathScene.foamBoost]
/// у самой щётки); [xOf] — где ком по x, px кадра.
Map<BathFoamLump, double> _foamBoosts(
  List<BathFoamLump> lumps,
  double? brushX,
  double Function(BathFoamLump lump) xOf,
) => {
  for (final k in lumps)
    k: brushX == null
        ? 1.0
        : 1 +
              (BathScene.foamBoost - 1) *
                  math.exp(-math.pow((xOf(k) - brushX) / 45, 2)),
};

/// Сетка картинки: [cols] + 1 узлов в ряду, ряды — по [rows]; узел
/// ([u], [v] — доли картинки) встаёт туда, куда скажет [place].
void _drawMesh(
  Canvas canvas,
  ui.Image img,
  int cols,
  List<double> rows,
  Offset Function(double u, double v) place,
) {
  final positions = <Offset>[];
  final tex = <Offset>[];
  for (final v in rows) {
    for (var c = 0; c <= cols; c++) {
      final u = c / cols;
      positions.add(place(u, v));
      tex.add(Offset(u * img.width, v * img.height));
    }
  }
  final idx = <int>[];
  final n = cols + 1;
  for (var r = 0; r < rows.length - 1; r++) {
    for (var c = 0; c < cols; c++) {
      final a = r * n + c;
      idx.addAll([a, a + 1, a + n, a + 1, a + n + 1, a + n]);
    }
  }
  canvas.drawVertices(
    ui.Vertices(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: tex,
      indices: Uint16List.fromList(idx),
    ),
    BlendMode.srcOver,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..shader = ui.ImageShader(
        img,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
      ),
  );
}

/// Передний борт ванны с пеной: верхняя полоса картинки — сеткой, комья
/// гребня ([BathScene.crestLumps]) поднимаются и расходятся вразнобой.
/// Узлы ходят только вверх и наружу, низ полосы стоит: пена набегает на
/// мишка и оседает до своего края — просвета под ней не бывает. Бортик
/// (где пены нет и под пеной) не гнётся.
class _TubFrontPainter extends CustomPainter {
  _TubFrontPainter(this.scene)
    : super(repaint: Listenable.merge([scene._foam, scene._art]));

  final _BathSceneState scene;

  static const int cols = 48;
  static const double rowStep = 0.02;

  @override
  void paint(Canvas canvas, Size size) {
    final img = scene._tubImage;
    if (img == null) return;
    final rect = BathRoom.place(scene._frameRect, bathTubFront.rect);
    final now = scene._foam.value;
    if (now.level <= 0) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }
    final unit = scene._unit;
    final front = bathTubFront.rect;
    final boosts = _foamBoosts(
      BathScene.crestLumps,
      now.brushX,
      (k) => (front.left + k.at * front.width) * 941,
    );
    _drawMesh(
      canvas,
      img,
      cols,
      [
        for (var v = 0.0; v < BathScene.foamBand - 1e-6; v += rowStep) v,
        BathScene.foamBand,
        1,
      ],
      (u, v) {
        final d =
            BathScene.foamShift(
              BathScene.crestLumps,
              u,
              BathScene.foamWeight(u, v),
              now.t,
              level: now.level,
              boost: (k) => boosts[k]!,
            ) *
            unit;
        return Offset(
          rect.left + u * rect.width + d.dx,
          rect.top + v * rect.height + d.dy,
        );
      },
    );
  }

  @override
  bool shouldRepaint(_TubFrontPainter old) => old.scene != scene;
}

/// Пена по бокам ванны ([BathSideFoam]) — сеткой, комья
/// ([BathScene.sideLumps]) поднимаются вразнобой; только вверх и наружу,
/// бортик и края выреза стоят. Пока пена стоит — не рисуется: под ней тот
/// же фон.
class _SideFoamPainter extends CustomPainter {
  _SideFoamPainter(this.scene)
    : super(repaint: Listenable.merge([scene._foam, scene._art]));

  final _BathSceneState scene;

  static const int cols = 60;
  static const double rowStep = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final foam = scene._sideFoam;
    final now = scene._foam.value;
    if (foam == null || now.level <= 0) return;
    final r = foam.frameRect;
    final boosts = _foamBoosts(BathScene.sideLumps, now.brushX, (k) => k.at);
    // края выреза не двигаются — шва с фоном нет
    double edge(double x) =>
        BathScene._smooth(r.left, r.left + 20, x) *
        (1 - BathScene._smooth(r.right - 20, r.right, x));
    final rim = math.min(BathScene.sideFoamRim, r.bottom);
    _drawMesh(
      canvas,
      foam.image,
      cols,
      [
        for (var y = r.top; y < rim - 1e-6; y += rowStep)
          (y - r.top) / r.height,
        (rim - r.top) / r.height,
        1,
      ],
      (u, v) {
        final x = r.left + u * r.width;
        final y = r.top + v * r.height;
        final d = BathScene.foamShift(
          BathScene.sideLumps,
          x,
          BathScene.sideFoamWeight(y) * edge(x),
          now.t,
          level: now.level,
          boost: (k) => boosts[k]!,
        );
        return scene._scene(Offset(x, y) + d);
      },
    );
  }

  @override
  bool shouldRepaint(_SideFoamPainter old) => old.scene != scene;
}

/// Пена по бокам ванны, вырезанная из фона ([bathBase]) по
/// [BathScene.sideFoamRect]: сцена гнёт её сеткой поверх фона — пена у
/// бортиков тоже играет (проверка 03.12: «вся остальная пена — неподвижная
/// картинка»). Вырезается по цвету, а не отдельной картинкой — новый фон
/// (3D-ванная) вырежется так же: пена светлая и бесцветная, плитка и
/// пузыри на стене — нет. Один раз за работу приложения.
class BathSideFoam {
  BathSideFoam._(this.image, this.frameRect);

  /// Вырез: пена непрозрачна, выше неё (плитка, пузыри) — прозрачно.
  final ui.Image image;

  /// Место выреза, px кадра 941 × 1672.
  final Rect frameRect;

  static final Map<String, Future<BathSideFoam?>> _cache = {};

  /// Вырез из фона [base] (картинка [asset]); `null` — не вышло.
  static Future<BathSideFoam?> of(String asset, ui.Image base) =>
      _cache[asset] ??= _cut(base.clone());

  static Future<BathSideFoam?> _cut(ui.Image base) async {
    try {
      final k = base.width / 941;
      final r = BathScene.sideFoamRect;
      final x0 = (r.left * k).floor().clamp(0, base.width - 1);
      final y0 = (r.top * k).floor().clamp(0, base.height - 1);
      final x1 = (r.right * k).ceil().clamp(x0 + 1, base.width);
      final y1 = (r.bottom * k).ceil().clamp(y0 + 1, base.height);
      final data = await base.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      final w = x1 - x0;
      final h = y1 - y0;
      final pixels = cut(
        data.buffer.asUint8List(),
        stride: base.width,
        x0: x0,
        y0: y0,
        w: w,
        h: h,
        scale: k,
      );
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        w,
        h,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      return BathSideFoam._(
        await done.future,
        Rect.fromLTWH(x0 / k, y0 / k, w / k, h / k),
      );
    } catch (_) {
      return null;
    } finally {
      base.dispose();
    }
  }

  /// Насколько пиксель похож на пену, 0…1: светлый и бесцветный.
  static double foamness(int r, int g, int b) {
    final lo = math.min(r, math.min(g, b));
    final hi = math.max(r, math.max(g, b));
    return ((lo - 170) / 40).clamp(0.0, 1.0) *
        ((70 - (hi - lo)) / 30).clamp(0.0, 1.0);
  }

  /// Вырез пены из картинки [rgba] (строка — [stride] пикселей) по месту
  /// [x0], [y0], [w] × [h]; [scale] — px картинки на px кадра. По столбцам:
  /// сверху вниз до первой сплошной полосы пены (≈10 px кадра — тонкое
  /// кольцо пузыря на стене не в счёт) — прозрачно, у её края — по цвету,
  /// ниже — целиком (пена, бортик). Пиксели — RGBA с умноженной альфой.
  static Uint8List cut(
    Uint8List rgba, {
    required int stride,
    required int x0,
    required int y0,
    required int w,
    required int h,
    double scale = 1,
  }) {
    final out = Uint8List(w * h * 4);
    final run = math.max(4, (10 * scale).round());
    final soft = math.max(2, (3 * scale).round());
    double f(int x, int y) {
      final i = ((y0 + y) * stride + x0 + x) * 4;
      return foamness(rgba[i], rgba[i + 1], rgba[i + 2]);
    }

    for (var x = 0; x < w; x++) {
      int? top;
      var streak = 0;
      for (var y = 0; y < h; y++) {
        streak = f(x, y) > 0.6 ? streak + 1 : 0;
        if (streak >= run) {
          top = y - run + 1;
          break;
        }
      }
      if (top == null) continue;
      for (var y = math.max(0, top - soft); y < h; y++) {
        final a = y < top + soft ? f(x, y) : 1.0;
        final i = ((y0 + y) * stride + x0 + x) * 4;
        final o = (y * w + x) * 4;
        out[o] = (rgba[i] * a).round();
        out[o + 1] = (rgba[i + 1] * a).round();
        out[o + 2] = (rgba[i + 2] * a).round();
        out[o + 3] = (255 * a).round();
      }
    }
    return out;
  }
}
