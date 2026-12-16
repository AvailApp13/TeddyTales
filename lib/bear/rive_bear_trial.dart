import 'dart:math' as math;

import 'package:flutter/material.dart' hide Animation;
import 'package:rive/rive.dart';

import '../game/bear_figure.dart';
import '../widgets/figure_hit.dart';
import 'baby_idle.dart';
import 'bear_arms.dart';
import 'bear_face_logic.dart';
import 'bear_file_cache.dart';
import 'bear_idle_schedule.dart';
import 'bear_rig_spec.dart';
import 'bear_variety.dart';

/// ⚠ ПРОВЕРКА ФАЙЛА АНИМАТОРА — не финальный мишка (заказчик 26.09:
/// «ставь в игровую на проверку»).
///
/// Риг собран Rive CLI из исходника `.rev` заказчика (26.09,
/// `assets_src/rive/bear_boy_v2.rev`): фон прозрачный, скелет пересобран
/// заново, покой `idle_life` — дыхание всем телом и мягкое моргание, у
/// каждого выражения своя анимация всем телом (`emo_smile`, `emo_laugh`,
/// `emo_surprised`, `emo_sad`, `emo_chew`, `emo_lick`, `emo_yawn`,
/// `emo_sleepy`, `emo_upset`, `emo_love`). Действий ухода (еда, сон, мытьё,
/// игра) в файле пока нет. Исходник и сборка — `docs/rive-bear.md`.
///
/// Здесь: покой крутится всегда, а выражение лица накладывается поверх на
/// пару секунд — одним застывшим кадром из `face_demo` ([BearFace]).
/// Кадр, а не отрезок: в демо смех заложен с «трясучкой» (голова и тело
/// ходят ±3–4 % ширины 2,5 раза в секунду) — в комнате это читалось как
/// «бьёт током» (заказчик 26.09). Кадры подобраны там, где лицо полное, а
/// голова ближе всего к покою; вход и выход плавные.
///
/// Лицо — мимика v2 по видео Ирины (заказчик 26.10: «ровно как в видео… и
/// у мальчика, и у девочки», `docs/mimika-v2.md`): глаза с бликом, нос,
/// рот-шов, бровки, дужки, все эмоции видео (`tool/rive/face_v2.py`,
/// `clips_v2.py`). Утверждено заказчиком 01.12 («Да, только новое»):
/// прежнее лицо (`bear_boy_v2.riv`, `bear_girl.riv`) убрано из сборки.
const String kBoyFaceV2Asset = 'assets/rive/bear_boy_v3.riv';

/// Девочка JOY (КП 2.4, заказчик 14.10: «второго героя тоже так же
/// анимировать»): тот же риг и те же клипы, её слои, бант и юбка, лицо —
/// мимика v2 (`tool/rive/face_v2_girl.py`, `docs/rive-girl.md`).
const String kGirlFaceV2Asset = 'assets/rive/bear_girl_v2.riv';

/// Файл мишка нужного героя.
String bearAsset(BearSkin skin) =>
    skin == BearSkin.girl ? kGirlFaceV2Asset : kBoyFaceV2Asset;

/// Артборд в файле героя.
String bearArtboard(BearSkin skin) =>
    skin == BearSkin.girl ? 'Bear_Girl' : 'Bear_Boy';

/// Показывать ли эмоции и жесты сверх КП 22 000 $ ([BearFace.overKp]).
///
/// Решение заказчика 11.12 (`CLAUDE.md`, «Строго по ТЗ»; памятка —
/// `docs/over-kp.md`): из плиток проверочной ленты 18 — сверх КП: №13
/// «Вздрогнул», №34–45 (мимика v2 по видео Ирины), №46–50 (лапки). Их
/// «убираем, просто скрываем»: плиток в ленте нет, сцены играют замены по
/// КП (радость — №2 «Смех», нежность — №10 «Любовь», огорчение — №4
/// «Грусть»), «Вздрогнул» и жесты лапками не играют. Код, клипы рига и
/// скрипты сборки остаются. №1 «Улыбка» и №9 «Обида» — не сверх КП, они
/// остаются (уже у Ирины).
///
/// Вернуть всё как было — `true`. Это не заглушка испытаний: перед
/// публикацией не трогать.
const bool kOverKpShown = false;

/// Выражения лица — кадр `face_demo` (секунда) и сколько его держать.
enum BearFace {
  love(5.85, 1.8),
  laugh(4.4, 1.6),
  surprised(7.7, 1.5),
  sad(10.15, 2.2),
  chew(12.9, 1.4),
  lick(14.45, 1.4),
  yawn(16.35, 1.8),
  sleepy(17.5, 2.0),
  upset(19.4, 1.4),

  /// Любовь, нежность (ТЗ `emo_love_s45`, 27.09) — десятая кнопка.
  tenderness(5.85, 2.0),

  /// Поглаживание головы (ТЗ `act_pet`, 27.09): живой отклик на палец —
  /// кнопка играет «руку» по заданному пути ([_TrialPainter.scriptedPet]).
  pet(5.85, 3.4),

  /// Щекотка животика (ТЗ `act_pet_s45_b`, 27.09).
  tickle(4.4, 2.5),

  /// Резкий мазок — вздрогнул (27.09).
  startle(7.7, 0.7),

  /// Покой с настроением (ТЗ idle_happy…idle_dirty, 27.09): кнопка
  /// включает настроение, оно держится до другой кнопки настроения.
  /// ⚠ Пока только кнопками — по показателям включить позже (заказчик
  /// 27.09, вариант «Б»).
  moodHappy(0, 0),
  moodSad(0, 0),
  moodHungry(0, 0),
  moodSleepy(0, 0),
  moodDirty(0, 0),
  moodNormal(0, 0),

  /// Разнообразие покоя (ТЗ `idle_bonus_1…6`, 27.09): мишка сам раз в
  /// 15–30 с, пока его не трогают, делает что-то одно
  /// ([_TrialPainter._playBonus], когда — `BearIdleSchedule`); кнопки
  /// 20–25 — для проверки.
  bonusStretch(0, 0),
  bonusEar(0, 0),
  bonusListen(0, 0),
  bonusStep(0, 0),
  bonusShake(0, 0),
  bonusSigh(0, 0),

  /// Характер (ТЗ `idle_trait_*`, 27.09): кнопка включает характер для
  /// проверки вместо настоящего (сервер, `BearTraitTracker`); держится до
  /// другой кнопки характера.
  traitActive(0, 0),
  traitCurious(0, 0),
  traitAffectionate(0, 0),
  traitCalm(0, 0),
  traitIndependent(0, 0),
  traitReserved(0, 0),

  /// Реакции характера (ТЗ `reaction_trait_*_touch` / `*_treat`): на
  /// касание — это и тап по мишке (заказчик 27.09); на угощение.
  touch(0, 0),
  treat(0, 0),

  /// Мимика v2 (заказчик 26.10: «все эмоции, ровно как в видео»): эмоции
  /// видео Ирины, которых не было среди плиток, — свои клипы
  /// (`tool/rive/clips_v2.py`).
  joy(0, 2.5),
  delight(0, 2.5),
  tender(0, 2.5),
  kiss(0, 2.5),
  sorry(0, 2.5),
  cry(0, 2.5),
  wink(0, 2.5),
  fear(0, 2.5),
  anger(0, 2.5),
  doubt(0, 2.5),
  shy(0, 2.5),
  confused(0, 2.5),

  /// Поднятые лапки (`docs/paws/plan.md`, Р6; этап А2): плитки 46–49 (и 50 —
  /// «Ура» с локтями, ниже).
  /// Подписи — по экрану (решение 29.11, п. 1.6.7): «лапка слева» — та, что
  /// слева на экране (правая лапа самого мишки, кости `arm_l*`). Клипы —
  /// только в файле мальчика (`bear_boy_v3.riv`); у девочки их пока нет —
  /// плитки ничего не делают ([_TrialPainter.play]).
  /// Перед публикацией плитки уходят вместе с лентой; клипы 46–48 остаются
  /// для жестов, `arm_sweep_test` удаляется.
  pawUpLeft(0, 2.8),
  pawUpRight(0, 2.8),
  pawUpBoth(0, 2.8),

  /// Проверочная развёртка: обе руки 0 → 110 → 0° за 6 с (стенд снимает
  /// только плитки, отсюда и плитка).
  pawSweep(0, 6.0),

  /// «Ура» обеими лапками с согнутыми локтями (плитка 50; замечание
  /// заказчика 02.12 о ванне: «руки он поднимает как будто не руки, а
  /// палки… изгиба в локтях нет»): локоть — веер (`tool/paws/elbow.py`),
  /// клип `paw_cheer_both` — 3 с. ⚠ ждёт согласования: вид локтя и жест
  /// показать заказчику. Только у мальчика; перед публикацией плитка уходит
  /// вместе с лентой, клип остаётся для жестов.
  pawCheer(0, 3.0),

  /// Сосёт из бутылочки (кухня, новорождённый; список TestFlight, п. 21,
  /// заказчик 14.12: «чтобы соска попадала в рот, он открывал»): ротик покоя
  /// раскрывается в круглое «о» навстречу соске, шарик соски — в его
  /// середине, на каждом глотке губы и подбородок чуть подаются (клип
  /// `emo_suck`, 4,92 с: 0,25 с до соски + 4,5 с пьёт + закрылся с уходом
  /// бутылочки). Глаз не трогает — они довольно прикрыты сонным покоем.
  /// Только для сцены, плиткой в ленте не показывается ([sceneOnly]).
  suck(0, 4.92);

  const BearFace(this.frame, this.hold);

  /// Секунда `face_demo`, где выражение полное и голова стоит ровно.
  final double frame;

  /// Сколько держать, вместе с плавными входом и выходом.
  final double hold;

  /// Своя анимация в файле: её играют кости и лицо целиком, без
  /// застывшего кадра и без позы корпуса из приложения. `null` — пока нет.
  String? get clip => switch (this) {
    love => 'emo_smile',
    laugh => 'emo_laugh',
    surprised => 'emo_surprised',
    sad => 'emo_sad',
    chew => 'emo_chew',
    lick => 'emo_lick',
    yawn => 'emo_yawn',
    sleepy => 'emo_sleepy',
    upset => 'emo_upset',
    tenderness => 'emo_love',
    pet => null,
    tickle => 'act_pet_b',
    startle => 'pet_startle',
    moodHappy ||
    moodSad ||
    moodHungry ||
    moodSleepy ||
    moodDirty ||
    moodNormal => null,
    bonusStretch => 'idle_bonus_1',
    bonusEar => 'idle_bonus_2',
    bonusListen => 'idle_bonus_3',
    bonusStep => 'idle_bonus_4',
    bonusShake => 'idle_bonus_5',
    bonusSigh => 'idle_bonus_6',
    traitActive ||
    traitCurious ||
    traitAffectionate ||
    traitCalm ||
    traitIndependent ||
    traitReserved ||
    touch ||
    treat => null,
    joy => 'emo_joy',
    delight => 'emo_delight',
    tender => 'emo_tender',
    kiss => 'emo_kiss',
    sorry => 'emo_sorry',
    cry => 'emo_cry',
    wink => 'emo_wink',
    fear => 'emo_fear',
    anger => 'emo_anger',
    doubt => 'emo_doubt',
    shy => 'emo_shy',
    confused => 'emo_confused',
    pawUpLeft => 'paw_up_l',
    pawUpRight => 'paw_up_r',
    pawUpBoth => 'paw_up_both',
    pawSweep => 'arm_sweep_test',
    pawCheer => 'paw_cheer_both',
    suck => 'emo_suck',
  };

  /// Плитка поднятых лапок (46–50).
  bool get paw => switch (this) {
    pawUpLeft || pawUpRight || pawUpBoth || pawSweep || pawCheer => true,
    _ => false,
  };

  /// Сверх КП 22 000 $ (решение заказчика 11.12, `docs/over-kp.md`): №13
  /// «Вздрогнул», №34–45 (мимика v2 по видео Ирины), №46–50 (лапки) — было
  /// 18 плиток. Пока [kOverKpShown] выключен, их нет ни в ленте, ни в сценах;
  /// код и клипы остаются. №1 «Улыбка» и №9 «Обида» сюда не входят.
  /// «Восторг» (прежний №35) с 13.12 — не сверх КП: плитка 6 вместо
  /// «Смакует» ([stripFaces], заказчик 13.12), выражение по кадру заказчика.
  /// «Злость» (прежний №42) с 13.12 — тоже не скрыта: плитка в конце ленты
  /// (№33), выражение по фото заказчика — глаза-клинья без бровей (решение
  /// заказчика сверх КП, `docs/over-kp.md`).
  static const Set<BearFace> overKp = {
    startle,
    joy,
    tender,
    kiss,
    sorry,
    cry,
    wink,
    fear,
    doubt,
    shy,
    confused,
    pawUpLeft,
    pawUpRight,
    pawUpBoth,
    pawSweep,
    pawCheer,
  };

  /// Эмоция сверх КП ([overKp]).
  bool get isOverKp => overKp.contains(this);

  /// Что мишка играет вместо этой эмоции, пока сверх КП скрыто
  /// ([kOverKpShown] = `false`): эмоции КП (п. 4.8) — радость — №2 «Смех»
  /// (вместо «Радости» и «Восторга»), проявление любви — №10 «Любовь»
  /// (вместо «Нежности»), огорчение — №4 «Грусть» (вместо «Огорчения»);
  /// остальное сверх КП («Вздрогнул», лапки, прочая мимика v2) — `null`,
  /// не играть. Не сверх КП или сверх КП показано — сама эмоция.
  BearFace? kpStandIn({bool overKpShown = kOverKpShown}) {
    if (overKpShown || !isOverKp) return this;
    return switch (this) {
      joy => laugh,
      tender => tenderness,
      sorry => sad,
      _ => null,
    };
  }

  /// Плитки, которых нет у сидящего малыша стадий 1–2 (заказчик 13.12,
  /// таблица `docs/emotions-by-stage.md`, «Убрать меньше»: «когда в какой-то
  /// стадии это не работает, значит, надо убрать эту кнопку»): «Покой:
  /// грязнуля» — неухоженность по ТЗ со стадии 3; «Ушко о плечо» и
  /// «Переступил» — стоячие движения, сидя играли замену головой; шесть
  /// характеров — характер проявляется со стадии 3 (ТЗ, разд. 5), у малыша
  /// покой от плитки не меняется; «Злость» (плитка 33, 13.12) — со стадии 3
  /// (заказчик: «Плиткой в конце ленты», у малыша её нет). У мальчика и у
  /// девочки одинаково.
  static const Set<BearFace> notForBaby = {
    moodDirty,
    bonusEar,
    bonusStep,
    traitActive,
    traitCurious,
    traitAffectionate,
    traitCalm,
    traitIndependent,
    traitReserved,
    anger,
  };

  /// Плитки проверочной ленты по порядку: пока сверх КП скрыто — без
  /// [overKp]; на экране малыш стадий 1–2 ([baby]) — ещё и без
  /// [notForBaby]. Номер плитки ленты — место среди видимых, подряд на
  /// каждой стадии (заказчик 13.12: «Подряд на каждой стадии»).
  ///
  /// Плитка 6 — «Восторг» на месте «Смакует» (заказчик 13.12: «за место
  /// „смакует“ сделаем восторг»). «Смакует» как плитки нет; в игре
  /// облизывается, как было (после еды, голодный). Со сверх КП
  /// ([overKpShown]) — прежняя лента 1–50, номер = место в [BearFace].
  static List<BearFace> stripFaces({
    bool overKpShown = kOverKpShown,
    bool baby = false,
  }) => [
    for (final face in values)
      if (!overKpShown && face == lick)
        delight
      else if ((overKpShown || (face != delight && !face.isOverKp)) &&
          !(baby && notForBaby.contains(face)) &&
          !sceneOnly.contains(face))
        face,
  ];

  /// Лица только для сцен, не плитки ленты: «Сосёт» — часть кормления из
  /// бутылочки (п. 21, 14.12), отдельно его не проверяют.
  static const Set<BearFace> sceneOnly = {suck};

  /// Место плитки в прежнем порядке [BearFace] (для групп ленты): в ленте
  /// без сверх КП «Восторг» стоит на месте «Смакует», «Злость» — своей
  /// группой после «Реакций характера» ([angerStripSlot]).
  int stripSlot(List<BearFace> faces) => switch (this) {
    delight when !faces.contains(lick) => lick.index,
    anger when !faces.contains(joy) => angerStripSlot,
    _ => index,
  };

  /// Место «Злости» для групп ленты, пока сверх КП скрыто: за последней
  /// плиткой [BearFace] — своя группа «Злость» (номер ленты — подряд, 33).
  static const int angerStripSlot = 50;

  /// Заказчик утвердил — кнопка на проверочной панели больше не нужна
  /// (заказчик 27.09: «которые утвердил — прятать, показывать только новые»).
  /// Утверждены 1–33 (27.09); клипы и поведение остаются в работе.
  bool get approved => index <= treat.index;

  /// Характер, если это кнопка характера.
  BearTrait? get trait => switch (this) {
    traitActive => BearTrait.active,
    traitCurious => BearTrait.curious,
    traitAffectionate => BearTrait.affectionate,
    traitCalm => BearTrait.calm,
    traitIndependent => BearTrait.independent,
    traitReserved => BearTrait.reserved,
    _ => null,
  };

  /// Разбивка покоя — её мишка сам запускает в тишине.
  bool get bonus => name.startsWith('bonus');

  /// Какие разбивки подходят настроению (грустный не потягивается, сонный
  /// не прислушивается). Нет в таблице — подходят все.
  static const Map<String, List<BearFace>> bonusByMood = {
    'mood_sad': [bonusEar, bonusListen, bonusStep],
    'mood_hungry': [bonusListen, bonusStep, bonusShake],
    'mood_sleepy': [bonusStretch, bonusShake],
    'mood_dirty': [bonusEar, bonusShake],
  };

  /// Вход клипа в смесь с покоем, секунды (О5, разбор 11.12). «Вздрогнул» —
  /// толчок: кадр 0 его клипа — покой, рывок — на 3–6 кадре, и прежний
  /// плавный вход 0,35 с съедал его целиком (пик виден был на 12 %).
  /// Разбивки покоя — 0,3 с, остальные — 0,35 с, как было.
  double get blendIn => switch (this) {
    startle => 0.03,
    _ when bonus => 0.3,
    _ => 0.35,
  };

  /// Выход клипа в покой, секунды (О5); null — от закрытия рта клипа, как
  /// было ([_TrialPainter._mouthCloseAt]): у эмоций улыбка перетекает в
  /// улыбку петли. У толчка и разбивок тело ещё доигрывает после рта
  /// (осел, отпустил, перелёт в центр) — выход по своему времени.
  double? get blendOut => switch (this) {
    startle => 0.35,
    _ when bonus => 0.4,
    _ => null,
  };

  /// Пока играет клип, дыхание покоя приглушено до 20 % (О6): своё дыхание
  /// клипа — долгий вдох «Вздохнул», вытяжение «Потянулся», замер
  /// «Прислушался» — не спорит с обычным вдохом-выдохом.
  bool get quietBreath => switch (this) {
    bonusStretch || bonusListen || bonusSigh => true,
    _ => false,
  };

  /// Свой клип нужен мишке во весь рост (разбор 11.12): шаг с ноги на ногу
  /// и наклон корпусом к плечу. Сидя (кухня, кровать, ванна, малыш стадий
  /// 1–2 — всегда) тело спрятано или прибито, и голова поехала бы над
  /// нарисованной кофтой — сидя эти клипы не играют; по плитке играет
  /// сидячая замена ([seatedClip]).
  bool get needsStanding => switch (this) {
    bonusEar || bonusStep => true,
    _ => false,
  };

  /// Сидячая замена (пункты 3.5, 3.8; заказчик 12.12: «сидячая замена»):
  /// вместо «Переступил» — покачивание головой в ритме тех же двух шагов,
  /// вместо «Ушко о плечо» — мягкий наклон головы, ушко к плечу, те же три
  /// «потёрся». Только голова, лицо, уши и капюшон — корпус, таз, плечи и
  /// стопы сидя не двигаются. Клипы собраны из дорожек стоячих
  /// (`tool/rive/clips_bonus_v2.py`: `ear_seat_body`, `step_seat_body`); в
  /// файле без них — ничего.
  String? get seatedClip => switch (this) {
    bonusEar => 'idle_bonus_2_seat',
    bonusStep => 'idle_bonus_4_seat',
    _ => null,
  };

  /// Само по себе сидя не выпадает: «Потянулся» сидя — только проснувшись
  /// (пробуждение `BearLife.wakeSequence`: в кровати или за столом, куда
  /// позвали): голова назад, зевок, плечи; подъём таза сидя прибит
  /// ([_TrialPainter.seated]).
  bool get standingPick => needsStanding || this == bonusStretch;

  /// Плитка, чей клип — [name] (для краёв смеси, О5).
  static BearFace? ofClip(String name) => _byClip[name];

  static final Map<String, BearFace> _byClip = {
    for (final face in values) ...{
      if (face.clip != null) face.clip!: face,
      if (face.seatedClip != null) face.seatedClip!: face,
    },
  };

  /// Петля настроения в файле, если это кнопка настроения.
  String? get mood => switch (this) {
    moodHappy => 'mood_happy',
    moodSad => 'mood_sad',
    moodHungry => 'mood_hungry',
    moodSleepy => 'mood_sleepy',
    moodDirty => 'mood_dirty',
    moodNormal => 'mood_normal',
    _ => null,
  };

  /// Подпись на проверочной ленте эмоций (`EmotionTestStrip`).
  String get label => switch (this) {
    love => 'Улыбка',
    laugh => 'Смех',
    surprised => 'Удивление',
    sad => 'Грусть',
    chew => 'Жуёт',
    lick => 'Смакует',
    yawn => 'Зевок',
    sleepy => 'Сонный',
    upset => 'Обида',
    tenderness => 'Любовь',
    pet => 'Гладим',
    tickle => 'Щекотка',
    startle => 'Вздрогнул',
    moodHappy => 'Покой: радость',
    moodSad => 'Покой: грусть',
    moodHungry => 'Покой: голод',
    moodSleepy => 'Покой: сон',
    moodDirty => 'Покой: грязнуля',
    moodNormal => 'Покой: обычный',
    bonusStretch => 'Потянулся',
    bonusEar => 'Ушко о плечо',
    bonusListen => 'Прислушался',
    bonusStep => 'Переступил',
    bonusShake => 'Встряхнулся',
    bonusSigh => 'Вздохнул',
    traitActive => 'Активный',
    traitCurious => 'Любознательный',
    traitAffectionate => 'Ласковый',
    traitCalm => 'Спокойный',
    traitIndependent => 'Самостоятельный',
    traitReserved => 'Замкнутый',
    touch => 'Касание',
    treat => 'Угощение',
    joy => 'Радость',
    delight => 'Восторг',
    tender => 'Нежность',
    kiss => 'Поцелуй',
    sorry => 'Огорчение',
    cry => 'Плач',
    wink => 'Подмигивание',
    fear => 'Испуг',
    anger => 'Злость',
    doubt => 'Сомнение',
    shy => 'Смущение',
    confused => 'Растерянность',
    pawUpLeft => 'Лапка слева',
    pawUpRight => 'Лапка справа',
    pawUpBoth => 'Обе лапки',
    pawSweep => 'Развёртка лапок',
    pawCheer => 'Ура (лапки с локтями)',
    suck => 'Сосёт',
  };

  /// Подпись для героя: у девочки — в женском роде (заказчик 14.10:
  /// «подписи сделай в женском роде»).
  String labelFor(BearSkin hero) {
    if (hero != BearSkin.girl) return label;
    return switch (this) {
      sleepy => 'Сонная',
      startle => 'Вздрогнула',
      bonusStretch => 'Потянулась',
      bonusListen => 'Прислушалась',
      bonusStep => 'Переступила',
      bonusShake => 'Встряхнулась',
      bonusSigh => 'Вздохнула',
      traitActive => 'Активная',
      traitCurious => 'Любознательная',
      traitAffectionate => 'Ласковая',
      traitCalm => 'Спокойная',
      traitIndependent => 'Самостоятельная',
      traitReserved => 'Замкнутая',
      _ => label,
    };
  }

  /// Поза тела на эмоцию (заказчик 26.09: «плавно, как в Томе»): лицо в
  /// файле только подменяется, поэтому эмоцию играет корпус — наклон,
  /// сжатие-растяжение, подъём.
  BodyPose get pose => switch (this) {
    love => const BodyPose(tilt: 3.5, stretch: 0.025, lift: 0.012),
    laugh => const BodyPose(tilt: -1.5, stretch: 0.04, lift: 0.022),
    surprised => const BodyPose(stretch: 0.055, lift: 0.028),
    sad => const BodyPose(tilt: -2.5, stretch: -0.03, lift: -0.008),
    chew => const BodyPose(stretch: -0.012),
    lick => const BodyPose(tilt: -3, stretch: 0.01),
    yawn => const BodyPose(tilt: 2, stretch: 0.045, lift: 0.01),
    sleepy => const BodyPose(tilt: 3, stretch: -0.025, lift: -0.006),
    upset => const BodyPose(stretch: -0.04, lift: -0.004),
    tenderness => const BodyPose(tilt: 3.5, stretch: 0.02, lift: 0.01),
    _ => const BodyPose(),
  };
}

/// Сила клипа поверх покоя в момент [t] (О5, разбор 11.12): вход за
/// [blendIn] с от начала, выход за [blendOut] с до конца, по плавной
/// кривой. У короткого клипа вход и выход перекрываются — берётся меньшее
/// (w = min), без скачка с ветки на ветку: раньше у «Вздрогнул» на 0,35 с
/// сила за кадр падала с 97 до 78 %.
@visibleForTesting
double clipEdgeWeight(
  double t,
  double duration,
  double blendIn,
  double blendOut,
) {
  final rise = blendIn <= 0 ? 1.0 : t / blendIn;
  final fall = blendOut <= 0 ? 1.0 : (duration - t) / blendOut;
  return Curves.easeInOut.transform(math.min(rise, fall).clamp(0.0, 1.0));
}

/// События петель настроения и характера (О6, разбор 11.12): когда в
/// 12-секундной петле что-то происходит — клевок, зевок, медленное моргание,
/// подскок, тяжёлый вздох, причмокивание, отряхивание, кивок, взгляд
/// украдкой; секунды петли, с запасом, у мальчика и девочки вместе
/// (`tool/rive/rebuild_rig.py`, `girl_emotions.py`, `clips_v2.py`).
/// Ровное покачивание, оглядывание по сторонам, наклоны головы и пружинка
/// на носочках — не события: это сам характер. Петли характера — с 12.12
/// заново (`tool/rive/clips_traits_v2.py`, список по TestFlight, п. 3.11,
/// 3.13), окна — по их кадрам.
const Map<String, List<(double, double)>> kLoopEvents = {
  // медленное моргание 1,9–3,1 и 6,6–8,1; клевок 3,8–6,2; зевок 7,8–10,2
  'mood_sleepy': [(1.8, 3.2), (3.8, 6.4), (6.5, 10.4)],
  // дремотная улыбка и дрёма новорождённого — та же сонная петля (п. 27,
  // п. 31, 16.12)
  'mood_sleepy_smile': [(1.8, 3.2), (3.8, 6.4), (6.5, 10.4)],
  'mood_doze': [(1.8, 3.2), (3.8, 6.4), (6.5, 10.4)],
  'mood_happy': [(9.3, 10.6)],
  'mood_sad': [(5.3, 9.2)],
  'mood_hungry': [(5.6, 9.0), (9.4, 11.6)],
  'mood_dirty': [(3.6, 8.2)],
  // присел — прыжок — приземлился, широкая улыбка 9,7–11,2
  'idle_trait_active': [(9.6, 11.3)],
  // взгляд вверх с «о» 6,05–7,45
  'idle_trait_curious': [(6.0, 7.5)],
  // счастливые вздохи с дужками 2,3–4,4 и 8,3–10,4
  'idle_trait_affectionate': [(2.3, 4.4), (8.3, 10.4)],
  // кивки 2,0–4,7 и 7,7–10,3, медленное моргание 5,8–6,6
  'idle_trait_calm': [(1.9, 4.7), (5.8, 6.6), (7.6, 10.4)],
  // дёрнул ухом 4,1–4,3 и 10,6–10,8, вскинул голову 8,3–9,0
  'idle_trait_independent': [(4.0, 4.3), (8.3, 9.1), (10.5, 10.8)],
  // робкие взгляды на зрителя 3,5–5,4 и 9,0–10,3
  'idle_trait_reserved': [(3.4, 5.4), (9.0, 10.4)],
};

/// Петля [loop] в момент [t] (с) — в тихом месте: события нет, и следующее
/// начнётся не раньше чем через [lead] с (успеет погаснуть тихая копия).
/// Петля без событий тиха всегда.
@visibleForTesting
bool loopQuietAt(
  String loop,
  double t, {
  double lead = 0.6,
  double period = 12,
}) {
  final x = t % period;
  for (final (a, b) in kLoopEvents[loop] ?? const <(double, double)>[]) {
    if ((x - a) % period <= b - a) return false;
    if ((a - x) % period < lead) return false;
  }
  return true;
}

/// Самый длинный тихий отрезок петли [loop]: (откуда, сколько секунд) —
/// от конца события до начала следующего; null — у петли нет событий.
@visibleForTesting
(double, double)? loopQuietSpan(String loop, {double period = 12}) {
  final events = [...?kLoopEvents[loop]]..sort((p, q) => p.$1.compareTo(q.$1));
  if (events.isEmpty) return null;
  (double, double)? best;
  for (var i = 0; i < events.length; i++) {
    final end = events[i].$2;
    final next = events[(i + 1) % events.length].$1;
    final gap = (next - end) % period;
    if (best == null || gap > best.$2) best = (end, gap);
  }
  return best;
}

/// Петля покоя «ребёнка» (стадии 3–5; малыш и сон — свои): особое
/// настроение [moodPick] важнее характера, при обычном играет петля
/// характера `idle_trait_*`. [traitOverMood] — характер выбран проверочной
/// плиткой позже плитки настроения (пункты 3.11 и 3.13 списка по TestFlight
/// 12.12): тогда петля характера и при особом настроении. [has] — есть ли
/// петля в файле.
@visibleForTesting
String childLoopName({
  required String moodPick,
  required BearTrait trait,
  required bool traitOverMood,
  required bool Function(String) has,
}) {
  if (moodPick != 'mood_normal' && !traitOverMood) return moodPick;
  final name = 'idle_trait_${trait.name}';
  if (has(name)) return name;
  return has(moodPick) ? moodPick : 'mood_normal';
}

/// Где гладят: голова — ласка, животик — щекотно.
enum _PetZone { head, belly }

/// Поза корпуса: наклон в градусах (плюс — вправо), растяжение по высоте
/// (минус — сжался, ширина меняется обратно, объём сохраняется) и подъём —
/// доля высоты мишки.
class BodyPose {
  const BodyPose({this.tilt = 0, this.stretch = 0, this.lift = 0});

  final double tilt;
  final double stretch;
  final double lift;
}

/// Слой рук поверх эмоций ([RiveBearTrial.arms]; ванна, заказчик 01.12):
/// клип лапок [clip] держится на секунде [at] — или, если задано [to],
/// играет отрезок от [at] до [to] со своей скоростью и остаётся на [to].
/// Эмоции, петли и покой идут как шли — слой ставит только то, что ключует
/// клип лапок (руки, локти, кисти, ключицы, бок), и до формы рукава: рукав,
/// бок, отворот, угол кофты и предел сгиба локтя идут за углом руки
/// (`_resolveArms`), как у плиток 46–50. Новый [serial] с теми же числами —
/// отрезок заново.
///
/// У девочки клипов лапок нет — слой ничего не делает (⚠ лапки девочки —
/// дорожка «лапки девочки», `docs/paws/plan.md`, разд. 10).
@immutable
class BearArmPose {
  const BearArmPose(this.clip, {required this.at, this.to, this.serial = 0});

  final String clip;
  final double at;
  final double? to;
  final int serial;

  @override
  bool operator ==(Object other) =>
      other is BearArmPose &&
      other.clip == clip &&
      other.at == at &&
      other.to == to &&
      other.serial == serial;

  @override
  int get hashCode => Object.hash(clip, at, to, serial);
}

/// Кто просит выражение: экран дёргает [show], мишка откликается.
class BearFaceCue extends ChangeNotifier {
  BearFaceCue({BearVariety? variety}) : variety = variety ?? BearVariety();

  BearFace? _face;
  int _serial = 0;
  bool _userTap = false;

  BearFace? get face => _face;
  int get serial => _serial;

  /// Разные реакции на повторные действия (КП 4.7, заказчик 12.12): один
  /// счёт «подряд» на все комнаты — тап, еда, бутылочка, игра, купание,
  /// пробуждение.
  final BearVariety variety;

  /// Последний сигнал — касание игрока ([tap]): мишка сам выбирает ответ
  /// ([BearVariety.tapFace]). Сигнал [show] с [BearFace.touch] — ровно №31
  /// (шаг «Поиграть», плитка ленты).
  bool get userTap => _userTap;

  /// ⚠ Проверка второго героя (заказчик 14.10): какого героя показать
  /// вместо настоящего (пол выдаёт сервер при рождении, КП 2.4) — плитка
  /// «Мальчик / Девочка» в проверочной ленте эмоций; null — настоящий.
  /// Держится до перезапуска, как кнопки характера, на сервер не уходит.
  /// Снять вместе с лентой перед публикацией.
  final ValueNotifier<BearSkin?> hero = ValueNotifier<BearSkin?>(null);

  /// ⚠ Проверка малыша (заказчик 01.12: «сначала показать Ирине вживую»):
  /// какую стадию показать вместо настоящей — плитка «Ребёнок →
  /// Новорождённый → Малыш» в проверочной ленте эмоций; null — настоящая
  /// (с 05.12 `kBabyByStage` включён: стадии 1–2 сами показывают малыша,
  /// с 12.12 и у девочки). Вид во всех комнатах и
  /// кнопки кухни и ванной этой стадии; держится до перезапуска, на сервер
  /// не уходит. «Ребёнок» хранится как [BearStage.growing]. Снять вместе с
  /// лентой перед публикацией (`docs/baby-stage.md`).
  final ValueNotifier<BearStage?> stage = ValueNotifier<BearStage?>(null);

  void show(BearFace face) {
    _face = face;
    _userTap = false;
    _serial++;
    notifyListeners();
  }

  /// Игрок коснулся мишка (кухня — тап по мишку за столом): ответ — по
  /// правилам [BearVariety.tapFace], один на всех мишек этого сигнала.
  void tap() {
    _face = BearFace.touch;
    _userTap = true;
    _serial++;
    notifyListeners();
  }

  /// Мишки, которые сейчас что-то играют: эмоцию, реакцию, своё движение
  /// (разбивку покоя, эмоцию «сам по себе»), ласку. Сообщает каждый
  /// Rive-мишка, слушающий этот cue ([RiveBearTrial]); ушёл с экрана —
  /// снимается.
  final Set<Object> _busyBears = <Object>{};

  /// Кто-то из мишек на экране сейчас что-то играет. Сигналы «обрадуйся» и
  /// «удивись» (КП 4.8, `BearAccentQueue`) ждут, пока все свободны: новая
  /// эмоция поверх идущей вернула бы её в покой скачком.
  bool get bearBusy => _busyBears.isNotEmpty;

  /// Мишка [bear] занят или свободен. Слушателей не будит: они сыграли бы
  /// [face] заново.
  void reportBusy(Object bear, bool busy) {
    if (busy) {
      _busyBears.add(bear);
    } else {
      _busyBears.remove(bear);
    }
  }

  /// Герой на экране: проверочный, если выбран, иначе настоящий [skin].
  BearSkin heroOr(BearSkin skin) => hero.value ?? skin;

  @override
  void dispose() {
    hero.dispose();
    stage.dispose();
    super.dispose();
  }
}

class RiveBearTrial extends StatefulWidget {
  const RiveBearTrial({
    super.key,
    required this.cue,
    this.trait = BearTrait.active,
    this.mood = BearMood.normal,
    this.seated = false,
    this.tuckArms,
    this.asleep = false,
    this.headOnly = false,
    this.heartOnBody = false,
    this.armsAtRest = false,
    this.holdStill = false,
    this.keepSkin = false,
    this.mouthSpot,
    this.breath,
    this.reachBottom,
    this.onTap,
    this.onDone,
    this.skin = BearSkin.boy,
    this.arms,
    this.hitFigureOnly = false,
    this.touch,
    this.baby,
    this.newborn = false,
  });

  /// Новорождённый (колыбель; в игровой и на кухне это говорит [baby]):
  /// на тап — только тихие ответы (КП 4.7, `BearVariety.tapFace`).
  final bool newborn;

  /// Свой покой малыша стадий 1–2 ([BabyIdle], КП 4.2, заказчик 12.12):
  /// темп дыхания по возрасту, без характера в покое, новорождённый
  /// дремлет. null — «ребёнок», как было. [mood] — настоящее настроение:
  /// что из него показать малышу, решает [BabyIdle].
  final BabyIdle? baby;

  /// Нажатие ловится только по фигуре мишка, а не во всём его квадрате
  /// (U-22, заказчик 06.12): рядом стоящая мебель и пустая стена касание
  /// получают сами. Фигура — снимок рига ([childBoyFigure],
  /// [childGirlFigure]; у головы без тела — [babyHeadFigure] и у девочки
  /// [babyHeadGirlFigure]),
  /// `tool/bear_figure.py`.
  final bool hitFigureOnly;

  /// Касание пришло не в саму голову, а в нарисованное тело вокруг неё
  /// (малыш в игровой, `NurseryBaby`): каждый сигнал — та же реакция на
  /// касание, что и тап по голове.
  final Listenable? touch;

  /// Руки сидящего укорочены и почти не повёрнуты — уходят под край одеяла
  /// («Сон», 11.10). `null` — как [seated]. В ванне мишка сидит (спокойное
  /// дыхание, таз без подскоков), но руки целые: лапки лежат на бортике
  /// (заказчик 01.12) — там `false`.
  final bool? tuckArms;

  /// Слой рук поверх эмоций — ванна: лапки на бортике и «трёт» ([BearArmPose]).
  /// `null` — руки ведут клипы, как всегда.
  final BearArmPose? arms;

  /// Герой (КП 2.4): мальчик или девочка — свой файл рига. Проверочная
  /// плитка ленты ([BearFaceCue.hero]) подменяет его до перезапуска.
  final BearSkin skin;

  /// Уложили спать («Сон», заказчик 10.10): сначала сонное настроение —
  /// тяжёлые веки, медленное моргание, — потом засыпает: петля сна
  /// `idle_asleep`, глаза закрыты. Сняли — глаза открываются быстро, покой
  /// возвращается. Пока спит, эмоции и разбивки покоя не идут.
  final bool asleep;

  /// Только голова в капюшоне (кухня, заказчик 11.10: «возьми предыдущего
  /// мишку, его одежду… наложи»): тело рига гаснет (поза `pose_body_off`),
  /// под голову кладётся кофта с рукавами и лапами прежнего мишка.
  final bool headOnly;

  /// Тело под головой — картинка на виду (малыш стадий 1–2 в игровой и на
  /// коврике в ванной, `NurseryBaby`): при [headOnly] сердце «Любви» на
  /// груди, его ореол и отсвет на подбородке горят — тело гасит поза
  /// `pose_body_off_heart` (сердце не трогает). Список по TestFlight 12.12,
  /// п. 13: у малыша сердце гасло вместе с телом рига — у девочки с 12.12
  /// («Вариант №1»; до того на стадии 1 она стояла «ребёнком» с сердцем).
  /// На кухне, в кровати и колыбели тело закрыто столом и одеялом — там
  /// `false`, сердце гаснет с телом. В файле без позы — как прежде.
  final bool heartOnBody;

  /// Руки, бока и ключицы рига стоят в покое — за кухонным столом
  /// (`KitchenBear`, `KitchenBaby`; список по TestFlight 12.12, п. 5). Тело
  /// рига там спрятано ([headOnly]), под головой — неподвижная кофта, а низ
  /// капюшона пришит к горловине весами кофты рига, у плеч — и весами рук
  /// (`hood_neck`, `armness` в `tool/rive/rebuild_rig.py`): невидимые руки
  /// поднимались в «Потянулся», «Смехе», «Зевке» и укладывались за стол
  /// (укладка рук сидящего), и углы капюшона рвались шипами и «крыльями»
  /// поверх прежней кофты. Теперь после всех смешиваний кости рук, боков и
  /// ключиц возвращаются в позу привязки, укладки нет: капюшон ходит с
  /// головой и грудью, на плечах лежит ровно. Голова, лицо, уши, дыхание —
  /// как были.
  final bool armsAtRest;

  /// Своих движений не начинать — ни разбивок покоя, ни эмоций «сам по
  /// себе», ни зевка сонной петли: малыш пьёт из бутылочки (`KitchenBaby`,
  /// 01.12), соска стоит у рта, а «Потянулся», «Встряхнулся» или зевок
  /// посреди питья увели бы голову от неё и раскрыли рот за бутылочкой.
  /// Своё движение, которое уже шло, возвращается в покой — как перед
  /// любой новой эмоцией; сонная петля плавно переходит на свой тихий
  /// отрезок. Эмоции по кнопке и по событию идут как всегда — на время
  /// кормления их не пускает сам экран (`BearLife.muted`).
  final bool holdStill;

  /// Герой — всегда [skin]: плитка «Мальчик / Девочка» ([BearFaceCue.hero])
  /// файл не меняет. Для малыша (`NurseryBaby`, `KitchenBaby`): его тело —
  /// только мальчика, и пока малыш гаснет после смены героя, голова не
  /// должна успеть стать девочкой (проверка 01.12).
  final bool keepSkin;

  /// Где сейчас рот мишка — артборд 1024, каждый кадр: начало кости
  /// `mouth` (в покое (514; 504), [mouthRest]). Для того, что держится у
  /// рта: соска бутылочки малыша (`KitchenBaby`) идёт за ртом, когда голова
  /// дышит, покачивается и оглядывается, — иначе рот выезжал из-под крышки
  /// бутылочки (кадры 01.12: оглянулся — рот правее на 25 ед.).
  final ValueNotifier<Offset>? mouthSpot;

  /// Рот в покое — начало кости `mouth` (`tool/rive/rebuild_rig.py`).
  static const Offset mouthRest = Offset(514, 504);

  /// Дыхание мишка для слоёв вокруг него (одеяло спальни, кофта за
  /// кухонным столом): каждый кадр — насколько он сейчас вдохнул, от −1
  /// (конец выдоха) до +1 (вершина вдоха в игровой; за столом размах 0,6,
  /// во сне свой), вздохи и зевки эмоций прибавляются. Из кости вдоха
  /// рига — слои дышат ровно с ним.
  final ValueNotifier<double>? breath;

  /// Ниже этой линии (в координатах артборда 1024) мишку не видно — на
  /// кухне там скатерть: ласка и щекотка оттуда не начинаются.
  final double? reachBottom;

  /// Сидит за столом (кухня) или лежит в кровати («Сон»): вертикальные
  /// подскоки корпуса гасятся — пружинка «активного», прыжок «радости»,
  /// подскоки реакций. Дышит спокойно — петля `idle_calm`: вдох-выдох 6 с
  /// вместо 3 с игровой и мельче (заказчик 11.10: «на кухне и в спальне
  /// дыхание намного медленнее, в основной комнате оставь»). Голова, уши,
  /// лицо, моргание и покачивания в стороны — как в игровой.
  final bool seated;

  final BearFaceCue cue;

  /// Состояние покоя по показателям (`BearLife`, с гистерезисом): петля
  /// `mood_*`; обычное — покой характера.
  final BearMood mood;

  /// Характер мишки (КП 7.1–7.4): покой, реакции, разбивки. ⚠ ждёт
  /// согласования: по ТЗ характер виден только на стадиях 4–5; пока
  /// Rive-мишка один на все стадии — показываем всегда (заказчик 27.09).
  final BearTrait trait;

  /// Касание мишки (КП 3.1).
  final VoidCallback? onTap;

  /// Мишка доиграл: эмоция или реакция кончилась по своим кадрам (или
  /// после неё — то, что её перебило: касание, ласка), и больше ничего не
  /// идёт. Приходит и после собственных движений мишка (разбивка покоя,
  /// эмоция «сам по себе») — кому важно своё, сверяет сам, как кухня
  /// флагом еды. Кухня ведёт по нему цепочку еды: «Жуёт» → реакция — не по
  /// настенным таймерам, которые срезали хвост жевания.
  final VoidCallback? onDone;

  @override
  State<RiveBearTrial> createState() => _RiveBearTrialState();
}

class _RiveBearTrialState extends State<RiveBearTrial>
    with SingleTickerProviderStateMixin {
  File? _file;

  /// Чей файл загружен ([_file]), какой это файл и какой грузится.
  BearSkin? _fileSkin;
  String? _fileAsset;
  String? _loading;

  /// Файл на экране и файл, который грузится, — взяты у общего кэша
  /// [bearFiles]: все комнаты держат один разобранный файл героя.
  RiveFileLease<File>? _lease;
  RiveFileLease<File>? _pending;
  late final _TrialPainter _painter = _TrialPainter()
    ..seated = widget.seated
    ..tuckArms = widget.tuckArms ?? widget.seated
    ..headOnly = widget.headOnly
    ..heartOnBody = widget.heartOnBody
    ..armsAtRest = widget.armsAtRest
    ..breath = widget.breath
    ..holdStill = widget.holdStill
    ..baby = widget.baby
    ..mouthSpot = widget.mouthSpot
    ..setAsleep(widget.asleep, instant: true)
    ..onDone = (() => widget.onDone?.call())
    ..onBusy = ((busy) => widget.cue.reportBusy(this, busy));

  /// Реакция корпуса на эмоцию — длиной с саму эмоцию. Создаётся сразу
  /// (не лениво): мишка, которого убрали раньше первой эмоции (ушли из
  /// комнаты, пока файл грузился), создавал бы его в `dispose` — на уже
  /// снятом элементе (ошибка в отладочной сборке и в тестах ванной, 01.12).
  late final AnimationController _body;
  BearFace? _bodyFace;

  /// Ответ на касание игрока (КП 4.7, заказчик 12.12): №31 своего
  /// характера или второй ответ — по правилам [BearVariety.tapFace].
  /// [key] — номер сигнала, если касание пришло через cue (его слушают все
  /// мишки на экране — выбор один).
  BearFace _tapFace({int? key}) => widget.cue.variety.tapFace(
    trait: _painter._trait,
    mood: _painter._moodPick,
    newborn: widget.newborn || (widget.baby?.newborn ?? false),
    seated: widget.seated,
    girl: (_fileSkin ?? widget.skin) == BearSkin.girl,
    key: key,
  );

  /// Эмоция целиком: лицо из файла и поза корпуса.
  void _react(BearFace requested) {
    // спящий не смеётся и не машет ушами по кнопкам
    if (widget.asleep) return;
    // Сверх КП скрыто ([kOverKpShown], заказчик 11.12, `docs/over-kp.md`):
    // если лишнее всё же попросили, мишка играет замену по КП или ничего.
    // Сцены выбирают замены сами (свои длины клипов) — это страховка.
    final face = requested.kpStandIn();
    if (face == null) {
      // Не играет ничего — но кто ждёт конца эмоции ([RiveBearTrial.onDone]),
      // не повиснет до своей страховки: «доиграл» придёт в ближайшем кадре,
      // как только мишка свободен.
      _painter._owed = true;
      return;
    }
    final trait = face.trait;
    if (trait != null) {
      _painter.setTrait(trait);
      // Малыш стадий 1–2: петли характера в покое нет ([BabyIdle], решение
      // 12.12) — плитка 25–30 играет один раз реакцию этого характера на
      // касание, чтобы было видно, что выбрано (ночь 12→13.12, список по
      // TestFlight, п. 3.11; плитка проверочная).
      if (_painter._baby != null) {
        _painter.playReaction(treat: false);
      }
      _bodyFace = null;
      return;
    }
    if (face == BearFace.touch || face == BearFace.treat) {
      _painter.playReaction(treat: face == BearFace.treat);
      _bodyFace = null;
      return;
    }
    final mood = face.mood;
    if (mood != null) {
      _painter.setMood(mood);
      _bodyFace = null;
      return;
    }
    if (face == BearFace.pet) {
      _painter.scriptedPet();
      _bodyFace = null;
      return;
    }
    _painter.play(face);
    // Своя анимация (`emo_smile`) играет лицо и тело сама — поза корпуса
    // из приложения только у выражений без своей анимации.
    _bodyFace = face.clip == null ? face : null;
    _body
      ..duration = Duration(milliseconds: (face.hold * 1000).round())
      ..forward(from: 0);
  }

  // --- Поглаживание пальцем (ТЗ act_pet, заказчик 27.09) ---------------
  // Провели пальцем по голове — мишку гладят: лицо блаженное, голова
  // тянется к пальцу, на каждый проход проседает под ладонью. По животику —
  // щекотно. Резкий быстрый мазок — вздрогнул (№13, сверх КП: пока
  // [kOverKpShown] выключен — не вздрагивает, ласка кончается как обычно).
  // Тап — как раньше.
  Size _size = Size.zero;
  final Stopwatch _panClock = Stopwatch();
  bool _panActive = false;
  _PetZone? _zone;

  /// Точка касания в координатах артборда 1024 × 1024 (мишка вписан по
  /// меньшей стороне и прижат к низу) и масштаб экран → артборд.
  (Offset, double) _toArtboard(Offset p) {
    final s = math.min(_size.width, _size.height) / 1024;
    if (s <= 0) return (Offset.zero, 1);
    final ox = (_size.width - 1024 * s) / 2;
    final oy = _size.height - 1024 * s;
    return (Offset((p.dx - ox) / s, (p.dy - oy) / s), s);
  }

  _PetZone? _zoneAt(Offset p) {
    final (a, _) = _toArtboard(p);
    final reach = widget.reachBottom;
    if (reach != null && a.dy > reach) return null;
    if (a.dy < 545) return _PetZone.head;
    if (a.dy < 800) return _PetZone.belly;
    return null;
  }

  void _panStart(DragStartDetails d) {
    _panClock
      ..reset()
      ..start();
    _panActive = false;
    _zone = _zoneAt(d.localPosition);
  }

  void _panUpdate(DragUpdateDetails d) {
    final zone = _zone;
    if (zone == null) return;
    // Ласка начинается, когда палец ведут дольше 0,12 с: быстрый мазок до
    // этого — не поглаживание, а «вздрогнул» (в [_panEnd]).
    if (!_panActive && _panClock.elapsedMilliseconds >= 120) {
      _panActive = true;
      if (zone == _PetZone.head) {
        _painter.petStart();
        _bodyFace = null;
      } else {
        _react(BearFace.tickle);
      }
      widget.onTap?.call();
    }
    if (_panActive && zone == _PetZone.head) {
      final (a, s) = _toArtboard(d.localPosition);
      _painter.petMove((a.dx - 512) / 180, d.delta.distance / s);
    }
  }

  void _panEnd(DragEndDetails d) {
    final speed = d.velocity.pixelsPerSecond.distance;
    final ms = _panClock.elapsedMilliseconds;
    _panClock.stop();
    if (_zone == null) return;
    // «Вздрогнул» (№13) — сверх КП (заказчик 11.12, `docs/over-kp.md`):
    // пока скрыт (в [BearFace.overKp] и [kOverKpShown] выключен), быстрый
    // мазок до начала ласки — ничего, а резкий конец ласки — обычный конец
    // поглаживания (КП 4.3). Идёт за набором: убрали `startle` из
    // [BearFace.overKp] — вздрагивает снова.
    final startle = BearFace.startle.kpStandIn();
    if (!_panActive) {
      if (startle != null && speed > 900) _react(startle);
    } else if (_zone == _PetZone.head) {
      if (startle != null && ms < 250 && speed > 1500) {
        _painter.petCancel();
        _react(startle);
      } else {
        _painter.petEnd();
      }
    }
    _panActive = false;
  }

  @override
  void initState() {
    super.initState();
    _body = AnimationController(vsync: this);
    widget.cue.addListener(_onCue);
    _painter.setTrait(widget.trait, real: true);
    _painter.setMood('mood_${widget.mood.name}', real: true);
    widget.cue.hero.addListener(_load);
    widget.touch?.addListener(_onTouch);
    _painter.setArms(widget.arms);
    _load();
  }

  void _onTouch() {
    if (!widget.asleep) _react(_tapFace());
  }

  /// Файл героя на экране; сменился герой — грузится его файл, прежний
  /// показывается, пока новый не готов. Файл берётся у общего кэша
  /// [bearFiles] (ТЗ аниматора 4.11): другая комната с тем же героем — тот
  /// же разобранный файл, и пока `AnimatedSwitcher` держит обе сцены, копия
  /// в памяти одна.
  void _load() {
    final skin = widget.keepSkin ? widget.skin : widget.cue.heroOr(widget.skin);
    final asset = bearAsset(skin);
    if (asset == _loading || (asset == _fileAsset && _loading == null)) return;
    _loading = asset;
    _pending?.release();
    final lease = _pending = bearFiles.acquire(asset);
    lease.file
        .then((file) {
          if (!mounted || _pending != lease) {
            lease.release();
            return;
          }
          _pending = null;
          final old = _lease;
          setState(() {
            _file = file;
            _fileSkin = skin;
            _fileAsset = asset;
            _loading = null;
            _lease = lease;
          });
          if (old != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => old.release());
          }
        })
        .catchError((Object error) {
          if (_loading == asset) _loading = null;
          if (_pending == lease) _pending = null;
          lease.release();
          debugPrint('[TeddyTales] $asset не загрузился: $error');
        });
  }

  void _onCue() {
    final face = widget.cue.face;
    if (face == null) return;
    if (face == BearFace.touch && widget.cue.userTap) {
      if (!widget.asleep) _react(_tapFace(key: widget.cue.serial));
      return;
    }
    _react(face);
  }

  @override
  void didUpdateWidget(RiveBearTrial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue != widget.cue) {
      oldWidget.cue.removeListener(_onCue);
      widget.cue.addListener(_onCue);
      oldWidget.cue.hero.removeListener(_load);
      widget.cue.hero.addListener(_load);
      oldWidget.cue.reportBusy(this, false);
      widget.cue.reportBusy(this, _painter.busyReported);
    }
    if (oldWidget.touch != widget.touch) {
      oldWidget.touch?.removeListener(_onTouch);
      widget.touch?.addListener(_onTouch);
    }
    if (oldWidget.skin != widget.skin || oldWidget.cue != widget.cue) _load();
    if (oldWidget.trait != widget.trait) {
      _painter.setTrait(widget.trait, real: true);
    }
    if (oldWidget.mood != widget.mood) {
      _painter.setMood('mood_${widget.mood.name}', real: true);
    }
    if (oldWidget.holdStill != widget.holdStill) {
      _painter.holdStill = widget.holdStill;
    }
    if (oldWidget.baby != widget.baby) _painter.baby = widget.baby;
    if (oldWidget.asleep != widget.asleep) {
      _painter.setAsleep(widget.asleep);
    }
    // Посадка меняется на ходу (ванна: стоит на коврике ↔ сидит в ванне);
    // прошлые смещения рук снимаются в начале следующего кадра.
    _painter
      ..seated = widget.seated
      ..tuckArms = widget.tuckArms ?? widget.seated
      ..armsAtRest = widget.armsAtRest;
    if (oldWidget.arms != widget.arms) _painter.setArms(widget.arms);
  }

  @override
  void dispose() {
    widget.cue.removeListener(_onCue);
    widget.cue.hero.removeListener(_load);
    _painter.onBusy = null;
    widget.cue.reportBusy(this, false);
    widget.touch?.removeListener(_onTouch);
    _body.dispose();
    _painter.dispose();
    _pending?.release();
    _lease?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) return const SizedBox.shrink();
    final figure = !widget.hitFigureOnly
        ? null
        : widget.headOnly
        ? (_fileSkin == BearSkin.girl ? babyHeadGirlFigure : babyHeadFigure)
        : _fileSkin == BearSkin.girl
        ? childGirlFigure
        : childBoyFigure;
    final bear = _gestures(file);
    if (figure == null) return bear;
    return FigureHit(
      // Артборд вписан по меньшей стороне и прижат к низу — как в
      // [_toArtboard].
      contains: (p, size) {
        final s = math.min(size.width, size.height) / 1024;
        if (s <= 0) return false;
        final ox = (size.width - 1024 * s) / 2;
        final oy = size.height - 1024 * s;
        return figure.contains((p.dx - ox) / s / 1024, (p.dy - oy) / s / 1024);
      },
      child: bear,
    );
  }

  Widget _gestures(File file) {
    return GestureDetector(
      key: const ValueKey('rive-bear-trial'),
      behavior: HitTestBehavior.opaque,
      // Тап — реакция характера на касание (ТЗ `reaction_trait_*_touch`;
      // заказчик 27.09: «тап переключи на реакцию»), с 12.12 — или второй
      // ответ, подсказка нужды, «пасхалка» (КП 4.7, [BearVariety.tapFace]).
      onTap: () {
        if (!widget.asleep) _react(_tapFace());
        widget.onTap?.call();
      },
      onPanStart: _panStart,
      onPanUpdate: _panUpdate,
      onPanEnd: _panEnd,
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return AnimatedBuilder(
            animation: _body,
            builder: (context, child) {
              final body = _bodyTransform(box.maxHeight);
              return Transform(
                alignment: const Alignment(0, 0.92),
                transform: body,
                child: child,
              );
            },
            child: RiveFileWidget(
              key: ValueKey(_fileAsset),
              file: file,
              painter: _painter,
              artboardName: bearArtboard(_fileSkin ?? BearSkin.boy),
            ),
          );
        },
      ),
    );
  }

  /// Корпус на эмоцию, как у мультяшных питомцев: замах (присел), пружинка
  /// в позу с лёгким перелётом, держит, мягко возвращается. Опора — стопы.
  Matrix4 _bodyTransform(double height) {
    final face = _bodyFace;
    if (face == null || !_body.isAnimating) return Matrix4.identity();
    final total = face.hold;
    final t = _body.value * total;
    const windup = 0.14; // присел перед движением
    const rise = 0.42; // пружинка в позу
    const back = 0.5; // возврат
    double k; // доля позы, 0 — покой, 1 — поза
    var squat = 0.0;
    if (t < windup) {
      k = 0;
      squat = math.sin(math.pi * t / windup) * 0.028;
    } else if (t < windup + rise) {
      k = Curves.easeOutBack.transform((t - windup) / rise);
    } else if (t > total - back) {
      k =
          1 -
          Curves.easeInOutCubic.transform(
            ((t - (total - back)) / back).clamp(0.0, 1.0),
          );
    } else {
      k = 1;
    }
    final pose = face.pose;
    final stretch = pose.stretch * k - squat;
    final sy = 1 + stretch;
    final sx = 1 - stretch * 0.6;
    // за столом не подпрыгивает: лапы лежат на столе (заказчик 27.09)
    final lift = widget.seated ? 0.0 : pose.lift;
    return Matrix4.identity()
      ..translateByDouble(0, -lift * k * height, 0, 1)
      ..rotateZ(pose.tilt * k * math.pi / 180)
      ..scaleByDouble(sx, sy, 1, 1);
  }
}

/// Покой `idle_life` всё время, поверх — отрезок `face_demo` с плавным
/// входом и выходом.
/// Пружина с затуханием: [kick] — толчок скорости, [step] — шаг времени.
/// Частота — сколько раз в секунду качается, затухание — доля от
/// критического (меньше — дольше качается).
class _Spring {
  _Spring({required double freq, required double damping, required this.limit})
    : _k = math.pow(2 * math.pi * freq, 2).toDouble(),
      _c = 2 * damping * 2 * math.pi * freq;

  final double _k;
  final double _c;

  /// Дальше этого кончик не уходит.
  final double limit;

  double x = 0;
  double v = 0;

  void kick(double dv) => v += dv;

  void step(double dt) {
    var left = math.min(dt, 0.1);
    while (left > 0) {
      final h = math.min(left, 1 / 120);
      v += (-_k * x - _c * v) * h;
      // Запас на случай сильного толчка; видимый отход мягко
      // ограничивает [out].
      x = (x + v * h).clamp(-3 * limit, 3 * limit);
      left -= h;
    }
  }

  /// Видимый отход кончика: до половины [limit] — как есть, дальше мягко
  /// упирается (гиперболический тангенс). Жёсткий упор, стоявший до 29.11,
  /// останавливал кончик за кадр — это и читалось как «подхват».
  double get out {
    final z = (x / limit).clamp(-6.0, 6.0);
    final e = math.exp(2 * z);
    return limit * (e - 1) / (e + 1);
  }
}

final class _TrialPainter extends BasicArtboardPainter {
  _TrialPainter() : super(fit: Fit.contain, alignment: Alignment.bottomCenter);

  /// Вход и выход выражения, секунды: голова доходит до позы плавно.
  static const double _fade = 0.5;

  Animation? _idle;
  Animation? _faces;
  final Map<String, Animation> _clips = {};
  Animation? _clip;
  BearFace? _face;
  double _t = 0;

  // --- Поглаживание (ТЗ act_pet, заказчик 27.09) ---------------------------
  // `pet_face` — лицо «гладят», нарастает 0,3 с и держится, пока гладят.
  // `pet_pass` — цикл «ладонь прошла по голове» (голова проседает и
  // тянется обратно, уши пружинят). Заказчик 27.09: «при каждом движении
  // пальцем голова дёргается» — раньше цикл запускался заново каждые
  // ~60 px пути пальца, и голова перескакивала из середины движения в
  // начало. Теперь цикл не перезапускается: он крутится непрерывно со
  // скоростью пальца (фаза), а сила плавно нарастает и затухает — палец
  // остановился, голова мягко возвращается. Наклон к пальцу — пружиной
  // (≈ 0,6 с на успокоение) по усреднённому положению пальца, а не за
  // каждым его движением. Отпустили — сила затухает, потом `pet_out`
  // (досмаковал, открыл глаза, посмотрел вверх, подпрыгнул). Клипы
  // собирает `tool/rive/rebuild_rig.py`.

  /// Наибольший наклон головы к пальцу, радианы (≈ 3°).
  static const double _maxLean = 0.05;

  /// Скорость пальца (px артборда в секунду), при которой цикл «ладонь»
  /// идёт в свою полную скорость и в полную силу.
  static const double _fullSpeed = 320;

  Animation? _petFace;
  Animation? _petPass;
  Animation? _petOut;
  Component? _eHead;
  Component? _eHips;
  double _hipsRestY = 0;

  /// Сидит за столом или лежит в кровати — корпус не подпрыгивает, дышит
  /// спокойно ([_calm]).
  bool seated = false;

  /// Руки сидящего укорочены ([_seatApply]) — только вместе с [seated].
  bool tuckArms = false;

  /// Только голова: тело рига гаснет ([_bodyOff]).
  bool headOnly = false;

  /// Сердце «Любви» горит и при [headOnly] ([RiveBearTrial.heartOnBody]).
  bool heartOnBody = false;

  /// Руки, бока и ключицы — в позе привязки ([RiveBearTrial.armsAtRest]).
  bool armsAtRest = false;

  /// Кости рук, боков и ключиц (обе: `e_*` эмоций и `b_*` покоя) и их поза
  /// привязки — снята при загрузке артборда ([_armsToRest]).
  final List<(Component, double, double, double, double, double)> _armRest = [];

  /// Своих движений не начинать ([RiveBearTrial.holdStill]): отсчёты
  /// тишины стоят ([_advanceQuiet]); своё движение, которое уже шло, —
  /// в покой, как перед новой эмоцией ([play]); сонная петля идёт своим
  /// тихим отрезком — без зевка и клевка ([_applyStill]).
  bool get holdStill => _holdStill;
  bool _holdStill = false;
  set holdStill(bool value) {
    if (value == _holdStill) return;
    _holdStill = value;
    final clip = _clip;
    if (value && clip != null && identical(clip, _ownClip)) {
      _interrupt(clip);
      _clip = null;
      _ownClip = null;
      scheduleRepaint();
    }
  }

  /// Куда писать вдох для слоёв вокруг мишка ([RiveBearTrial.breath]).
  ValueNotifier<double>? breath;

  /// Куда писать, где сейчас рот ([RiveBearTrial.mouthSpot]).
  ValueNotifier<Offset>? mouthSpot;
  Component? _bMouth;

  /// Спокойный покой (`idle_calm`): тот же `idle_life`, но вдох-выдох 6 с
  /// и мельче — за столом и в кровати.
  Animation? _calm;

  /// Поза «тело спрятано» (`pose_body_off`) — ставится поверх всего.
  Animation? _bodyOff;

  /// То же тело без сердца «Любви» (`pose_body_off_heart`, [heartOnBody]).
  Animation? _bodyOffHeart;

  /// Середина дыхания покоя (`pose_breath_hold`, `tool/rive/clips_bonus_v2.py`):
  /// каналы `idle_life` в своём среднем — поверх покоя с силой 0,8 гасит
  /// вдох-выдох и оглядывание до 20 % (О6), моргание не трогает.
  Animation? _breathHold;

  /// С какой силой сейчас приглушать дыхание покоя: сила клипа с
  /// [BearFace.quietBreath] в прошлом кадре — та же кривая входа и выхода.
  double _quietBreathW = 0;

  /// Плитка каждого клипа — края смеси (О5).
  final Map<Animation, BearFace> _clipFace = {};

  /// Кость вдоха: покой и сон двигают `b_breath`, эмоции — `e_breath`.
  /// Масштаб по высоте в покое 1 … 1,065 (`breathing` в rebuild_rig.py):
  /// середина [_breathMid], полразмаха [_breathHalf].
  Component? _bBreath;
  Component? _eBreath;
  static const double _breathMid = 1.0325;
  static const double _breathHalf = 0.0325;

  // Руки сидящего укорочены и почти не повёрнуты — так они уходят под
  // край одеяла в кровати («Сон», 11.10). История: 27.09–11.10 так же
  // клались руки на кухонный стол (рука к зрителю, лапа на кромке), но
  // сплющенный рукав рига давал «крылышки» и заломы (заказчик 11.10:
  // «лапки короткие… складки, когда он дышит»). С 11.10 на кухне тело
  // рига спрятано ([headOnly]), кофта и лапы — прежнего мишка.
  // Смещения прибавляются к тому, что поставили клипы, и снимаются до
  // следующего кадра: покачивания рук из клипов остаются.
  static const double _seatTurn = 0.06;
  static const double _seatUpper = 0.6;
  static const double _seatShorten = 0.56;
  Component? _eArmL1;
  Component? _eArmR1;
  Component? _eArmL2;
  Component? _eArmR2;
  // Риг с лапками (`docs/paws/plan.md`; узел `paws_top`): доля прежнего
  // плеча у кофты и нижних углов капюшона — на кости бока, её рамка
  // `e_side_*` повторяет прежнее плечо (`tool/paws/paws_rig.py`,
  // «Прежняя рука»). Посадка ставит ей то же, что плечу, — углы капюшона
  // на кухне и в кровати прежние. У рига без лапок — null.
  Component? _eSideL;
  Component? _eSideR;
  bool _seatOn = false;

  // Докачка (заказчик 10.10: «чтобы мишка был живым»). Кончики ушей и
  // капюшона — свои звенья рига (`ear_l3`, `ear_r3`, `hood3`), щёки — кости
  // лица; их раскачивают пружины от настоящего движения головы, а не
  // нарисованные кривые: резко повернулся — уши качнулись сильнее, плавно —
  // едва, подпрыгнул — щёки вздрогнули. Затухают сами.
  Component? _bHead;
  Component? _eEarL3;
  Component? _eEarR3;
  Component? _eHood3;
  Component? _eCheekL;
  Component? _eCheekR;
  double _earL3Rest = 0;
  double _earR3Rest = 0;
  double _hood3Rest = 0;
  // Затухание 0,6–0,75 (29.11, разбор «живой мишка»): при прежних
  // 0,18–0,30 кончик перелетал на 50–60 % и звенел до 0,8 с — смех
  // «подхватывало», капюшон хлестал втрое быстрее носа («желе»). Теперь
  // перелёт 5–10 %, кончик догоняет и успокаивается за одно колебание.
  // Пружина поворачивает кончик (рад): у мальчика с ушами по игрушке
  // (08.12, `tool/rive/boy_ears.py`) звено короче, и кончик проходит во
  // столько же раз меньший путь — тот же размах относительно уха.
  final _Spring _earL = _Spring(freq: 4.2, damping: 0.65, limit: 0.3);
  final _Spring _earR = _Spring(freq: 3.9, damping: 0.65, limit: 0.3);
  final _Spring _hoodTip = _Spring(freq: 2.6, damping: 0.7, limit: 0.3);
  final _Spring _cheeks = _Spring(freq: 6.0, damping: 0.75, limit: 3);

  // Бант девочки (14.10) — петли от узла на макушке (`bow_lo` вниз-вправо
  // с хвостом, `bow_up` вверх-влево), качаются так же, как кончики ушей.
  // Петли длиннее ушей втрое — толчок меньше, кончик отходит столько же.
  // У мальчика этих костей нет — пружины стоят.
  Component? _eBowLo;
  Component? _eBowUp;
  double _bowLoRest = 0;
  double _bowUpRest = 0;
  final _Spring _bowLo = _Spring(freq: 2.4, damping: 0.6, limit: 0.14);
  final _Spring _bowUp = _Spring(freq: 3.0, damping: 0.65, limit: 0.14);

  /// Голова в прошлом кадре: положение (px артборда), угол и их скорости.
  double? _headX;
  double? _headY;
  double? _headA;
  double _headVx = 0;
  double _headVy = 0;
  double _headVa = 0;

  /// Сколько прибавлено к щекам в прошлом кадре — снимается до клипов.
  double _cheekOn = 0;

  // Уши в покое (список по TestFlight 12.12, п. 6, заказчик: «часто он
  // двигает ушами, нужно снизить частоту»). В покое голову качает петля
  // характера (у «Активного» — подскок), и пружины кончиков ушей отвечали
  // на каждый: за 24 с — 12–13 отдельных движений кончика быстрее
  // 0,3 рад/с (покадровый прогон, `test/eye_mix_test.dart`). Пока не играет
  // ни клип, ни «Гладим», ни выражение, толчок ушам — [_earKickIdle] от
  // полного; эмоции, касания и реакции раскачивают уши как раньше. Меняется
  // сила толчка, а не положение кончика, — переход без скачка.
  static const double _earKickIdle = 0.2;
  double _earKick = 1;

  // Чувствительность: на сколько толкает пружину перемена скорости головы
  // (px/с — вбок и вверх-вниз, рад/с — поворот).
  static const double _earSide = 0.088;
  static const double _earUp = 0.05;
  static const double _earTurn = 5.3;
  static const double _hoodSide = 0.072;
  static const double _hoodTurn = 4.9;
  static const double _cheekUp = 1.26;
  // бант: толчок поперёк петли (доли — направление петли от узла)
  static const double _bowSide = 0.03;
  static const double _bowTurn = 4.0;

  void _jiggleOff() {
    if (_cheekOn == 0) return;
    _eCheekL?.x -= _cheekOn;
    _eCheekR?.x -= _cheekOn;
    _cheekOn = 0;
  }

  /// Пружины — на кадр вперёд, кончики — на место.
  void _jiggleApply(double dt) {
    for (final s in [_earL, _earR, _hoodTip, _cheeks, _bowLo, _bowUp]) {
      s.step(dt);
    }
    _eEarL3?.rotation = _earL3Rest + _earL.out;
    _eEarR3?.rotation = _earR3Rest + _earR.out;
    _eHood3?.rotation = _hood3Rest + _hoodTip.out;
    _eBowLo?.rotation = _bowLoRest + _bowLo.out;
    _eBowUp?.rotation = _bowUpRest + _bowUp.out;
    // у костей лица ось x смотрит вверх
    _cheekOn = _cheeks.out;
    _eCheekL?.x += _cheekOn;
    _eCheekR?.x += _cheekOn;
  }

  /// Как двинулась голова за кадр — толчок пружинам. Голова разогналась
  /// вправо — кончики отстают влево; пошла вверх — уши и щёки опускаются.
  void _jiggleMeasure(double dt) {
    final m = _bHead?.worldTransform;
    if (m == null || dt <= 0) return;
    final x = m[4];
    final y = m[5];
    final a = math.atan2(m[1], m[0]);
    final px = _headX;
    final py = _headY;
    final pa = _headA;
    _headX = x;
    _headY = y;
    _headA = a;
    if (px == null || py == null || pa == null) return;
    var da = a - pa;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    // Скорость головы сглажена (≈ 40 мс): рывок клипа за один кадр больше
    // не бьёт пружину целиком в этот кадр, а расходится на несколько —
    // настоящее движение головы при этом доходит до кончиков почти без
    // задержки (29.11, разбор «живой мишка»).
    final smooth = 1 - math.exp(-dt / 0.04);
    final vx = _headVx + ((x - px) / dt - _headVx) * smooth;
    final vy = _headVy + ((y - py) / dt - _headVy) * smooth;
    final va = _headVa + (da / dt - _headVa) * smooth;
    // Скачок (переход комнаты, первый кадр после паузы) — не толчок.
    final dvx = (vx - _headVx).clamp(-400.0, 400.0);
    final dvy = (vy - _headVy).clamp(-400.0, 400.0);
    final dva = (va - _headVa).clamp(-8.0, 8.0);
    _headVx = vx;
    _headVy = vy;
    _headVa = va;
    final idle = _clip == null && !_petting && !_outOn && _face == null;
    _earKick +=
        ((idle ? _earKickIdle : 1.0) - _earKick) * math.min(1.0, dt / 0.3);
    _earL.kick(_earKick * (-_earSide * dvx + _earUp * dvy - _earTurn * dva));
    _earR.kick(_earKick * (-_earSide * dvx - _earUp * dvy - _earTurn * dva));
    _hoodTip.kick(-_hoodSide * dvx - _hoodTurn * dva);
    _cheeks.kick(_cheekUp * dvy);
    // кончик отстаёт против разгона; поворот кости на +угол уводит его
    // поперёк петли: нижняя (105, 101) от узла, верхняя (−63, −96)
    _bowLo.kick(_bowSide * (0.69 * dvx - 0.72 * dvy) - _bowTurn * dva);
    _bowUp.kick(_bowSide * (-0.84 * dvx + 0.55 * dvy) - _bowTurn * dva);
  }

  // --- Сон («Сон», заказчик 10.10; ТЗ idle_asleep) -------------------------
  // Уложили: 2,6 с сонного настроения (тяжёлые веки, медленное моргание),
  // потом петля сна `idle_asleep` подмешивается к покою за 1,2 с: голова
  // склоняется, дыхание медленное и глубокое, оглядывания гаснут. Глаза
  // закрываются как в моргании покоя: бусины сплющиваются в черту
  // (`pose_eyes_squash`), и когда они черта — разом закрытые глаза с
  // ресничками (`pose_eyes_shut`). Плавно проявлять закрытые глаза поверх
  // открытых бусин нельзя — видно оба. Разбудили — за [_wakeOut] обратно.
  // Засыпание целиком 3,8 с: облако мыслей спальни ждёт 4 с.
  static const double _dozeHold = 2.6;
  static const double _dozeIn = 1.2;

  /// Пробуждение (КП 4.3, `act_wake`, 12.12): глаза открываются тем же
  /// путём, что закрывались (черта → сплющенные бусины → открытые), голова
  /// поднимается из сна, дыхание сна переходит в покой. До 12.12 — 0,3 с:
  /// глаза распахивались разом, а две фазы дыхания сводились так быстро,
  /// что одеяло могло дёрнуться на всю высоту вдоха (аудит 29.11, п. 8).
  /// Эмоция, пришедшая за это время (первое движение пробуждения,
  /// `BearLife.wakeSequence`), ждёт, пока мишка проснётся ([_waking]).
  static const double _wakeOut = 0.8;

  /// Сон снят, а мишка ещё просыпается.
  bool get _waking => !_asleep && _sleepW > 0;

  bool _asleep = false;
  double _dozeT = 0;
  double _sleepW = 0;
  double _sleepT = 0;
  Animation? _sleepIdle;
  Animation? _eyesSquash;
  Animation? _eyesShut;

  bool get _deepSleep => _asleep && _dozeT >= _dozeHold;

  /// [instant] — сразу спит (открыли «Сон», а мишку уже уложили).
  void setAsleep(bool value, {bool instant = false}) {
    if (value == _asleep) return;
    _asleep = value;
    _dozeT = value && instant ? _dozeHold : 0;
    if (instant) _sleepW = value ? 1 : 0;
    if (value) {
      petCancel();
      _interrupt(_clip);
      _clip = null;
      _face = null;
      _pending = null;
    }
    _loopTo(_loopName());
    scheduleRepaint();
  }

  void _advanceSleep(double dt) {
    if (_asleep) {
      final was = _dozeT;
      _dozeT += dt;
      // заснул — сонное настроение сменяется покоем без настроения
      if (was < _dozeHold && _dozeT >= _dozeHold) _loopTo(_loopName());
    }
    final target = _deepSleep ? 1.0 : 0.0;
    if (_sleepW < target) {
      _sleepW = math.min(target, _sleepW + dt / _dozeIn);
    } else if (_sleepW > target) {
      _sleepW = math.max(target, _sleepW - dt / _wakeOut);
    }
  }

  /// Петля сна поверх покоя — по тем же каналам костей.
  void _applySleepIdle(double dt) {
    final loop = _sleepIdle;
    if (loop == null || _sleepW <= 0) return;
    _sleepT += dt;
    loop
      ..time = _sleepT % loop.duration
      ..apply(mix: Curves.easeInOut.transform(_sleepW));
  }

  /// Глаза сплющиваются, пока петля сна набирает силу, и закрываются разом,
  /// когда бусины — черта. Проснулся — покой сам вернёт бусины и снимет
  /// закрытые глаза: он ставит их в каждом кадре.
  void _applySleepEyes() {
    final squash = ((_sleepW - 0.4) / 0.5).clamp(0.0, 1.0);
    if (squash <= 0) return;
    if (squash >= 1) {
      _eyesShut
        ?..time = 0
        ..apply(mix: 1);
    } else {
      _eyesSquash
        ?..time = 0
        ..apply(mix: Curves.easeIn.transform(squash));
    }
  }

  /// Руки, бока и ключицы — в позу привязки, поверх всех клипов
  /// ([armsAtRest]): клипы ставят свои значения заново в каждом кадре.
  void _armsToRest() {
    for (final (c, x, y, rotation, scaleX, scaleY) in _armRest) {
      c
        ..x = x
        ..y = y
        ..rotation = rotation
        ..scaleX = scaleX
        ..scaleY = scaleY;
    }
  }

  void _seatOff() {
    if (!_seatOn) return;
    _seatOn = false;
    _eArmL1?.rotation += _seatTurn;
    _eArmR1?.rotation -= _seatTurn;
    _eSideL?.rotation += _seatTurn;
    _eSideR?.rotation -= _seatTurn;
    for (final e in [_eArmL1, _eArmR1, _eSideL, _eSideR]) {
      if (e != null) e.scaleX /= _seatUpper;
    }
    for (final e in [_eArmL2, _eArmR2]) {
      if (e != null) e.scaleX /= _seatShorten;
    }
  }

  void _seatApply() {
    if (!seated || !tuckArms || _seatOn || armsAtRest) return;
    _seatOn = true;
    _eArmL1?.rotation -= _seatTurn;
    _eArmR1?.rotation += _seatTurn;
    _eSideL?.rotation -= _seatTurn;
    _eSideR?.rotation += _seatTurn;
    for (final e in [_eArmL1, _eArmR1, _eSideL, _eSideR]) {
      if (e != null) e.scaleX *= _seatUpper;
    }
    for (final e in [_eArmL2, _eArmR2]) {
      if (e != null) e.scaleX *= _seatShorten;
    }
  }

  bool _petting = false;
  bool _releasing = false;
  bool _outOn = false;
  double _faceT = 0;
  double _outT = 0;

  /// Фаза цикла «ладонь» (в циклах), его скорость (циклов в секунду) и сила 0…1.
  double _phase = 0;
  double _rate = 0;
  double _power = 0;

  /// Путь пальца за кадр и сглаженная скорость, px артборда.
  double _moved = 0;
  double _speed = 0;

  /// Куда тянется голова (−1…1, сглажено), наклон и его скорость (пружина).
  double _leanTarget = 0;
  double _leanAim = 0;
  double _lean = 0;
  double _leanV = 0;
  double? _script;

  /// Палец коснулся головы и повёл.
  void petStart() {
    _interrupt(_clip);
    _clip = null;
    _face = null;
    if (_outOn) _finishOut();
    _petting = true;
    _releasing = false;
    _faceT = 0;
    scheduleRepaint();
  }

  /// Палец идёт: [x] — где он по голове, −1 слева … 1 справа;
  /// [distance] — сколько прошёл, px артборда.
  void petMove(double x, double distance) {
    if (!_petting) return;
    _leanTarget = x.clamp(-1.0, 1.0);
    _moved += distance;
  }

  /// Палец отпустили — сила ласки затухает, потом выход.
  void petEnd() {
    if (_petting) _releasing = true;
  }

  /// Сразу в покой (резкий мазок, другая эмоция).
  void petCancel() {
    _script = null;
    _petting = false;
    _releasing = false;
    _power = 0;
    _rate = 0;
    _speed = 0;
    _petFace
      ?..time = 0
      ..apply(mix: 1);
    _petPass
      ?..time = 0
      ..apply(mix: 1);
    if (_outOn) _finishOut();
  }

  void _finishOut() {
    _outOn = false;
    final out = _petOut;
    if (out != null) {
      out
        ..time = out.duration
        ..apply(mix: 1);
    }
  }

  /// Кнопка «Гладим»: «рука» спокойно ходит по голове влево-вправо 3 с,
  /// потом отпускает.
  void scriptedPet() {
    petStart();
    _script = 0;
  }

  /// Сглаживание: [v] к [to] за время [tau] секунд.
  static double _ease(double v, double to, double dt, double tau) =>
      v + (to - v) * math.min(1.0, dt / tau);

  void _advancePet(double dt) {
    if (dt <= 0) return;
    final script = _script;
    if (script != null) {
      final t = script + dt;
      _script = t;
      // ладонь ходит по голове: туда-обратно за 1,6 с, ~260 px/с
      final x = math.sin(2 * math.pi * t / 1.6);
      petMove(x, 260 * dt);
      if (t >= 3.0) {
        _script = null;
        petEnd();
      }
    }
    // скорость пальца — сглаженная, без рывков от неровных касаний
    _speed = _ease(_speed, _moved / dt, dt, 0.2);
    _moved = 0;
    final pass = _petPass;
    if (_petting) {
      _faceT += dt;
      final face = _petFace;
      if (face != null) {
        face
          ..time = math.min(_faceT, face.duration)
          ..apply(mix: 1);
      }
      final k = (_speed / _fullSpeed).clamp(0.0, 1.0);
      final going = !_releasing;
      final passLen = pass?.duration ?? 0.8;
      // цикл идёт со скоростью пальца (не быстрее своей), сила — мягко
      _rate = _ease(_rate, going ? k / passLen : 0.6 / passLen, dt, 0.3);
      _power = _ease(_power, going ? math.min(1.0, k * 1.4) : 0.0, dt, 0.35);
      _phase += _rate * dt;
      if (pass != null) {
        // сначала покой, потом цикл с силой _power: у костей эмоции нет
        // другого источника значений, иначе mix копится от кадра к кадру
        pass
          ..time = 0
          ..apply(mix: 1)
          ..time = (_phase % 1) * pass.duration
          ..apply(mix: _power);
      }
      if (_releasing && _power < 0.03) {
        pass
          ?..time = 0
          ..apply(mix: 1);
        _petting = false;
        _releasing = false;
        _power = 0;
        _outOn = true;
        _outT = 0;
      }
    }
    if (_outOn) {
      _outT += dt;
      final out = _petOut;
      if (out == null || _outT >= out.duration) {
        _finishOut();
      } else {
        // Г: в настроении с непокойными глазами — гаснет вокруг места, где
        // глаза открываются, а не держится с силой 1 до конца
        var mix = 1.0;
        final early = _early(_outExit, out, _outT, 0);
        if (early != null) {
          final (from, to) = early;
          mix = Curves.easeInOut.transform(
            (to <= from ? 0.0 : (to - _outT) / (to - from)).clamp(0.0, 1.0),
          );
        }
        if (early != null && _outT >= early.$2) {
          // погас: кости `pet_out` уже в покое (`_earlyBase`), глаза — петли
          _outOn = false;
        } else {
          out
            ..time = _outT
            ..apply(mix: mix);
        }
      }
    }
    // наклон к пальцу: цель — усреднённое положение пальца (0,35 с),
    // голова идёт к ней пружиной без перелёта (≈ 0,6 с)
    _leanAim = _ease(_leanAim, _petting ? _leanTarget : 0.0, dt, 0.35);
    // шагами по 1/120 с, всего не больше 0,1 с за кадр (О7, разбор 11.12):
    // одним шагом на долгом кадре пружина раскачивалась и голова кувыркалась
    final (lean, leanV) = petLeanStep(
      lean: _lean,
      velocity: _leanV,
      aim: _leanAim,
      dt: dt,
      maxLean: _maxLean,
    );
    _lean = lean;
    _leanV = leanV;
    final head = _eHead;
    if (head != null &&
        (_petting || _lean.abs() > 1e-4 || _leanV.abs() > 1e-4)) {
      if (!_petting && _lean.abs() <= 2e-4 && _leanV.abs() <= 2e-4) {
        _lean = 0;
        _leanV = 0;
      }
      // поверх того, что поставили петля настроения и клипы в этом кадре
      // (петля каждый кадр задаёт поворот заново — прибавка не копится)
      head.rotation = head.rotation + _lean;
    }
  }

  // --- Покой с настроением (ТЗ idle_*; заказчик 27.09) ----------------------
  // Петля настроения `mood_*` (12 с) ложится на `idle_life` и крутится всё
  // время; смена настроения — плавное перетекание за 1,5 с. Все петли
  // ключуют один набор каналов, поэтому «старая с силой 1, новая с силой
  // w» даёт ровную смесь. Темп дыхания — скорость `idle_life` (ТЗ §5.10).
  static const Map<String, double> _moodSpeed = {
    'mood_happy': 1.15,
    'mood_sad': 0.8,
    'mood_sleepy': 0.75,
  };
  final Map<String, Animation> _moods = {};
  String _mood = 'mood_normal';
  String _moodPrev = 'mood_normal';
  double _moodW = 1;
  double _moodT = 0;

  // --- Характер (ТЗ idle_trait_*, reaction_trait_*; заказчик 27.09) ---------
  // Настроение важнее характера: при обычном настроении вместо
  // `mood_normal` играет петля характера `idle_trait_*` (тот же набор
  // каналов — перетекает как настроения); при особом настроении играет
  // настроение, а характер остаётся в темпе дыхания ([_traitSpeed]) и в
  // разбивках покоя (`BearIdleSchedule.bonusRange`, [_bonusLike]).
  static const Map<BearTrait, double> _traitSpeed = {
    BearTrait.active: 1.2,
    BearTrait.curious: 1.05,
    BearTrait.calm: 0.85,
    BearTrait.reserved: 0.95,
  };

  /// Любимые разбивки характера — выпадают втрое чаще.
  static const Map<BearTrait, List<BearFace>> _bonusLike = {
    BearTrait.active: [BearFace.bonusStretch, BearFace.bonusStep],
    BearTrait.curious: [BearFace.bonusListen],
    BearTrait.affectionate: [BearFace.bonusSigh],
    BearTrait.calm: [BearFace.bonusSigh],
    BearTrait.independent: [BearFace.bonusShake],
    BearTrait.reserved: [BearFace.bonusEar],
  };

  BearTrait _trait = BearTrait.active;
  bool _traitForced = false;
  bool _moodForced = false;

  /// Плитка характера нажата позже плитки настроения (список по TestFlight
  /// 12.12, пункты 3.11 и 3.13): петля характера играет и при особом
  /// настоящем настроении. Заказчик смотрел плитки 25–30 на счёте, где
  /// среднее ухода 81–95 % — настроение «радость» (`BearLife`, от 80 %), и
  /// плитка меняла только темп дыхания: «сидит, нет действия», «все
  /// одинаковые». Решает последняя плитка: плитка настроения (13–18)
  /// снимает это, перезапуск — тоже. У малыша стадий 1–2 характер в покое
  /// не виден всё равно ([BabyIdle], решение 12.12).
  bool _traitOverMood = false;

  /// Выбранное настроение (`mood_*`); играет [_mood] — оно же или петля
  /// характера.
  String _moodPick = 'mood_normal';

  /// [real] — характер мишки из состояния; кнопка проверки его подменяет.
  void setTrait(BearTrait trait, {bool real = false}) {
    if (real && _traitForced) return;
    if (!real) {
      _traitForced = true;
      _traitOverMood = true;
    }
    _trait = trait;
    _loopTo(_loopName());
  }

  String _loopName() {
    // засыпает — сонное настроение; спит — петля спящего лица (полуулыбка)
    if (_asleep) {
      if (!_deepSleep) return 'mood_sleepy';
      return _moods.containsKey('mood_asleep') ? 'mood_asleep' : 'mood_normal';
    }
    // малыш: петля по возрасту, характера в покое нет ([BabyIdle])
    final baby = _baby;
    if (baby != null) {
      final name = baby.loopFor(_moodPick);
      if (_moods.containsKey(name)) return name;
      // риг без дремотной улыбки или дрёмы — просто сонная петля
      return BabyIdle.isSleepy(name) && _moods.containsKey(BabyIdle.sleepyLoop)
          ? BabyIdle.sleepyLoop
          : 'mood_normal';
    }
    return childLoopName(
      moodPick: _moodPick,
      trait: _trait,
      traitOverMood: _traitOverMood,
      has: _moods.containsKey,
    );
  }

  /// Реакция характера на касание или угощение.
  void playReaction({required bool treat}) {
    _ownClip = null;
    _owed = true;
    final name = 'reaction_trait_${_trait.name}_${treat ? 'treat' : 'touch'}';
    final clip = _clips[name];
    if (clip == null) return;
    petCancel();
    _interrupt(_clip);
    clip.time = 0;
    _clip = clip;
    _face = null;
    _t = 0;
    scheduleRepaint();
  }

  /// [real] — состояние по показателям (`BearLife`); кнопка проверки
  /// подменяет его до перезапуска.
  void setMood(String name, {bool real = false}) {
    if (real && _moodForced) return;
    if (!real) {
      _moodForced = true;
      _traitOverMood = false;
    }
    _moodPick = name;
    _loopTo(_loopName());
  }

  void _loopTo(String name) {
    if (name == _mood) return;
    // перетекание из текущей смеси: прежним считаем то, что сейчас сильнее
    _moodPrev = _moodW >= 0.5 ? _mood : _moodPrev;
    _mood = name;
    _moodW = 0;
    scheduleRepaint();
  }

  double _idleSpeed() {
    if (_baby != null) return _babySpeed;
    final a = _moodSpeed[_moodPrev] ?? 1.0;
    final b = _moodSpeed[_mood] ?? 1.0;
    return (a + (b - a) * _moodW) * (_traitSpeed[_trait] ?? 1.0);
  }

  void _advanceMood(double dt) {
    final cur = _moods[_mood];
    if (cur == null) return;
    _moodW = math.min(1.0, _moodW + dt / 1.5);
    _moodT += dt;
    final w = Curves.easeInOut.transform(_moodW);
    final prev = _moods[_moodPrev];
    if (prev != null && _moodW < 1) {
      prev
        ..time = _moodT % prev.duration
        ..apply(mix: 1);
      cur
        ..time = _moodT % cur.duration
        ..apply(mix: w);
    } else {
      cur
        ..time = _moodT % cur.duration
        ..apply(mix: 1);
    }
    _babyLoopApply(cur, w);
    _applyStill(dt);
    _babyStrengthApply();
  }

  // --- Свой покой малыша (стадии 1–2; КП 4.2, заказчик 12.12) ---------------
  // Что показать — [BabyIdle] (`baby_idle.dart`), здесь — как: темп
  // `idle_calm`, приглушение покоя позой `pose_breath_hold`, «дрёма»
  // (тихая копия сонной петли поверх клевка и зевка, которых в этом круге
  // нет), «дремотная улыбка» (петля радости вполсилы поверх сонной) и
  // сила петли настроения (смесь с `mood_normal`). Всё перетекает за
  // ≈1,5 с, как смена настроения: новорождённый → малыш — тот же экземпляр.

  /// Малыш стадий 1–2 ([RiveBearTrial.baby]); null — «ребёнок».
  BabyIdle? get baby => _baby;
  BabyIdle? _baby;
  set baby(BabyIdle? value) {
    if (identical(value, _baby)) return;
    if (_baby == null) _babyFresh = true;
    _baby = value;
    _loopTo(_loopName());
  }

  /// Первый кадр с малышом — параметры сразу на месте, без перетекания.
  bool _babyFresh = true;
  double _babySpeed = 1;
  double _babyHush = 0;
  double _babyK = 1;
  double _babyDoze = 0;

  /// Параметры малыша к выбранному настроению — плавно (постоянная 0,5 с:
  /// за 1,5 с проходят 95 % пути).
  void _advanceBaby(double dt) {
    final baby = _baby;
    if (baby == null) return;
    final pick = _moodPick;
    final k = _babyFresh ? 1.0 : math.min(1.0, dt / 0.5);
    _babyFresh = false;
    double ease(double v, double to) => v + (to - v) * k;
    _babySpeed = ease(_babySpeed, baby.idleSpeed(pick));
    _babyHush = ease(_babyHush, baby.hush(pick));
    _babyK = ease(_babyK, baby.loopStrength(pick));
    _babyDoze = ease(_babyDoze, baby.dozes(pick) ? 1.0 : 0.0);
  }

  /// Приглушение покоя малыша сейчас (0 — у «ребёнка»).
  double get _babyHushNow => _baby == null ? 0 : _babyHush;

  void _babyLoopApply(Animation cur, double w) {
    if (_baby == null) return;
    // дрёма: в круге без клевка или зевка поверх них — тихий отрезок петли
    if (_babyDoze > 0.001 && BabyIdle.isSleepy(_mood)) {
      final d = cur.duration;
      final skip = BabyIdle.dozeSkip(_moodT % d, (_moodT / d).floor());
      if (skip != null) {
        final (k, from) = skip;
        cur
          ..time = from % d
          ..apply(mix: Curves.easeInOut.transform(k) * _babyDoze * w);
      }
    }
  }

  /// Петля настроения тише: смесь с покоем `mood_normal` (все петли ключуют
  /// один набор каналов) — сила петли [_babyK].
  void _babyStrengthApply() {
    final normal = _moods['mood_normal'];
    if (_baby == null || normal == null || _babyK > 0.999) return;
    normal
      ..time = 0
      ..apply(mix: 1 - _babyK);
  }

  // --- Тихий отрезок петли ([holdStill]) ------------------------------------
  // В сонной петле (12 с) есть клевок носом (3,8–6,2 с) и зевок во весь
  // рот (7,8–10,2 с) — `mood_sleepy` в `tool/rive/rebuild_rig.py`. Малыш
  // пьёт из бутылочки с сонными глазами 4,5 с: зевок приходился бы на
  // каждое второе кормление и раскрывал рот за бутылочкой (съёмка 01.12).
  // Пока голова «не отвлекается», поверх петли ложится она же со своего
  // тихого отрезка — с 10,2 с: 3,7 с без клевка и зевка, потом медленное
  // моргание; сила 0 → 1 за 0,6 с (начатый зевок за это время гаснет), после
  // — так же обратно. Часы самой петли идут как шли.
  //
  // Тихий отрезок — 5,6 с (с 10,2 с до клевка на 3,83 с следующего круга),
  // а голову держат дольше: бутылочка — 6,3 с и ещё 0,6 с затухания. Поэтому
  // часы тихой копии дальше конца отрезка не идут — она замирает на кадре
  // перед клевком (дыхание и докачка идут своим чередом); иначе клевок
  // носом начинался ровно тогда, когда бутылочка опускается (проверка
  // 01.12).
  static const Map<String, (double, double)> _quietSpan = {
    'mood_sleepy': (10.2, 5.5),
    'mood_sleepy_smile': (10.2, 5.5),
    'mood_doze': (10.2, 5.5),
  };
  static const double _stillFade = 0.6;
  double _stillW = 0;
  double _stillT = 0;
  double _stillEnd = 0;
  String? _stillFor;

  // О6 (разбор 11.12): пока играет клип — эмоция, разбивка, реакция —
  // события петли (клевок, зевок, медленное моргание, подскок, вздох) не
  // начинаются: поверх петли ложится та же тихая копия, с самого длинного
  // тихого отрезка петли ([kLoopEvents], [loopQuietSpan]). Клип кончился —
  // копия держится, пока сама петля не придёт в тихое место
  // ([loopQuietAt]), и только потом гаснет: раньше сразу за «Вздрогнул»
  // шёл зевок сонной петли («открыл глаза и зевнул»).
  bool _stillByClip = false;

  void _applyStill(double dt) {
    // на какой петле держаться; начинаем с её тихого отрезка
    final hold = _holdStill && _quietSpan.containsKey(_mood);
    final byClip = !hold && _clip != null && kLoopEvents.containsKey(_mood);
    final linger =
        !hold &&
        !byClip &&
        _stillByClip &&
        _stillFor == _mood &&
        _stillW > 0 &&
        !loopQuietAt(_mood, _moodT % (_moods[_mood]?.duration ?? 12));
    final want = hold || byClip || linger ? _mood : null;
    if (want != null && _stillFor != want && _stillW <= 0) {
      final (from, length) = hold ? _quietSpan[want]! : loopQuietSpan(want)!;
      _stillFor = want;
      _stillT = from;
      _stillEnd = from + length;
      _stillByClip = !hold;
    }
    final loop = _moods[_stillFor];
    if (loop == null) {
      _stillW = 0;
      _stillFor = null;
      return;
    }
    // настроение сменилось или голову отпустили — тихая копия гаснет
    final on = want != null && want == _stillFor;
    _stillW = (_stillW + (on ? dt : -dt) / _stillFade).clamp(0.0, 1.0);
    if (_stillW <= 0) {
      _stillFor = null;
      return;
    }
    _stillT = math.min(_stillT + dt, _stillEnd);
    loop
      ..time = _stillT % loop.duration
      ..apply(mix: Curves.easeInOut.transform(_stillW));
  }

  // --- Разнообразие покоя (ТЗ idle_bonus_1…6; заказчик 27.09) --------------
  // Пока мишку не трогают и эмоция не идёт, отсчитывается случайная пауза
  // 15–30 с, потом — одна разбивка, подходящая настроению, не та же, что в
  // прошлый раз. Любое касание или эмоция начинают отсчёт заново.
  // Когда — решает [_quiet] (`BearIdleSchedule`, вместе с эмоциями «сам по
  // себе»), что — [_playBonus].
  final math.Random _random = math.Random();
  late final BearIdleSchedule _quiet = BearIdleSchedule(_random);
  BearFace? _lastBonus;

  /// Клип, который мишка начал сам (разбивка или эмоция «сам по себе»):
  /// пока играет он, отсчёт эмоций «сам по себе» стоит, а не начинается
  /// заново.
  Animation? _ownClip;

  void _advanceQuiet(double dt) {
    // новорождённый своих движений не начинает ([BabyIdle.still])
    final baby = _baby;
    if (baby != null && baby.still) return;
    final clip = _clip;
    final busy =
        _holdStill ||
        clip != null ||
        _face != null ||
        _petting ||
        _outOn ||
        _script != null ||
        _asleep ||
        _sleepW > 0;
    switch (_quiet.step(
      dt,
      trait: _trait,
      busy: busy,
      own: clip != null && identical(clip, _ownClip),
      settling: _moodW < 1,
      babyRange: baby == null ? null : BabyIdle.bonusRange,
    )) {
      case BearIdlePick.bonus:
        _playBonus();
      case BearIdlePick.spont:
        _playSpont();
      case null:
        break;
    }
  }

  void _playBonus() {
    // малыш: без любимых разбивок характера, только свои ([BabyIdle])
    final baby = _baby;
    final like = baby == null
        ? _bonusLike[_trait] ?? const <BearFace>[]
        : const <BearFace>[];
    final byMood =
        BearFace.bonusByMood[_moodPick] ??
        BearFace.values.where((f) => f.bonus);
    final pool = [
      for (final face in baby == null ? byMood : baby.bonusPool(byMood))
        if (face != _lastBonus &&
            _clips.containsKey(face.clip) &&
            !(seated && face.standingPick))
          for (var i = 0; i < (like.contains(face) ? 3 : 1); i++) face,
    ];
    if (pool.isEmpty) return;
    final face = pool[_random.nextInt(pool.length)];
    _lastBonus = face;
    play(face);
    _ownClip = _clip;
  }

  // --- Два рта — никогда, и в смесях тоже (заказчик 27.09) -----------------
  // Внутри каждого клипа прозрачности ртов уже по правилу (`check_mouths` в
  // сборке). Но петли настроения и характера перетекают друг в друга, а
  // эмоция ложится на петлю с плавными краями — и прозрачности тогда
  // смешиваются линейно: на 0,2 с видны полупрозрачная улыбка и
  // полупрозрачный ротик покоя. Поэтому после всех смешиваний прозрачности
  // ставятся заново по тому же правилу, что в сборке, от того, насколько
  // раскрыт каждый рот (датчики `mh_<вид>` в файле): рот виден, пока он
  // больше щёлочки, ротик покоя — ровно настолько, насколько его нет.
  static const List<String> _mouthKinds = [
    'open',
    'yawn',
    'chew',
    'sad',
    'pout',
    'sleepy',
    'content',
    // мимика v2: свои рты (`face_v2.VMOUTHS`) — «о» удивления, губки «ε»,
    // «D» радости, смеха и восторга, хмурость ⌒, всхлип, щёлочка жевания и
    // большое «U» зевка; какого рта в файле нет — решается по тем, что есть
    'o',
    'kiss',
    'd',
    'laugh',
    'delight',
    'frown',
    'sob',
    'munch',
    'gape',
  ];

  /// Порог щёлочки — `MOUTH_SWAP` в `tool/rive/rebuild_rig.py`.
  static const double _mouthSwap = 0.06;

  final Map<String, Component> _mouthSignal = {};
  final Map<String, Animation> _mouthOp = {};
  Animation? _mouthZero;

  /// Какие рты сейчас включены — с гистерезисом: рот включается, когда
  /// раскрылся больше [_mouthSwap], выключается — когда закрылся до
  /// [_mouthOff]. В файле рот проходит зону смены за кадр, а в смеси
  /// (реакция поверх покоя, покой в покой) — медленно, и линейная
  /// перекрёстная прозрачность держала оба рта наполовину видимыми
  /// (заказчик 27.09: «при касании два рта»). Половинных состояний нет:
  /// либо один рот целиком, либо другой.
  /// Какой рот сейчас включён — один, самый раскрытый (заказчик 27.09,
  /// щекотка: смеющийся рот поверх ещё не ушедшей улыбки покоя — два рта).
  String? _mouthOn;
  static const double _mouthOff = 0.02;

  /// Когда у клипа закрывается рот — последний момент, где он раскрыт
  /// больше порога. Выход клипа в покой начинается с этого места: пока
  /// рот клипа закрывается, петля уже подмешивает свой, и улыбка перетекает
  /// в улыбку, а не захлопывается в ротик покоя (заказчик 27.09: «нет
  /// ровного перехода»). Меряется один раз при загрузке файла.
  final Map<Animation, double> _mouthCloseAt = {};

  void _measureMouths() {
    _mouthCloseAt.clear();
    if (_mouthSignal.isEmpty) return;
    for (final clip in _clips.values) {
      double? last;
      for (var t = clip.duration; t >= 0; t -= 1 / 15) {
        clip
          ..time = t
          ..apply(mix: 1);
        var h = 0.0;
        for (final signal in _mouthSignal.values) {
          h = math.max(h, signal.y);
        }
        if (h >= _mouthSwap) {
          last = t;
          break;
        }
      }
      clip
        ..time = 0
        ..apply(mix: 1);
      if (last != null && last < clip.duration - 0.1) {
        _mouthCloseAt[clip] = last;
      }
    }
  }

  void _resolveMouths() {
    final zero = _mouthZero;
    if (zero == null || _mouthSignal.isEmpty) return;
    // «Удивление» — свой рот «о» (`mh_o`), решается, как все.
    zero
      ..time = 0
      ..apply(mix: 1);
    String? best;
    var bestH = 0.0;
    for (final MapEntry(key: kind, value: signal) in _mouthSignal.entries) {
      final h = math.max(0.0, signal.y);
      if (h > bestH) {
        bestH = h;
        best = kind;
      }
    }
    final on = _mouthOn;
    if (bestH >= _mouthSwap) {
      _mouthOn = best;
    } else if (on != null &&
        math.max(0.0, _mouthSignal[on]?.y ?? 0.0) <= _mouthOff) {
      _mouthOn = null;
    }
    _mouthOp[_mouthOn ?? 'rest']
      ?..time = 0
      ..apply(mix: 1);
  }

  // --- Моргание не поверх закрытого глаза (О3, разбор 11.12) ---------------
  // Моргание покоя рисуется в обёртке бусины. Пока выражение держит глаз
  // закрытым (дужки, черта сна, щёлочка тяжёлого века — датчик
  // `es_<сторона>`), черта моргания мигала поверх «волоском» и «царапиной».
  // Тогда поверх всего — клип `eye_still_<сторона>`: глаз без моргания.
  // Решение — в начале моргания, до его конца ([EyeBlinkGate]). Листы для
  // Ирины 12.12 (А1, А2): под клипом с лицом моргание покоя гаснет целиком
  // (клип моргает сам), решение — по петле до клипа и по итогу смеси, и
  // по высоте обёртки бусины; второе моргание двойного решается заново
  // (датчик моргания `eb_<сторона>`). Нет датчиков (прежние файлы) —
  // ничего не делает.
  final List<_Eye> _eyes = [];

  void _loadEyes(Artboard artboard) {
    for (final eye in _eyes) {
      eye.still.dispose();
      for (final a in eye.only.values) {
        a.dispose();
      }
    }
    _eyes.clear();
    for (final side in const ['l', 'r']) {
      final sensor = artboard.component('es_$side');
      final drop = artboard.component('e_bead_${side}_idle');
      final still = artboard.animationNamed('eye_still_$side');
      if (sensor == null || drop == null || still == null) {
        still?.dispose();
        continue;
      }
      final eye = _Eye(
        sensor: sensor,
        drop: drop,
        blink: artboard.component('eb_$side'),
        wrap: artboard.component('e_bead_$side'),
        still: still,
      );
      final arc = artboard.component('ea_$side');
      final line = artboard.component('el_$side');
      final only = {
        for (final kind in EyeKind.values)
          kind: artboard.animationNamed('eye_${kind.name}_$side'),
      };
      if (arc != null && line != null && !only.values.contains(null)) {
        final image = artboard.component('gaze_bead_${side}_img');
        eye
          ..arcSensor = arc
          ..lineSensor = line
          ..image = image
          ..imageRest = image?.scaleY ?? 1
          ..only.addAll({for (final e in only.entries) e.key: e.value!});
      } else {
        for (final a in only.values) {
          a?.dispose();
        }
      }
      _eyes.add(eye);
    }
    final normal = _moods['mood_normal'];
    if (normal != null && _eyes.isNotEmpty) {
      normal
        ..time = 0
        ..apply(mix: 1);
      for (final eye in _eyes) {
        eye.heightRest = eye.wrap?.scaleY ?? 1;
      }
    }
  }

  /// Какой клип играет с лицом (для гашения моргания) — нашлось при
  /// загрузке ([_measureEyes]).
  bool get _faceOn =>
      (_clip != null && _faceClips.contains(_clip)) ||
      _petting ||
      _outOn ||
      _face != null;

  void _resolveEyes() {
    final faceClip = _faceOn;
    for (final eye in _eyes) {
      final mute = EyeBlinkGate.muteFor(
        faceClip: faceClip,
        closedLoop: eye.closedLoop,
        closedNow: eye.sensor.y,
        height: (eye.wrap?.scaleY ?? eye.heightRest) / eye.heightRest,
      );
      final drop = eye.drop.y;
      // датчика моргания нет (прежний файл) — бусина погасла, когда
      // опустилась почти до черты
      final bead = eye.blink?.y ?? (drop >= 4 ? 0.0 : 1.0);
      if (eye.gate.step(mute: mute, drop: drop, bead: bead, cut: faceClip)) {
        eye.still
          ..time = 0
          ..apply(mix: 1);
      }
    }
  }

  /// Один вид глаза в смеси — бусина, дужка или черта сна ([EyeMarkGate],
  /// список по TestFlight 12.12, п. 2). Последним из глаз: после поз сна.
  /// Клип выбора гасит остальные виды, а выбранную дужку или черту ставит во
  /// всю силу — бледного призрака закрытого глаза нет.
  void _resolveMarks() {
    for (final eye in _eyes) {
      final arc = eye.arcSensor;
      final line = eye.lineSensor;
      if (arc == null || line == null) continue;
      // сколько бусины видно: сплющивание выражения (обёртка) и поз сна
      // (картинка); моргание покоя сплющивает картинку само и рисует свою
      // черту в обёртке — его не считаем
      final image = eye.image;
      final blinking = eye.drop.y > EyeBlinkGate.blinkAt;
      final bead =
          (eye.wrap?.scaleY ?? 1).abs() *
          (image == null || eye.imageRest == 0 || blinking
              ? 1.0
              : (image.scaleY / eye.imageRest).abs());
      // черт нет — тоже «только бусина»: бусину гасит только выбор
      final kind =
          eye.markGate.step(arc: arc.y, line: line.y, bead: bead) ??
          EyeKind.bead;
      eye.only[kind]
        ?..time = 0
        ..apply(mix: 1);
    }
  }

  // --- Г «проснулся на миг» (листы для Ирины 12.12) ------------------------
  // Клип с лицом возвращает глаза в покой обычного настроения (круглая
  // бусина) раньше своего конца, а выходит из смеси только в самом конце:
  // в сонном (грустном, голодном…) настроении глаза на 0,3–0,4 с
  // распахивались круглыми и снова сужались. Теперь при загрузке у каждого
  // клипа с лицом меряется, когда его глаза начинают возвращаться к покою
  // ([eyesReturn]); если в этот момент глаза петли не как в покое, клип
  // гаснет вокруг этого места ([earlyExitWindow]) — глаза идут из
  // выражения клипа прямо в глаза петли. Хвост движения тела в таких
  // настроениях гаснет вместе с ним. «Гладим» (`pet_out`) — так же.

  /// Клипы с лицом: ключуют датчик глаза.
  final Set<Animation> _faceClips = {};

  /// Когда глаза клипа начинают возвращаться к покою, с.
  final Map<Animation, double> _eyesBack = {};

  /// Глаза клипа в его последнем кадре (покой обычного настроения).
  final Map<Animation, List<EyeLook>> _eyesRestOf = {};

  /// Глаза петли в этом кадре — до клипа ([advance]).
  List<EyeLook> _loopLook = const [];

  /// Глаза петли отличаются от покоя больше этого — ранний выход.
  static const double _eyesDifferAt = 0.1;

  final _EarlyExit _clipExit = _EarlyExit();
  final _EarlyExit _outExit = _EarlyExit();

  void _measureEyes() {
    _faceClips.clear();
    _eyesBack.clear();
    _eyesRestOf.clear();
    if (_eyes.isEmpty) return;
    final probe = _eyes.first.sensor;
    const step = 1 / 30;
    for (final clip in [..._clips.values, ?_petOut]) {
      probe.y = -7;
      clip
        ..time = 0
        ..apply(mix: 1);
      final keyed = (probe.y + 7).abs() > 1e-6;
      if (keyed) {
        _faceClips.add(clip);
        clip
          ..time = clip.duration
          ..apply(mix: 1);
        final rest = [for (final eye in _eyes) eye.look()];
        _eyesRestOf[clip] = rest;
        final dev = <double>[];
        var found = false;
        var top = 0.0;
        for (var t = clip.duration; t >= 0; t -= step) {
          clip
            ..time = t
            ..apply(mix: 1);
          final d = eyesDifference([for (final eye in _eyes) eye.look()], rest);
          dev.add(d);
          if (!found) {
            found = d >= 0.02;
            top = d;
          } else if (d > top + 1e-3) {
            top = d;
          } else {
            break;
          }
        }
        final back = eyesReturn(dev, clip.duration, step);
        if (back != null) _eyesBack[clip] = back.$1;
      }
      // После замера — покой клипа: у эмоций это первый кадр, а `pet_out`
      // начинается с лица «Гладим» и покой у него — последний кадр
      // ([_finishOut]). Список по TestFlight 12.12, п. 2: замер кончался
      // первым кадром `pet_out`, и его дужки ◠ оставались на глазах — покой
      // и петли настроения дужки не ключуют, — пока не сыграет эмоция с
      // лицом. Закрылся глаз (моргание, сонная петля) — над дужкой черта:
      // «две черты в случайный момент».
      clip
        ..time = identical(clip, _petOut) ? clip.duration : 0
        ..apply(mix: 1);
    }
    probe.y = 0;
  }

  /// Ранний выход идёт — кости клипа в покой до петель (последний кадр
  /// клипа с силой 1), время клипа не трогается. [time] — время клипа,
  /// если оно хранится не в нём самом (`pet_out`); null у `pet_out` —
  /// выход не идёт.
  void _earlyBase(Animation? clip, _EarlyExit exit, double? time) {
    if (clip == null || exit.activeFor(clip) == null) return;
    if (identical(clip, _petOut) && time == null) return;
    final t = clip.time;
    clip
      ..time = clip.duration
      ..apply(mix: 1)
      ..time = t;
  }

  /// Окно раннего выхода клипа в момент [t] — если оно действует (Г).
  (double, double)? _early(
    _EarlyExit exit,
    Animation clip,
    double t,
    double normalOut,
  ) {
    final back = _eyesBack[clip];
    final rest = _eyesRestOf[clip];
    if (back == null || rest == null) return null;
    return exit.window(
      clip,
      t,
      eyesBack: back,
      normalOut: normalOut,
      loopDiffers: () => eyesDifference(_loopLook, rest) > _eyesDifferAt,
    );
  }

  // --- Поднятые лапки (`docs/paws/plan.md`, п. 2.4, Р6; этап А2) ------------
  // Клипы лапок ключуют только кости. После всех смешиваний (как рты) у
  // каждой руки по её углу θ ставится остальное: форма рукава — лестница
  // однокадровых клипов `aop_<s>_<поза>` (ключи вершин), бок выше мёртвой
  // зоны, отворот капюшона и угол кофты — клипами-переключателями (у
  // `Component` нет прозрачности). Законы — [ArmResolver]
  // (`bear_arms.dart`). Утверждённые клипы руку выше 3,5° не поднимают —
  // для них ничего не пишется. Нет клипов `aop_*` (девочка) — ничего не
  // делает.
  final Map<String, Animation> _aop = {};
  final List<_Arm> _arms = [];

  void _loadArms(Artboard artboard) {
    _pawFadeClear();
    for (final clip in _aop.values) {
      clip.dispose();
    }
    _aop.clear();
    _arms.clear();
    for (final (side, sign) in const [('l', 1.0), ('r', -1.0)]) {
      for (final k in [
        'rest',
        for (final pose in kArmPoses) '$pose',
        'flap',
        'low',
        'tail',
        'fill',
        'eoff',
        'cut',
      ]) {
        final clip = artboard.animationNamed('aop_${side}_$k');
        if (clip != null) _aop['aop_${side}_$k'] = clip;
      }
      final eArm = artboard.component('e_arm_${side}1');
      final bArm = artboard.component('b_arm_${side}1');
      final eClav = artboard.component('e_clav_$side');
      final eSide = artboard.component('e_side_$side');
      // локоть (`tool/paws/elbow.py`): кость эмоции локтя и кости веера
      final eElbow = artboard.component('e_arm_${side}3');
      final fans = [
        for (var k = 1; k < kArmFanLevels; k++)
          artboard.component('e_fan_$side$k'),
      ].nonNulls.toList();
      if (!_aop.containsKey('aop_${side}_rest') ||
          eArm == null ||
          bArm == null ||
          eClav == null ||
          eSide == null) {
        continue;
      }
      // покой — значения файла: артборд только что создан, клипы ещё не
      // играли
      _arms.add(
        _Arm(
          side: side,
          sign: sign,
          eArm: eArm,
          bArm: bArm,
          eClav: eClav,
          eSide: eSide,
          eElbow: eElbow,
          fans: fans.length == kArmFanLevels - 1 ? fans : const [],
          fanRest: [
            if (fans.length == kArmFanLevels - 1)
              for (final f in fans) f.rotation,
          ],
          eArmRest: eArm.rotation,
          bArmRest: bArm.rotation,
          clavRest: eClav.rotation,
          elbowRest: eElbow?.rotation ?? 0,
          resolver: ArmResolver(
            sign: sign,
            sideRotation: eSide.rotation,
            sideX: eSide.x,
            sideY: eSide.y,
          ),
        ),
      );
    }
  }

  void _applyAop(String name, double mix) {
    _aop[name]
      ?..time = 0
      ..apply(mix: mix);
  }

  void _resolveArms() {
    for (final arm in _arms) {
      final bend = _limitElbow(arm);
      final step = arm.resolver.step(
        arm.theta,
        arm.eClav.rotation - arm.clavRest,
        fade: arm.fadeBase,
        bendDeg: bend,
      );
      if (step.isEmpty) continue;
      final s = arm.side;
      for (final (k, mix) in step.ladder) {
        _applyAop('aop_${s}_$k', mix);
      }
      // деталь локтя: лестница её держит видимой, а срез рукава — за
      // манжетой; без сгиба `aop_<s>_eoff` её гасит (рукав как у 230), при
      // сгибе `aop_<s>_cut` ставит срез к локтю
      if (step.elbowOff > 0) _applyAop('aop_${s}_eoff', step.elbowOff);
      if (step.elbowCut > 0) _applyAop('aop_${s}_cut', step.elbowCut);
      final side = step.side;
      if (side != null) {
        final rotation = side.rotation;
        if (rotation != null) arm.eSide.rotation = rotation;
        arm.eSide
          ..x = side.x
          ..y = side.y;
      }
      final up = step.flapUp;
      if (up != null) _applyAop('aop_${s}_${up ? 'low' : 'flap'}', 1);
      final fill = step.fill;
      if (fill != null) {
        _applyAop('aop_${s}_tail', 1);
        if (fill > 0) _applyAop('aop_${s}_fill', fill);
      }
    }
  }

  /// Локоть (замечание заказчика 02.12): сгиб `e_arm_<s>3` — не больше,
  /// чем разрешает угол руки ([armElbowLimit]). Клипы лапок сами гнут локоть
  /// только выше 9°; в смеси и в гаснущем клипе рука опускается раньше
  /// локтя — он выпрямляется вместе с ней, у покоя рука прямая. Кости веера `e_fan_<s>k` — k/6 итогового сгиба (так же
  /// их ключуют клипы; после предела они идут за ним). → итоговый сгиб, °.
  double _limitElbow(_Arm arm) {
    final elbow = arm.eElbow;
    if (elbow == null) return 0;
    final bend = arm.sign * (elbow.rotation - arm.elbowRest) * 180 / math.pi;
    final limited = armElbowLimit(bend, arm.theta);
    if (limited != bend) {
      elbow.rotation = arm.elbowRest + arm.sign * limited * math.pi / 180;
    }
    final offset = elbow.rotation - arm.elbowRest;
    for (var i = 0; i < arm.fans.length; i++) {
      final want = arm.fanRest[i] + offset * (i + 1) / kArmFanLevels;
      if (arm.fans[i].rotation != want) arm.fans[i].rotation = want;
    }
    return arm.sign * offset * 180 / math.pi;
  }

  // --- Перехват клипа лапок (решение 30.11) ----------------------------------
  // Прерванный клип лапок (касание, другая плитка, разбивка покоя, эмоция
  // живого мишка, ласка, сон) не сбрасывается в покой за кадр, как прочие
  // клипы ([_rest]): его копия ещё [kPawFadeSeconds] играет поверх нового
  // клипа в момент перехвата с силой 1 → 0 ([pawFadeMix]) — лапка плавно
  // опускается, пока начинается новое. Форма, бок, отворот идут за
  // настоящим углом ([_resolveArms]). В начале каждого кадра копия
  // возвращает свои каналы в покой (как [_rest]) — основа под ней та, что
  // ставят покой, петля и новый клип. Копий несколько, если перехватили
  // снова, пока прежняя гаснет: новая кладётся под прежние — без скачка.
  // Прочие клипы и эмоции — как раньше.
  final List<_PawFade> _pawFades = [];

  /// Клипы лапок по имени (плитки 46–50).
  static final Set<String> _pawClipNames = {
    for (final face in BearFace.values)
      if (face.paw) ?face.clip,
  };

  /// Прервать идущий клип: клип лапок гаснет копией, остальные — в покой.
  void _interrupt(Animation? clip) {
    if (clip == null) return;
    final board = artboard;
    final name = clip.name;
    if (board != null && _pawClipNames.contains(name)) {
      final copy = board.animationNamed(name);
      if (copy != null) {
        copy.time = clip.time;
        _pawFades.add(_PawFade(copy, clip.time, name));
        if (_pawFades.length > 4) _pawFades.removeAt(0).anim.dispose();
      }
    }
    _rest(clip);
  }

  /// Начало кадра: каналы гаснущих копий — в покой.
  void _pawFadeReset() {
    for (final fade in _pawFades) {
      fade.anim
        ..time = 0
        ..apply(mix: 1);
    }
  }

  /// После нового клипа: копии поверх, новая под прежними; погасшие — долой.
  void _pawFadeApply(double dt) {
    for (final arm in _arms) {
      arm.fadeBase = null;
    }
    for (final fade in _pawFades) {
      fade.age += dt;
    }
    _pawFades.removeWhere((fade) {
      final done = pawFadeMix(fade.age) <= 0;
      if (done) fade.anim.dispose();
      return done;
    });
    if (_pawFades.isEmpty) return;
    for (final arm in _arms) {
      // общая сила копий, двигающих эту руку (наложены одна на другую)
      var keep = 1.0;
      for (final fade in _pawFades) {
        if (fade.moves(arm.side)) keep *= 1 - pawFadeMix(fade.age);
      }
      if (keep < 1) {
        arm.fadeBase = ArmBase(sideRotation: arm.eSide.rotation, mix: 1 - keep);
      }
    }
    for (final fade in _pawFades.reversed) {
      fade.anim
        ..time = fade.at
        ..apply(mix: pawFadeMix(fade.age));
    }
  }

  void _pawFadeClear() {
    for (final fade in _pawFades) {
      fade.anim.dispose();
    }
    _pawFades.clear();
    for (final arm in _arms) {
      arm.fadeBase = null;
    }
  }

  // --- Слой рук (ванна, заказчик 01.12; [BearArmPose]) -----------------------
  // Своя копия клипа лапок, не [_clip]: эмоции и реакции идут как шли, а
  // руки, кисти, ключицы и бок ставит этот слой — после всех смешиваний, до
  // [_resolveArms], поэтому форма рукава, отворот и угол кофты идут за
  // настоящим углом руки. В начале кадра его каналы возвращаются в покой
  // (как у гаснущих копий, [_pawFadeReset]): основа под слоем — то, что
  // ставят покой, петля и клип этого кадра; сняли слой — руки в покое со
  // следующего кадра. Включается и снимается разом — в ванне это делается
  // под паром, когда мишку не видно. Клипа нет (девочка) — ничего.
  BearArmPose? _armPose;
  Animation? _armAnim;
  double _armT = 0;

  void setArms(BearArmPose? pose) {
    if (pose == _armPose) return;
    final clip = pose?.clip;
    if (clip != null && (_armAnim == null || _armPose?.clip != clip)) {
      _armAnim?.dispose();
      _armAnim = artboard?.animationNamed(clip);
    }
    _armPose = pose;
    if (pose != null) _armT = pose.at;
    scheduleRepaint();
  }

  /// Начало кадра: каналы слоя рук — в покой; слой снят — копия долой.
  void _armsReset() {
    final anim = _armAnim;
    if (anim == null) return;
    anim
      ..time = 0
      ..apply(mix: 1);
    if (_armPose == null) {
      anim.dispose();
      _armAnim = null;
    }
  }

  /// После клипов и петель, до формы рукава: руки — по слою.
  void _armsApply(double dt) {
    final pose = _armPose;
    final anim = _armAnim;
    if (pose == null || anim == null) return;
    final to = pose.to;
    if (to != null) _armT = math.min(to, _armT + dt);
    anim
      ..time = _armT
      ..apply(mix: 1);
  }

  // --- Эмоции сам по себе (заказчик 27.09: «если нет никаких действий, он
  // должен что-то показывать») ------------------------------------------
  // Раз в 40–90 с в тишине — эмоция по состоянию: голодный облизывается,
  // скучающе зевает, надувается; сонный зевает и клюёт носом; грустный
  // грустит, обижается; грязнуля встряхивается, трёт ушко; радостный
  // улыбается, смеётся, любит; обычный — улыбка и разбивки. Характер
  // сдвигает выбор: ласковый чаще показывает любовь, активный — смех,
  // спокойный реже всех, замкнутый чаще молчит. Подряд одно и то же — нет.
  // Когда — решает [_quiet]: разбивки покоя отсчёт эмоций только
  // приостанавливают (до 29.11 сбрасывали — и эмоции не приходили никогда).
  static const Map<String, List<BearFace>> _spontByMood = {
    'mood_hungry': [
      BearFace.lick,
      BearFace.lick,
      BearFace.yawn,
      BearFace.upset,
    ],
    'mood_sleepy': [BearFace.yawn, BearFace.yawn, BearFace.sleepy],
    'mood_sad': [BearFace.sad, BearFace.upset, BearFace.bonusSigh],
    'mood_dirty': [BearFace.bonusShake, BearFace.bonusEar, BearFace.upset],
    'mood_happy': [BearFace.love, BearFace.laugh, BearFace.tenderness],
    'mood_normal': [BearFace.love, BearFace.bonusListen, BearFace.bonusStretch],
  };
  static const Map<BearTrait, BearFace> _spontLike = {
    BearTrait.affectionate: BearFace.tenderness,
    BearTrait.active: BearFace.laugh,
  };
  BearFace? _lastSpont;

  void _playSpont() {
    // малыш: характер в покое не виден ([BabyIdle]); новорождённый молчит
    final baby = _baby;
    if (baby != null && !baby.spont) return;
    // замкнутый в семи случаях из десяти оставляет всё при себе
    if (baby == null &&
        _trait == BearTrait.reserved &&
        _random.nextDouble() < 0.7) {
      return;
    }
    final like = baby == null ? _spontLike[_trait] : null;
    final pool = [
      for (final face in _spontByMood[_moodPick] ?? const <BearFace>[])
        if (face != _lastSpont &&
            _clips.containsKey(face.clip) &&
            !(seated && face.standingPick))
          for (var i = 0; i < (face == like ? 3 : 1); i++) face,
    ];
    if (pool.isEmpty) return;
    final face = pool[_random.nextInt(pool.length)];
    _lastSpont = face;
    _lastBonus = face;
    play(face);
    _ownClip = _clip;
  }

  /// Эмоция, которая пришла раньше файла мишка: мишка только что появился
  /// (вошли в комнату, проснулся), а файл ещё грузится. Играет, как только
  /// артборд готов ([artboardChanged]), — раньше терялась (аудит 29.11).
  /// Так же ждёт, пока мишка в кровати проснётся ([_waking]): пробуждение
  /// начинается с открытых глаз.
  BearFace? _pending;

  /// Эмоция или реакция начата, а мишка ещё не доиграл: как освободится —
  /// [onDone].
  bool _owed = false;

  /// Мишка доиграл: эмоция или реакция кончилась по кадрам своего клипа
  /// (или после неё — то, что её перебило), и больше ничего не идёт.
  /// Приходит и после собственных разбивок и эмоций «сам по себе».
  /// По нему кухня ведёт цепочку еды ([RiveBearTrial.onDone]).
  VoidCallback? onDone;

  bool get _busy =>
      _clip != null ||
      _face != null ||
      _petting ||
      _outOn ||
      _script != null ||
      _pending != null;

  /// Кому сообщать, что мишка занят или свободен ([BearFaceCue.reportBusy]):
  /// сигналы «обрадуйся» и «удивись» ждут, пока мишка освободится.
  ValueChanged<bool>? onBusy;

  /// Что сообщено в последний раз.
  bool busyReported = false;

  void _reportBusy(bool busy) {
    if (busy == busyReported) return;
    busyReported = busy;
    onBusy?.call(busy);
  }

  void play(BearFace face) {
    // ⚠ лапки девочки — в работе (`docs/paws/plan.md`, разд. 10): у её рига
    // клипов лапок нет — плитки 46–50 ничего не делают и идущую эмоцию не
    // прерывают.
    if (face.paw && (artboard == null || !_clips.containsKey(face.clip))) {
      return;
    }
    // сидя шаг с ноги на ногу и наклон корпусом к плечу не играют: тело
    // спрятано или прибито ([BearFace.needsStanding]) — играет сидячая
    // замена ([BearFace.seatedClip]); в файле её нет — ничего, идущее не
    // прерывают
    final seat = seated && face.needsStanding;
    if (seat) {
      final name = face.seatedClip;
      if (name == null || (artboard != null && !_clips.containsKey(name))) {
        return;
      }
    }
    _ownClip = null;
    _owed = true;
    // занят с этой минуты, а не с ближайшего кадра
    _reportBusy(true);
    // файл ещё грузится — или мишка ещё просыпается: эмоция начнётся, когда
    // глаза открыты (пробуждение, 12.12), а не поверх закрытых глаз сна
    if (artboard == null || _waking) {
      _pending = face;
      return;
    }
    petCancel();
    // Прежняя эмоция ещё идёт — вернуть её в покой, иначе её лицо и поза
    // остаются поверх новой (заказчик 26.09: после каждой кнопки мишка
    // должен возвращаться в обычное состояние).
    _interrupt(_clip);
    final name = seat ? face.seatedClip : face.clip;
    final clip = name == null ? null : _clips[name];
    if (clip != null) {
      clip.time = 0;
      _clip = clip;
      _face = null;
      _t = 0;
      scheduleRepaint();
      return;
    }
    _clip = null;
    _face = face;
    _t = 0;
    scheduleRepaint();
  }

  /// Первый кадр каждой эмоции — покой: лицо-накладки скрыты, кости
  /// эмоции на месте.
  void _rest(Animation? clip) {
    if (clip == null) return;
    clip.time = 0;
    clip.apply(mix: 1);
  }

  @override
  void artboardChanged(Artboard artboard) {
    super.artboardChanged(artboard);
    _idle?.dispose();
    _faces?.dispose();
    _idle = artboard.animationNamed('idle_life');
    _calm?.dispose();
    _calm = artboard.animationNamed('idle_calm');
    _bodyOff?.dispose();
    _bodyOff = artboard.animationNamed('pose_body_off');
    _bodyOffHeart?.dispose();
    _bodyOffHeart = artboard.animationNamed('pose_body_off_heart');
    _breathHold?.dispose();
    _breathHold = artboard.animationNamed('pose_breath_hold');
    _quietBreathW = 0;
    _bBreath = artboard.component('b_breath');
    _eBreath = artboard.component('e_breath');
    _faces = artboard.animationNamed('face_demo');
    for (final clip in _clips.values) {
      clip.dispose();
    }
    _clips.clear();
    _clipFace.clear();
    for (final name in [
      for (final face in BearFace.values) ?face.clip,
      for (final face in BearFace.values) ?face.seatedClip,
      for (final trait in BearTrait.values)
        for (final kind in const ['touch', 'treat'])
          'reaction_trait_${trait.name}_$kind',
    ]) {
      if (_clips.containsKey(name)) continue;
      final animation = artboard.animationNamed(name);
      if (animation == null) continue;
      _clips[name] = animation;
      final face = BearFace.ofClip(name);
      if (face != null) _clipFace[animation] = face;
    }
    _petFace?.dispose();
    _petPass?.dispose();
    _petOut?.dispose();
    _petFace = artboard.animationNamed('pet_face');
    _petPass = artboard.animationNamed('pet_pass');
    _petOut = artboard.animationNamed('pet_out');
    _sleepIdle?.dispose();
    _eyesSquash?.dispose();
    _eyesShut?.dispose();
    _sleepIdle = artboard.animationNamed('idle_asleep');
    _eyesSquash = artboard.animationNamed('pose_eyes_squash');
    _eyesShut = artboard.animationNamed('pose_eyes_shut');
    for (final clip in _moods.values) {
      clip.dispose();
    }
    _moods.clear();
    for (final name in [
      'mood_normal',
      'mood_happy',
      'mood_sad',
      'mood_hungry',
      'mood_sleepy',
      'mood_sleepy_smile',
      'mood_doze',
      'mood_dirty',
      'mood_asleep',
      for (final trait in BearTrait.values) 'idle_trait_${trait.name}',
    ]) {
      final animation = artboard.animationNamed(name);
      if (animation != null) _moods[name] = animation;
    }
    // петли характера загрузились только сейчас — выбрать заново
    _mood = 'mood_normal';
    _moodPrev = 'mood_normal';
    _moodW = 1;
    _loopTo(_loopName());
    _moodW = 1;
    _eHead = artboard.component('e_head');
    _eHips = artboard.component('e_hips');
    _hipsRestY = _eHips?.y ?? 0;
    _armRest.clear();
    for (final side in const ['l', 'r']) {
      for (final bone in [
        'clav_$side',
        'arm_${side}1',
        'arm_${side}2',
        'arm_${side}3',
        'hand_$side',
        'side_$side',
      ]) {
        for (final prefix in const ['e_', 'b_']) {
          final c = artboard.component('$prefix$bone');
          if (c != null) {
            _armRest.add((c, c.x, c.y, c.rotation, c.scaleX, c.scaleY));
          }
        }
      }
    }
    _seatOn = false;
    _eArmL1 = artboard.component('e_arm_l1');
    _eArmR1 = artboard.component('e_arm_r1');
    _eArmL2 = artboard.component('e_arm_l2');
    _eArmR2 = artboard.component('e_arm_r2');
    final paws = artboard.component('paws_top') != null;
    _eSideL = paws ? artboard.component('e_side_l') : null;
    _eSideR = paws ? artboard.component('e_side_r') : null;
    _bHead = artboard.component('b_head');
    _bMouth = artboard.component('b_mouth');
    _eEarL3 = artboard.component('e_ear_l3');
    _eEarR3 = artboard.component('e_ear_r3');
    _eHood3 = artboard.component('e_hood3');
    _eCheekL = artboard.component('e_cheek_l');
    _eCheekR = artboard.component('e_cheek_r');
    _earL3Rest = _eEarL3?.rotation ?? 0;
    _earR3Rest = _eEarR3?.rotation ?? 0;
    _hood3Rest = _eHood3?.rotation ?? 0;
    _eBowLo = artboard.component('e_bow_lo');
    _eBowUp = artboard.component('e_bow_up');
    _bowLoRest = _eBowLo?.rotation ?? 0;
    _bowUpRest = _eBowUp?.rotation ?? 0;
    _cheekOn = 0;
    _headX = null;
    _mouthSignal.clear();
    for (final op in _mouthOp.values) {
      op.dispose();
    }
    _mouthOp.clear();
    _mouthZero?.dispose();
    _mouthZero = artboard.animationNamed('mop_zero');
    for (final kind in [..._mouthKinds, 'rest']) {
      final op = artboard.animationNamed('mop_$kind');
      if (op != null) _mouthOp[kind] = op;
      if (kind == 'rest') continue;
      final signal = artboard.component('mh_$kind');
      if (signal != null) _mouthSignal[kind] = signal;
    }
    _loadArms(artboard);
    _loadEyes(artboard);
    // слой рук — своя копия клипа нового артборда (у девочки клипа нет)
    _armAnim?.dispose();
    final armClip = _armPose?.clip;
    _armAnim = armClip == null ? null : artboard.animationNamed(armClip);
    _measureMouths();
    _measureEyes();
    _clipExit.clear();
    _outExit.clear();
    // эмоция пришла, пока файл грузился, — играет сейчас
    final pending = _pending;
    _pending = null;
    if (pending != null) play(pending);
    notifyListeners();
  }

  @override
  bool advance(double elapsedSeconds) {
    // Руки на столе: снять прошлые смещения, пока клипы не записали новые.
    _seatOff();
    _jiggleOff();
    _pawFadeReset();
    _armsReset();
    _advanceSleep(elapsedSeconds);
    _advanceBaby(elapsedSeconds);
    // Проснулся — эмоция, ждавшая открытых глаз ([_waking]), начинается.
    final waiting = _pending;
    if (waiting != null && !_waking) {
      _pending = null;
      play(waiting);
    }
    // Мишка доиграл в прошлом кадре — сказать здесь, до петли, по той же
    // причине, что и разбивка ниже: следующая эмоция цепочки (кухня: после
    // «Жуёт») ложится в этом же кадре.
    if (_owed && !_busy) {
      _owed = false;
      // свободен — сказать до «доиграл»: кто ждёт свободного мишку, узнаёт
      // это в самом «доиграл»
      _reportBusy(false);
      onDone?.call();
    }
    // Разбивку покоя запускаем до петли: сброс в покой при запуске
    // (`play` → `petCancel`) петля в этом же кадре перекроет.
    _advanceQuiet(elapsedSeconds);
    // Г: клип и «Гладим» гаснут раньше обычного — их кости, которых не
    // ключуют покой и петли, сначала ставятся в покой (последний кадр
    // клипа), а клип ложится поверх с силой: иначе при малой силе значения
    // копились бы от кадра к кадру и тело застывало в позе клипа
    _earlyBase(_clip, _clipExit, null);
    _earlyBase(_petOut, _outExit, _outOn ? _outT : null);
    // занят ли после «доиграл» и своих движений этого кадра
    _reportBusy(_busy);
    final idle = seated ? (_calm ?? _idle) : _idle;
    idle?.advanceAndApply(elapsedSeconds * _idleSpeed());
    // О6: под «Вздохнул», «Потянулся», «Прислушался» дыхание покоя — 20 %;
    // новорождённый ([BabyIdle.hush]) — покой на 40 % тише всегда
    final quiet = _quietBreathW;
    final hold = 1 - (1 - _babyHushNow) * (1 - 0.8 * quiet);
    if (hold > 0.001) {
      _breathHold
        ?..time = 0
        ..apply(mix: hold);
    }
    _applySleepIdle(elapsedSeconds);
    // Кончилась анимация — вернуть её кости в покой до петли настроения,
    // а не после: иначе на один кадр мишка вставал в «чистый» покой поверх
    // позы характера и дёргался (заказчик 27.09, кнопки 32, 33).
    final clip = _clip;
    if (clip != null) {
      clip.advance(elapsedSeconds);
      final early = _clipExit.activeFor(clip);
      if (clip.duration - clip.time <= 0 ||
          (early != null && clip.time >= early.$2)) {
        _rest(clip);
        _clip = null;
      }
    }
    _advanceMood(elapsedSeconds);
    // глаза петли — до клипа: по ним решаются моргание (А2) и ранний
    // выход клипа (Г)
    _loopLook = [for (final eye in _eyes) eye.look()];
    for (final eye in _eyes) {
      eye.closedLoop = eye.sensor.y;
    }
    final live = _clip;
    _quietBreathW = 0;
    if (live != null) {
      // Своя анимация поверх покоя. Края смешиваются плавной кривой: поза
      // характера или настроения (голова ниже, взгляд в сторону) перетекает
      // в анимацию, а не перескакивает. Вход и выход — свои у плитки (О5,
      // разбор 11.12): «Вздрогнул» входит за 0,03 с, разбивки — за 0,3 с и
      // выходят за 0,4 с, остальные — 0,35 с и выход от закрытия рта.
      final face = _clipFace[live];
      final closeAt = _mouthCloseAt[live];
      final outLen =
          face?.blendOut ??
          (closeAt == null
              ? 0.35
              : math.min(0.9, live.duration - closeAt + 0.25));
      final blendIn = face?.blendIn ?? 0.35;
      var w = clipEdgeWeight(live.time, live.duration, blendIn, outLen);
      final early = _early(_clipExit, live, live.time, outLen);
      if (early != null) {
        final (from, to) = early;
        final rise = blendIn <= 0 ? 1.0 : live.time / blendIn;
        final fall = to <= from ? 0.0 : (to - live.time) / (to - from);
        w = math.min(
          w,
          Curves.easeInOut.transform(math.min(rise, fall).clamp(0.0, 1.0)),
        );
      }
      live.apply(mix: w);
      if (face != null && face.quietBreath) _quietBreathW = w;
    }
    final face = _face;
    final faces = _faces;
    if (face != null && faces != null) {
      _t += elapsedSeconds;
      if (_t >= face.hold) {
        _face = null;
      } else {
        final edge = _t < _fade
            ? _t / _fade
            : _t > face.hold - _fade
            ? (face.hold - _t) / _fade
            : 1.0;
        faces.time = face.frame;
        faces.apply(mix: Curves.easeInOutCubic.transform(edge.clamp(0.0, 1.0)));
      }
    }
    _pawFadeApply(elapsedSeconds);
    _advancePet(elapsedSeconds);
    _resolveMouths();
    _resolveEyes();
    _armsApply(elapsedSeconds);
    _resolveArms();
    _applySleepEyes();
    _resolveMarks();
    final hips = _eHips;
    if (seated && hips != null) hips.y = _hipsRestY;
    _seatApply();
    _jiggleApply(elapsedSeconds);
    if (armsAtRest) _armsToRest();
    // Тело гаснет поверх всего: эмоции ключуют прозрачность расправленной
    // кофты у подмышек, и она проявлялась бы над кофтой прежнего мишка.
    // Тело — картинка на виду (малыш, [heartOnBody]): сердце «Любви» горит.
    if (headOnly) {
      (heartOnBody ? _bodyOffHeart ?? _bodyOff : _bodyOff)
        ?..time = 0
        ..apply(mix: 1);
    }
    super.advance(0);
    _jiggleMeasure(elapsedSeconds);
    final breath = this.breath;
    final b = _bBreath;
    if (breath != null && b != null) {
      final e = _eBreath;
      breath.value =
          (b.scaleY - _breathMid) / _breathHalf +
          (e == null ? 0 : (e.scaleY - 1) / _breathHalf);
    }
    final mouth = _bMouth?.worldTransform;
    if (mouth != null) mouthSpot?.value = Offset(mouth[4], mouth[5]);
    return true;
  }

  @override
  void dispose() {
    _idle?.dispose();
    _calm?.dispose();
    _bodyOff?.dispose();
    _bodyOffHeart?.dispose();
    _breathHold?.dispose();
    _faces?.dispose();
    _petFace?.dispose();
    _petPass?.dispose();
    _petOut?.dispose();
    _sleepIdle?.dispose();
    _eyesSquash?.dispose();
    _eyesShut?.dispose();
    _mouthZero?.dispose();
    _armAnim?.dispose();
    for (final eye in _eyes) {
      eye.still.dispose();
      for (final a in eye.only.values) {
        a.dispose();
      }
    }
    for (final clip in [
      ..._moods.values,
      ..._clips.values,
      ..._mouthOp.values,
      ..._aop.values,
      for (final fade in _pawFades) fade.anim,
    ]) {
      clip.dispose();
    }
    super.dispose();
  }
}

/// Глаз для [_TrialPainter._resolveEyes]: датчики, обёртка бусины, клип
/// «глаз без моргания» и решение о моргании.
class _Eye {
  _Eye({
    required this.sensor,
    required this.drop,
    required this.blink,
    required this.wrap,
    required this.still,
  });

  /// Датчик закрытости `es_<s>` (y: 0 — открыт, 1 — закрыт).
  final Component sensor;

  /// Узел опускания бусины морганием покоя `e_bead_<s>_idle` (y, px).
  final Component drop;

  /// Датчик моргания `eb_<s>` (y — прозрачность бусины моргания); null —
  /// прежний файл.
  final Component? blink;

  /// Обёртка бусины `e_bead_<s>` (высота — scaleY, сдвиг вниз — y).
  final Component? wrap;

  final Animation still;
  final EyeBlinkGate gate = EyeBlinkGate();

  /// Датчики дужки `ea_<s>` и черты сна `el_<s>`, клипы «только бусина /
  /// дужка / черта» (п. 2 списка 12.12); пусто — прежний файл.
  Component? arcSensor;
  Component? lineSensor;

  /// Картинка бусины `gaze_bead_<s>_img` и её высота в покое — сколько
  /// бусины видно (моргание и позы сна сплющивают картинку).
  Component? image;
  double imageRest = 1;
  final Map<EyeKind, Animation> only = {};
  final EyeMarkGate markGate = EyeMarkGate();

  /// Датчик закрытости по петле настроения — до клипа, в этом кадре.
  double closedLoop = 0;

  /// Высота обёртки в покое (`mood_normal`).
  double heightRest = 1;

  EyeLook look() =>
      EyeLook(closed: sensor.y, height: wrap?.scaleY ?? 1, drop: wrap?.y ?? 0);
}

/// Ранний выход одного клипа (Г, листы для Ирины 12.12): окно считается,
/// когда клип начался, решение «раньше или как обычно» — в начале окна, по
/// глазам петли в этот момент, и держится до конца клипа (сила клипа без
/// скачков).
class _EarlyExit {
  Animation? _clip;
  double _t = 0;
  (double, double)? _window;
  bool? _early;

  /// Окно, если ранний выход действует для [clip] в момент [t].
  (double, double)? window(
    Animation clip,
    double t, {
    required double eyesBack,
    required double normalOut,
    required bool Function() loopDiffers,
  }) {
    if (!identical(_clip, clip) || t + 1e-9 < _t) {
      _clip = clip;
      _early = null;
      _window = earlyExitWindow(
        eyesBack: eyesBack,
        duration: clip.duration,
        normalOut: normalOut,
      );
    }
    _t = t;
    final win = _window;
    if (win == null) return null;
    if (_early == null && t >= win.$1) _early = loopDiffers();
    return _early == true ? win : null;
  }

  /// Решено ли гасить [clip] раньше (без пересчёта).
  (double, double)? activeFor(Animation? clip) =>
      clip != null && identical(_clip, clip) && _early == true ? _window : null;

  void clear() {
    _clip = null;
    _early = null;
    _window = null;
  }
}

/// Рука для [_TrialPainter._resolveArms]: кости, их покой и законы.
class _Arm {
  _Arm({
    required this.side,
    required this.sign,
    required this.eArm,
    required this.bArm,
    required this.eClav,
    required this.eSide,
    required this.eElbow,
    required this.fans,
    required this.fanRest,
    required this.eArmRest,
    required this.bArmRest,
    required this.clavRest,
    required this.elbowRest,
    required this.resolver,
  });

  final String side;
  final double sign;
  final Component eArm;
  final Component bArm;
  final Component eClav;
  final Component eSide;

  /// Кость эмоции локтя `e_arm_<s>3`; нет — null.
  final Component? eElbow;

  /// Кости веера локтя `e_fan_<s>1…5` и их покой; нет — пусто.
  final List<Component> fans;
  final List<double> fanRest;
  final double eArmRest;
  final double bArmRest;
  final double clavRest;
  final double elbowRest;
  final ArmResolver resolver;

  /// Пока гаснет прерванный клип лапок, двигающий эту руку, — она до него.
  ArmBase? fadeBase;

  /// θ, градусы (п. 1.1): подъём от покоя `e_arm_*1` и `b_arm_*1`, у правой
  /// руки — со знаком минус; локоть и кисть не входят.
  double get theta =>
      sign *
      ((eArm.rotation - eArmRest) + (bArm.rotation - bArmRest)) *
      180 /
      math.pi;
}

/// Гаснущая копия прерванного клипа лапок: время перехвата и возраст, с.
class _PawFade {
  _PawFade(this.anim, this.at, this.name);

  final Animation anim;
  final double at;
  final String name;
  double age = 0;

  /// Какую руку двигает: `paw_up_l` — левую по экрану, `paw_up_r` — правую,
  /// `paw_up_both` и развёртка — обе.
  bool moves(String side) => name.endsWith('_l')
      ? side == 'l'
      : name.endsWith('_r')
      ? side == 'r'
      : true;
}

/// Только для тестов: художник мишка, у которого артборда ещё нет (файл
/// грузится, `play` копит эмоцию в очереди).
@visibleForTesting
BearPainterProbe bearPainterProbe() => BearPainterProbe._(_TrialPainter());

@visibleForTesting
final class BearPainterProbe {
  BearPainterProbe._(this._painter);

  final _TrialPainter _painter;

  void play(BearFace face) => _painter.play(face);

  /// Сидит (кухня, кровать, ванна) — [RiveBearTrial.seated].
  set seated(bool value) => _painter.seated = value;

  /// Эмоция в очереди до загрузки файла.
  BearFace? get pending => _painter._pending;

  /// Эмоция начата, ждём, пока мишка доиграет.
  bool get owed => _painter._owed;

  /// Кому сообщать «занят / свободен» ([BearFaceCue.reportBusy]).
  set onBusy(ValueChanged<bool>? value) => _painter.onBusy = value;

  /// Что сообщено в последний раз.
  bool get busyReported => _painter.busyReported;

  /// Уложили ([instant] — уже спит, как при открытии «Сна») или разбудили
  /// — [RiveBearTrial.asleep].
  void setAsleep(bool value, {bool instant = false}) =>
      _painter.setAsleep(value, instant: instant);

  /// Прошло [seconds] секунд сна или пробуждения — как в кадре мишка.
  void advanceSleep(double seconds) => _painter._advanceSleep(seconds);

  /// Сон снят, а мишка ещё просыпается: эмоции ждут открытых глаз.
  bool get waking => _painter._waking;

  // --- Покадровый прогон рига (список по TestFlight 12.12, п. 2) -----------
  // Тот же художник, что на экране, на настоящем артборде: кадр за кадром,
  // со всеми смесями приложения (покой, петли, клип, «Гладим», сон, малыш,
  // гашение моргания) — `test/eye_mix_test.dart`.

  /// Артборд загружен (как `RiveFileWidget` при загрузке файла).
  void attach(Artboard artboard) => _painter.artboardChanged(artboard);

  /// Кадр мишка: [seconds] с прошло с прошлого.
  void advance(double seconds) => _painter.advance(seconds);

  /// Малыш стадий 1–2 ([RiveBearTrial.baby]).
  set baby(BabyIdle? value) => _painter.baby = value;

  /// Только голова ([RiveBearTrial.headOnly]).
  set headOnly(bool value) => _painter.headOnly = value;

  /// Сердце «Любви» горит и без тела рига ([RiveBearTrial.heartOnBody]).
  set heartOnBody(bool value) => _painter.heartOnBody = value;

  /// Своих движений не начинать ([RiveBearTrial.holdStill]).
  set holdStill(bool value) => _painter.holdStill = value;

  /// Реакция характера на касание или угощение.
  void playReaction({required bool treat}) =>
      _painter.playReaction(treat: treat);

  /// «Гладим»: палец коснулся, повёл ([x] −1…1, [distance] px), отпустил.
  void petStart() => _painter.petStart();
  void petMove(double x, double distance) => _painter.petMove(x, distance);
  void petEnd() => _painter.petEnd();

  /// Кнопка «Гладим»: «рука» ходит по голове 3 с.
  void scriptedPet() => _painter.scriptedPet();

  /// Играет ли сейчас клип (эмоция, разбивка, реакция).
  bool get clipOn => _painter._clip != null;

  /// Характер: [real] — настоящий (сервер), иначе плитка 25–30.
  void setTrait(BearTrait trait, {bool real = false}) =>
      _painter.setTrait(trait, real: real);

  /// Настроение: [real] — по показателям (`BearLife`), иначе плитка 13–18.
  void setMood(String name, {bool real = false}) =>
      _painter.setMood(name, real: real);

  /// Петля характера играет и при особом настроении (плитка характера
  /// нажата позже плитки настроения).
  bool get traitOverMood => _painter._traitOverMood;

  void dispose() => _painter.dispose();
}
