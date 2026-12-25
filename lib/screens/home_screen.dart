import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../backend/telemetry.dart';
import '../bear/bear.dart';
import '../bear/bear_accents.dart';
import '../bear/rive_bear_trial.dart';
import '../alarm/wake_alarm.dart';
import '../game/app_section.dart';
import '../game/baby_look.dart';
import '../game/bath_layers.dart';
import '../game/game_calendar.dart';
import '../game/eaten_dishes.dart';
import '../game/food.dart';
import '../game/game_state.dart';
import '../game/growth_steps.dart';
import '../game/pet_name.dart';
import '../game/play_toy.dart';
import '../game/test_stubs.dart';
import '../game/room_kind.dart';
import '../game/room_slots.dart';
import '../game/shop_items.dart';
import '../l10n/catalog_l10n.dart';
import '../l10n/coin_bonus_l10n.dart';
import '../l10n/food_l10n.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart' show girlVerb, petDisplayName, stageTitle;
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/day_window.dart';
import '../widgets/emotion_test_strip.dart';
import '../widgets/fade_swap.dart';
import '../widgets/alarm_sheet.dart';
import '../widgets/bath_baby.dart';
import '../widgets/bath_room.dart';
import '../widgets/bath_scene.dart';
import '../widgets/bedroom_scene.dart';
import '../widgets/cradle_scene.dart';
import '../widgets/kitchen_cooking.dart';
import '../widgets/kitchen_scene.dart';
import '../widgets/night_window.dart';
import '../widgets/sleep_thought.dart';
import '../widgets/care_stats_panel.dart';
import '../widgets/dish_carousel.dart';
import '../widgets/daily_sheet.dart';
import '../widgets/share_card.dart';
import '../widgets/sleeping_elsewhere.dart';
import '../widgets/gift_reveal.dart' show showCoinReward;
import '../widgets/glass_cover.dart';
import '../widgets/glass_panel.dart' show glassRoute;
import '../widgets/hero_portrait.dart';
import '../widgets/notify_prompt.dart';
import '../widgets/sleep_countdown.dart';
import '../game/launch_wait.dart';
import '../game/referral_info.dart';
import '../widgets/feed_burst.dart';
import '../widgets/furnish_bar.dart';
import '../widgets/growth_scene.dart';
import '../widgets/home_zones.dart';
import '../widgets/paw_menu.dart';
import '../widgets/paw_zone.dart';
import '../widgets/pet_header.dart';
import '../widgets/pet_speech_bubble.dart';
import '../widgets/play_scene.dart';
import '../widgets/tablet_scale.dart';
import '../widgets/baby_body.dart';
import '../widgets/kitchen_baby.dart';
import '../widgets/kitchen_bear.dart';
import '../widgets/kitchen_hint.dart';
import '../widgets/lesson_joy.dart';
import '../widgets/lesson_lift.dart';
import '../widgets/nursery_baby.dart';
import '../widgets/stats_test_panel.dart';
import '../bear/bear_life.dart';
import '../widgets/room_item_sheet.dart';
import '../widgets/room_ceiling.dart';
import '../widgets/room_slot_layer.dart';
import '../widgets/room_swipe.dart';
import '../game/room_camera.dart' show grownBearFeet, grownBearScale;
import '../widgets/room_enter_glide.dart';
import '../widgets/room_scene_backdrop.dart';
import '../widgets/purchase_confirm.dart';
import '../widgets/room_surfaces.dart';
import '../widgets/sleep_zzz.dart';
import '../widgets/section_sheet.dart';
import 'care_screen.dart';
import 'catalog_screen.dart';
import 'feed_screen.dart';
import 'growth_screen.dart';
import 'learning_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'shop_screen.dart';
import '../widgets/top_toast.dart';
import '../widgets/food_image.dart';

/// Что стало с будильником, на [time] (прежний — [previous]) — текст
/// уведомления сверху. На планшете — «планшета», не «телефона» (заказчик
/// 01.12: «Да, на планшете «планшета»»); на телефоне — как было.
String wakeAlarmText(
  BuildContext context,
  WakeAlarmOutcome outcome,
  TimeOfDay time,
  TimeOfDay? previous,
) {
  final l10n = context.l10n;
  final format = MaterialLocalizations.of(context);
  String show(TimeOfDay t) =>
      format.formatTimeOfDay(t, alwaysUse24HourFormat: true);
  final at = show(time);
  final tablet = TabletScale.isTablet(context);
  final clock = tablet
      ? l10n.wakeAlarmClockTablet(at)
      : l10n.wakeAlarmClock(at);
  return switch (outcome) {
    WakeAlarmOutcome.clock =>
      previous != null && previous != time
          // Из чужих «Часов» старый будильник не убрать — честно
          // говорим, где он остался.
          ? '$clock. ${l10n.wakeAlarmClockOld(show(previous))}'
          : clock,
    WakeAlarmOutcome.alarmKit => l10n.wakeAlarmSystem(at),
    WakeAlarmOutcome.notification => l10n.wakeAlarmNotification(at),
    WakeAlarmOutcome.preview =>
      tablet ? l10n.wakeAlarmPreviewTablet(at) : l10n.wakeAlarmPreview(at),
    WakeAlarmOutcome.denied =>
      tablet ? l10n.wakeAlarmDeniedTablet : l10n.wakeAlarmDenied,
    WakeAlarmOutcome.failed => l10n.wakeAlarmFailed,
  };
}

/// Главный экран — комната с питомцем (КП 3).
///
/// Собран по макету, но без механик, которых нет в КП: полосы уровня, счётчика
/// сердец, кнопок камеры и подарка, вкладки «Достижения». Всё это отнесено во
/// вторую версию — см. `docs/design-review.md`.
///
/// Фон комнаты пока однотонный: сцена комнаты с мебелью — это раздел 10 КП,
/// отдельная работа с ассетами.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.game,
    required this.language,
    required this.onLanguageChanged,
    this.calendar = const GameCalendar(),
    this.onSignOut,
    this.onRename,
    this.wakeAlarm,
  });

  final BearController controller;

  /// Кошелёк, инвентарь и прогресс — всё, что не уезжает в риг.
  final GameState game;

  final GameCalendar calendar;

  /// Язык живёт выше по дереву: тот же выбор управляет репликами питомца
  /// и текстами уведомлений, поэтому экран настроек им не владеет.
  final BearLanguage language;
  final ValueChanged<BearLanguage> onLanguageChanged;

  /// Выход из аккаунта (КП 14.2). `null` — пункта выхода нет ни в профиле,
  /// ни в настройках.
  final VoidCallback? onSignOut;

  /// Переименовать питомца (КП 2.3). `null` — карандаша рядом с именем нет.
  final Future<PetNameError?> Function(String name)? onRename;

  /// Будильник «проснёмся вместе»: ставит время в будильник телефона.
  /// `null` — только запомнить время (тесты, старые вызовы).
  final WakeAlarm? wakeAlarm;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  /// Открытая комната. Живёт в памяти экрана: это не прогресс, а взгляд —
  /// куда человек сейчас смотрит. Уходить на сервер здесь нечему.
  RoomKind _room = RoomKind.nursery;

  /// Откуда пришли в [_room]: «ребёнок» доезжает оттуда до своего места
  /// (п. 33, `RoomEnterGlide`); `null` — с запуска.
  RoomKind? _cameFrom;

  /// Мишку уложили спать: глаза закрыты, кнопка на ковре убрана.
  /// Сон живёт на сервере (миграция 0016): уложили — спит, пока не
  /// разбудят, не покормят, не займутся им или не выспится сам; уход из
  /// спальни его не будит.
  bool get _asleep => widget.game.asleep;

  /// ⚠ Проверка файла аниматора в игровой (заказчик 26.09): выражения
  /// лица мишки (`bearAsset`: `bear_boy_v3.riv`, `bear_girl_v2.riv`).
  final BearFaceCue _faceCue = BearFaceCue();

  /// ⚠ Макет анимации роста (ТЗ 5.6, план 05.12, раздел 4): ведёт сцену в
  /// игровой. У настоящих игроков выключена (`kGrowthSceneShown`) — там
  /// прежнее уведомление «подрос!»; смотреть — плиткой «Подрос» в
  /// проверочной ленте эмоций. Памятка — `docs/rive-bear.md`, «Анимация
  /// роста (макет)».
  late final GrowthDirector _growth = GrowthDirector(vsync: this)
    ..hops = _growthHops
    ..onEvent = _onGrowthEvent;

  /// «Ура» лапками в радости роста (мальчик-«ребёнок»): клип
  /// `paw_cheer_both` слоем рук поверх «Восторга». ⚠ ждёт согласования:
  /// вид локтя (плитка 50) — заказчик ответит позже (план 05.12, п. 11.3);
  /// виден только в макете, плиткой «Подрос». Сверх КП (заказчик 11.12,
  /// `docs/over-kp.md`): пока [kOverKpShown] выключен, не играет.
  BearArmPose? _growthArms;
  int _growthArmsSerial = 0;
  Timer? _growthArmsTimer;

  /// «Поиграть» (КП 4.3 «действия ухода — игра», 6.4; ТЗ аниматора
  /// `act_play`, стадии 2–5; заказчик 12.12: «Да, делай „Поиграть“»): кнопка
  /// в игровой и облачко «Поиграем?» — игрушка у ковра подпрыгивает, мишка
  /// «Удивление» → реакция характера → «Смех»; в конце засчитано
  /// (`playWithBear`). Сцена — [PlayDirector], `docs/rive-bear.md`,
  /// «Поиграть».
  late final PlayDirector _play = PlayDirector(vsync: this, cue: _faceCue);

  /// Облачко «Поиграем?» нажали в другой комнате — игра начнётся, когда
  /// игровая будет на экране (мишка игровой слушает [_faceCue] с её
  /// появления).
  bool _playPending = false;

  /// Облачко-реплика мишки над кольцами (КП 3.4, 13.3). Заказчик 26.09:
  /// пока скрыто во всех комнатах, вернём позже — включить здесь.
  /// Пузырь вернулся в игровую (заказчик 27.09, живой мишка): реплика по
  /// состоянию и нужде (`BearLife`), тап — действие. В других комнатах —
  /// пока нет (заказчик 26.09).
  static const bool _showSpeechBubble = true;

  /// Живой мишка: состояние по показателям с гистерезисом, однократные
  /// реакции на события (голод, покормили, проснулся, вошли).
  late final BearLife _life = BearLife(
    controller: widget.controller,
    cue: _faceCue,
  );
  Timer? _lifeTimer;

  /// Мишка для экрана: сообщает о том, что экрану нужно целиком (стадия,
  /// герой, характер, повод для реплики, просьба), но не о каждом шаге
  /// показателей ([_BearScreen]). Создаётся сразу в initState.
  late final _BearScreen _bearScreen;

  /// Возраст в шапке — какой показан ([_checkAge]).
  GameAge? _shownAge;

  /// Картинки спальни раскодированы заранее — один раз на экран.
  bool _bedroomWarm = false;

  /// Смена комнаты — мягким переходом (тест 06.12, U-46, решение
  /// заказчика: «мягкий переход 0,25 с — комната гаснет и проявляется,
  /// двух мишек сразу нет»). Раньше комната менялась за один кадр.
  /// Гаснет только сама комната — шапка, кольца и лапа на месте; в каждый
  /// миг на экране одна комната и один мишка ([FadeSwap]).
  late final FadeSwap<RoomKind> _roomSwap = FadeSwap(
    vsync: this,
    current: () => _room,
    onSwap: (room) {
      if (mounted) _swapRoom(room);
    },
  );

  void _showRoom(RoomKind room) =>
      _roomSwap.go(room, instant: MediaQuery.disableAnimationsOf(context));

  // --- Свайп по комнатам (заказчик 12.12, список по TestFlight, п. 10) ------

  /// Можно ли сейчас листать комнаты свайпом. Нельзя во время сцен — еды
  /// (блюдо, бутылочка, готовка, пузырь сытости), купания и подгузника,
  /// «Поиграть», засыпания и пробуждения ([_sleepScene]), анимации роста; в
  /// обустройстве; пока поверх комнаты окна запуска, урок, магазин или
  /// любое другое окно. Сам сон свайп не останавливает — как и кольца,
  /// которые во сне ведут по комнатам (решение 12.12). Там, где палец
  /// листает своё (лента эмоций, дуга блюд), жест забирают они сами
  /// ([RoomSwipe]).
  bool _roomSwipeReady() =>
      _roomReady &&
      !_launchHold &&
      !_furnishing &&
      !_lessonOpen &&
      _shopCover <= 0 &&
      !_sleepScene &&
      !_growth.visible &&
      !_play.busy &&
      !_bath.busy &&
      !_diaper.busy &&
      !_potty.busy &&
      !_toilet.busy &&
      !_bottleBusy &&
      !_eating &&
      !_fx.busy &&
      _cooking == null &&
      _cookPending == null &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  /// Свайп засчитан: [next] — влево, следующая комната; иначе — предыдущая.
  /// На крайней комнате ([kRoomSwipeWraps] выключен) ничего не происходит.
  void _swipeRoom(bool next) {
    if (!mounted || !_roomSwipeReady()) return;
    final to = swipeRoom(_roomSwap.target, next: next);
    if (to != null) _showRoom(to);
  }

  /// Сцена сна: засыпание — отсчёт до сна на одеяле в спальне
  /// ([BedroomScene.fallAsleep], 4 с) — и пробуждение (≈ 8 с: «Потянулся»
  /// → «Смех», `BearLife.wakeSequence`). Пока идёт, свайп комнаты ждёт.
  bool _sleepScene = false;
  Timer? _sleepSceneTimer;
  static const Duration _wakeScene = Duration(seconds: 8);

  void _startSleepScene(Duration length) {
    _sleepSceneTimer?.cancel();
    _sleepScene = true;
    _sleepSceneTimer = Timer(length, () {
      _sleepSceneTimer = null;
      _sleepScene = false;
      if (mounted) setState(() {});
    });
  }

  /// Мишка на кухне ест блюдо — от нажатия на тарелку до «доел»
  /// ([KitchenBear.onAte]); свайп комнаты ждёт. Не пришло «доел» (ушли с
  /// кухни, мишка не доиграл) — снимается сам через [_gapHoldMax].
  bool _eating = false;
  Timer? _eatingTimer;

  void _startEating() {
    _eating = true;
    _eatingTimer?.cancel();
    _eatingTimer = Timer(_gapHoldMax, _stopEating);
  }

  void _stopEating() {
    _eatingTimer?.cancel();
    _eatingTimer = null;
    if (!_eating) return;
    _eating = false;
    if (mounted) setState(() {});
  }

  /// Мишка доел: свайп снова листает, на место съеденного блюда въезжает
  /// следующее (U-55).
  void _bearAte() {
    _stopEating();
    _releaseGap();
  }

  void _swapRoom(RoomKind room) {
    if (room == _room) return;
    // Облачко «Поиграем?» нажали не в игровой — игра начнётся в ней.
    final playNext = _playPending && room == RoomKind.nursery;
    // Ушли из игровой посреди игры — она снимается; уже смеялся —
    // засчитана ([PlayDirector.abort]).
    _cancelPlay();
    // Ушли из игровой посреди анимации роста — сцена снимается (вид —
    // новый, стадия считается показанной).
    _growth.abort();
    _lessonJoy.drop();
    // Ушли из ванной посреди купания — оно обрывается; мишка уже успел
    // сесть в ванну — купание засчитано. Смена подгузника обрывается так
    // же: свежий уже лёг — она засчитана раньше, нет — не засчитана.
    _cancelBath();
    _cancelDiaper();
    _cancelPotty();
    _cancelToilet();
    _life
      ..present = _bearShownIn(room)
      ..inBed = room == RoomKind.bedroom
      ..inKitchen = room == RoomKind.kitchen;
    _eatingTimer?.cancel();
    // Комната — для ошибок в админке (где случилась).
    Telemetry.screen = room.name;
    setState(() {
      _cameFrom = _room;
      _room = room;
      // Ушли с кухни — мишка там больше не ест, блюда и готовка со стола
      // убираются.
      _eating = false;
      _dishesShown = false;
      _recipesShown = false;
      _cooking = null;
      _dropCookPending();
      _dropBottle();
      _resetArc();
    });
    // доезд при входе — один раз: потом (сон, обустройство) мишка просто
    // стоит на месте
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (mounted && _room == room) _cameFrom = null;
    });
    _maybePlayGrowth();
    if (playNext) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _startPlay())
        ..ensureVisualUpdate();
    }
  }

  /// Мишка на экране — в игровой, на кухне и в ванной (с 01.12 он стоит на
  /// коврике и купается); реакции «живого мишки» — только при нём.
  static bool _bearShownIn(RoomKind room) =>
      room == RoomKind.nursery ||
      room == RoomKind.kitchen ||
      room == RoomKind.bath;

  /// Кнопки на ковре: «Уложить спать» — мишка засыпает и закрывает глаза,
  /// «Разбудить» — открывает и дальше просто моргает.
  ///
  /// Заказчик 22.09 отложил связь с показателем сна «следующим шагом»; 25.09
  /// утвердил ночной режим: уложенный мишка спит на сервере, сон
  /// восстанавливается постепенно, остальные потребности падают вчетверо
  /// медленнее, уложил вовремя (20–23) — бонус (миграция 0016). Шкала сна
  /// сразу не прыгает до 100 — как и просил заказчик.
  void _putToBed() {
    widget.game.setAsleep(true);
    widget.controller.putToSleep(amount: 10);
  }

  void _wake() {
    widget.game.setAsleep(false);
    widget.controller.wakeBear();
    _maybePlayGrowth();
  }

  /// На какое время поставлен будильник «проснёмся вместе».
  ///
  /// Само время живёт в памяти экрана, а звонит будильник телефона:
  /// «Часы» на Android, системный будильник на iPhone с iOS 26, на старых
  /// iPhone — уведомление со звуком (заказчик 24.09). Привязка к аккаунту
  /// на Supabase — отдельным шагом.
  TimeOfDay? _alarm;

  Future<void> _pickAlarm() async {
    final picked = await showAlarmSheet(
      context: context,
      initial: _alarm ?? const TimeOfDay(hour: 7, minute: 30),
    );
    if (picked == null || !mounted) return;
    final previous = _alarm;
    setState(() => _alarm = picked);

    final alarm = widget.wakeAlarm;
    if (alarm == null) return;
    final l10n = context.l10n;
    // Имя ещё не давали — сервер хранит «Мой малыш»; в будильник телефона
    // оно должно попасть на языке игры, а не по-русски (U-01).
    final name = petDisplayName(l10n, widget.game.profile.name);
    final outcome = await alarm.set(
      picked,
      label: l10n.wakeAlarmLabel(name),
      stop: l10n.wakeAlarmStop,
      body: l10n.wakeAlarmBody(name),
    );
    if (!mounted) return;
    _toastWake(outcome, picked, previous, alarm);
  }

  /// Что стало с будильником — уведомлением сверху.
  void _toastWake(
    WakeAlarmOutcome outcome,
    TimeOfDay time,
    TimeOfDay? previous,
    WakeAlarm alarm,
  ) {
    final l10n = context.l10n;
    // Сверху, а не над кнопками на ковре: «Разбудить» и будильник
    // остаются под рукой, пока строка висит. Текст длинный — держится дольше.
    showTopToast(
      context,
      wakeAlarmText(context, outcome, time, previous),
      icon: Icons.alarm_rounded,
      duration: const Duration(seconds: 5),
      actionLabel: outcome == WakeAlarmOutcome.clock
          ? l10n.wakeAlarmOpenClock
          : null,
      onAction: outcome == WakeAlarmOutcome.clock ? alarm.openClock : null,
    );
  }

  /// Комната на экране готова: фон игровой (и выбранные стены и пол)
  /// раскодирован. До этого главный экран не виден — ни шапка, ни кольца,
  /// ни лента: тест 06.12, U-07 — первые 1,5–2 с был кремовый экран без
  /// комнаты, но с раскрытыми кольцами и облачком. Теперь комната со всем,
  /// что на ней, проявляется целиком (300 мс), а карточка «Родился малыш!»
  /// встаёт сразу, не дожидаясь её.
  bool _roomReady = false;
  Timer? _roomReadyFallback;

  /// Идут окна запуска: подарок дня, праздник монет, «Напоминать о
  /// малыше?». Вместе с первым запуском ([GameState.onboarding]) и
  /// неготовой комнатой — [_launchHold].
  bool _launching = true;

  /// Пока поверх комнаты окна запуска или комната ещё не готова, мишка
  /// молчит (U-07: первая реплика печаталась под окном и таяла почти сразу
  /// после крестика) и комнаты свайпом не листаются. Кольца с 12.12 сами не
  /// сворачиваются вовсе (п. 9) — ждать окон им больше не нужно (U-12).
  bool get _launchHold =>
      !_roomReady || _launching || widget.game.onboarding.value;

  /// Греет фон комнаты, с которой начинается игра; готово — главный экран
  /// проявляется. Не раскодировался за 4 с — проявляется всё равно.
  void _warmRoom() {
    final assets = [
      RoomKind.nursery.asset,
      ...RoomSurfaces.layersOf(widget.game),
      if (kNursery3d) ...DayWindow.layers,
    ];
    _roomReadyFallback = Timer(const Duration(seconds: 4), _showRoomReady);
    unawaited(
      Future.wait([
        for (final asset in assets)
          precacheImage(AssetImage(asset), context, onError: (_, _) {}),
      ]).whenComplete(_showRoomReady),
    );
  }

  void _showRoomReady() {
    _roomReadyFallback?.cancel();
    _roomReadyFallback = null;
    if (!mounted || _roomReady) return;
    setState(() => _roomReady = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bedroomWarm) return;
    _bedroomWarm = true;
    // Сначала — комната, с которой начинается игра: её ждёт главный экран.
    _warmRoom();
    // Сцена сна собрана из десятка картинок; если грузить их в момент
    // открытия, мишка появляется по частям. Греем, пока человек на главной.
    BedroomScene.warmUp(context);
    CradleScene.warmUp(context);
    KitchenBear.warmUp(context);
    BathScene.warmUp(context);
    BathBaby.warmUp(context);
    NurseryBaby.warmUp(context);
    KitchenBaby.warmUp(context);
  }

  void _runAction(BearAction action, {bool fromBubble = false}) {
    final controller = widget.controller;

    // Комната — следствие действия (`roomForAction`), а не отдельный выбор.
    final room = roomForAction(action);
    if (room != null) _showRoom(room);

    // Спит — кольца «Игра» и «Гигиена» только приводят в комнату, как
    // «Еда» на кухню (заказчик 26.09). Иначе «поиграть» и «помыть» уходили
    // на сервер, тот будил мишку, и панель «Мишка спит» мелькала и
    // пропадала. Будить — кнопкой на панели.
    if (_asleep && (action == BearAction.play || action == BearAction.wash)) {
      return;
    }

    switch (action) {
      // Кормление само по себе ничего не открывает: по решению заказчика
      // 20.09 «Еда» просто приводит мишку на кухню, а что он будет есть,
      // выбирается уже там — двумя кнопками на столе. Иначе комната
      // мелькала бы и тут же закрывалась листом, и нажатие выглядело бы
      // так, будто кухня ни при чём.
      case BearAction.feed:
        break;
      // Заказчик 27.09: кольца только переключают комнаты, показатели
      // от нажатия не растут — мыть, играть, гладить надо по-настоящему.
      case BearAction.wash:
        break;
      // Сон так же: кольцо только приводит в спальню, показатель не
      // пополняет — заказчик 22.09: «при нажатии кнопки на сон оно не
      // должно пополняться до 100%». Уложить — кнопкой на ковре.
      case BearAction.sleep:
        break;
      // «Поиграем?» в пузыре (КП 3.4) — то же, что кнопка «Поиграть» в
      // игровой (заказчик 12.12). Кольцо «Игра» по-прежнему только приводит
      // в игровую (заказчик 27.09).
      case BearAction.play:
        if (fromBubble) _startPlay();
      // «Погладь меня» в пузыре — то же касание, что по мишке (КП 7.6).
      // Кольцо «Любовь» сюда не попадает: у него своя комната.
      case BearAction.pet:
        if (fromBubble) _petBear();
      case BearAction.wake:
        controller.wakeBear();
      // «Пойдём учиться?» в пузыре (КП 3.4) — открывает раздел «Учимся»,
      // как пункт лапы. До 17.11 здесь была надпись «экран не собран».
      case BearAction.learn:
        _openSection(AppSection.learning);
      // Одежда продаётся в магазине (раздел «Гардероб»).
      case BearAction.dressUp:
        _openShop();
      case BearAction.decorate:
        _startFurnishing();
    }
  }

  /// Открывает экран поверх главного и возвращает вкладку на «Главную»:
  /// у разделов свои полноэкранные виды с кнопкой «назад», как на макете.
  Future<void> _open(Widget screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  /// Экран поверх размытой комнаты (заказчик 26.09): профиль, рост,
  /// дневник, настройки — комната остаётся сзади. Пока такой экран открыт,
  /// главный размыт целиком — с мишкой, лентой, лапой и кольцом (заказчик
  /// 06.12, тест U-17). [solid] — плотный фон: экраны, которые открываются
  /// из профиля (тест U-29).
  Future<void> _openGlass(Widget screen, {bool solid = false}) {
    final navigator = Navigator.of(context);
    return _cover.over(
      () => navigator.push<void>(
        glassRoute(screen, solid: solid, blur: _cover.routeSigma),
      ),
    );
  }

  /// Размытие главного экрана под профилем (тест 06.12, U-17). Создаётся
  /// сразу в initState.
  late final GlassCover _cover;

  /// Раздел открывается листом поверх комнаты, а не отдельным экраном
  /// (решение заказчика 20.09). Мишка при этом остаётся виден над листом —
  /// покупка и обучение происходят при нём, а не вместо него.
  Future<T?> _openSheet<T>(Widget screen) =>
      showSectionSheet<T>(context: context, builder: (_) => screen);

  /// Включён ли режим обустройства и какая вещь сейчас в руках.
  ///
  /// Заказчик 20.09 согласился развести магазин и комнату: магазин — касса,
  /// комната — только «куда поставить». Расстановка живёт прямо здесь, на
  /// сцене, а не на отдельном экране: расстановка — это примерка, а уйти
  /// на другой экран, выбрать вещь вслепую и вернуться смотреть — уже не
  /// примерка.
  bool _furnishing = false;
  ShopItem? _picked;

  /// Стены или пол, которые примеряют, пока открыто окно покупки.
  ShopItem? _surfacePreview;

  /// В ленте открыты «Стены» или «Пол»: крестиков мест нет, тапы по местам
  /// ничего не делают (заказчик 09.10: крестики — только когда ставят вещи).
  bool _surfaceTab = false;

  /// Высота ленты обустройства: комната приподнимается над ней, чтобы
  /// нижние места (ковёр) не прятались под лентой (заказчик 10.10).
  double _furnishBarHeight = 0;

  /// Открыт лист обучения и его высота (0 — закрыт): комната поднимается
  /// над ним, чтобы мишка был виден весь урок ([LessonLift], U-33).
  bool _lessonOpen = false;
  final ValueNotifier<double> _lessonSheet = ValueNotifier(0);

  /// Пока урок открыт, мишка игровой не начинает своих движений: радость
  /// верного ответа не обрывает их скачком ([LessonStill]).
  late final LessonStill _lessonStill = LessonStill()
    ..addListener(() {
      if (mounted) setState(() {});
    });

  /// Выбор стен или пола в ленте обустройства. Свои и бесплатные ставятся
  /// сразу; платные сначала примеряются — комната уже в новом цвете, пока
  /// человек решает в окне покупки, — и остаются, только если купили.
  Future<void> _pickSurface(ShopItem item) async {
    final game = widget.game;
    if (game.isPlaced(item.id)) return;
    if (!game.isOwned(item.id)) {
      if (item.price == 0) {
        if (!game.buy(item.id)) return;
      } else {
        setState(() => _surfacePreview = item);
        final ok = await buyItemConfirmed(
          context: context,
          game: game,
          item: item,
        );
        if (!mounted) return;
        setState(() => _surfacePreview = null);
        if (!ok) return;
      }
    }
    game.togglePlaced(item.id);
    setState(() {});
  }

  void _startFurnishing() {
    // Обставляется только детская: кухня и ванная — снятые кадры, мест в них
    // нет (заказчик 21.09: «они статичны»). Нажать «Обставить», стоя на
    // кухне, человек может — и попадёт туда, где обставлять есть что, а не
    // в пустую ленту без единого места.
    final toNursery = slotsOf(_room).isEmpty;
    // «Комната» в лапе посреди купания — тот же уход из ванной, что и
    // кольцом (проверка 01.12: купание оставалось «идущим», а гигиена и
    // монеты приходили при следующей смене комнаты).
    if (toNursery) {
      _cancelBath();
      _cancelDiaper();
      _cancelPotty();
      _cancelToilet();
    }
    // В обустройстве мишки нет — анимация роста и игра снимаются.
    _cancelPlay();
    _growth.abort();
    setState(() {
      if (toNursery) _room = RoomKind.nursery;
      _cameFrom = null;
      _furnishing = true;
      _picked = null;
      _surfaceTab = false;
    });
  }

  void _stopFurnishing() {
    setState(() {
      _furnishing = false;
      _picked = null;
      _surfaceTab = false;
    });
    _maybePlayGrowth();
  }

  /// Тап по месту в режиме обустройства.
  void _useSlot(RoomSlot slot) {
    if (_surfaceTab) return;
    final game = widget.game;
    final l10n = context.l10n;
    final picked = _picked;

    if (picked != null) {
      if (!slot.takes(picked)) {
        _toastFurnish(l10n.furnishNoSlot);
        return;
      }
      game.placeInSlot(slot.id, picked.id);
      _toastFurnish(l10n.furnishPlaced(shopItemName(l10n, picked.id)));
      setState(() => _picked = null);
      return;
    }

    // Вещь не выбрана: тап по занятому месту убирает вещь обратно к себе.
    final standing = game.itemInSlot(slot.id);
    if (standing == null) return;

    game.clearSlot(slot.id);
    _toastFurnish(l10n.furnishRemoved(shopItemName(l10n, standing)));
    setState(() {});
  }

  void _toastFurnish(String text) => showTopToast(context, text);

  void _openSection(AppSection section) {
    switch (section) {
      // «Комната» больше не список с ценами, а режим прямо на сцене.
      case AppSection.room:
        _startFurnishing();
      case AppSection.shop:
        _openShop();
      case AppSection.learning:
        _openLearning();
      case AppSection.catalog:
        _openSheet(CatalogScreen(controller: widget.controller));
      case AppSection.profile:
        _openGlass(_profileScreen());
      // «Главная» — это и есть комната на экране. Отдельного перехода у неё
      // нет: закрыл лист — ты дома.
      case AppSection.home:
        break;
    }
  }

  /// Обучение — лист по содержимому под подбородком мишки, комната не
  /// затемнена; верный ответ — «Восторг» мишки над листом (U-33, макет
  /// 06.12, вариант А). Пока лист открыт, комната приподнята над ним ровно
  /// настолько, чтобы голова мишки была видна: у новорождённого и малыша
  /// она ниже, чем у «ребёнка» на макете ([LessonLift]).
  Future<void> _openLearning() async {
    // урок ведёт мишка сам (радость верного ответа) — игра снимается
    _cancelPlay();
    setState(() => _lessonOpen = true);
    _lessonStill.open();
    await showSectionSheet<void>(
      context: context,
      fitContent: true,
      onHeight: (height) {
        if (_lessonOpen) _lessonSheet.value = height;
      },
      builder: (_) => LearningScreen(game: widget.game, onCorrect: _learnJoy),
    );
    // урок закрыт — отложенная радость не играет на другом экране
    _lessonJoy.drop();
    if (!mounted) return;
    _lessonStill.close();
    _lessonSheet.value = 0;
    setState(() => _lessonOpen = false);
  }

  /// Номер выражения мишка, которым началась последняя радость урока: стал
  /// другим — лицо мишка взял кто-то ещё ([LessonJoy.stillOurs]).
  int _learnJoySerial = -1;

  /// Верный ответ в обучении (КП 9.3, U-33): мишка над листом — «Восторг»
  /// (`emo_delight`, 3 с) на каждый верный ответ; пока сверх КП скрыто
  /// ([kOverKpShown], заказчик 11.12, `docs/over-kp.md`) — радость по КП,
  /// №2 «Смех» (`emo_laugh`, 4,2 с). Пока прежний не доиграл,
  /// новый ждёт его конца: перезапуск клипа с начала — скачок в покой
  /// посреди радости ([LessonJoy]). Начинается после ближайшего кадра, а не
  /// в касании: кадр с ответом бывает долгим, и вход клипа проскакивал бы
  /// за него (голова и рот прыгали, проверка 06.12, четвёртый круг).
  late final LessonJoy _lessonJoy = LessonJoy(
    length: Duration(milliseconds: (GrowthDirector.joyLength * 1000).round()),
    start: () {
      if (!mounted) return;
      _faceCue.show(kOverKpShown ? BearFace.delight : BearFace.laugh);
      _learnJoySerial = _faceCue.serial;
      _lessonStill.joyStarted();
    },
    nextFrame: (run) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => run())
        ..ensureVisualUpdate();
    },
    stillOurs: () => _faceCue.serial == _learnJoySerial && !_growth.busy,
  );

  void _learnJoy() => _lessonJoy.correct();

  /// Мишка доиграл (`RiveBearTrial.onDone`): цепочки «живого мишки», покой
  /// на время урока ([LessonStill]) и ждущий сигнал «обрадуйся» /
  /// «удивись» ([_accents]).
  void _bearDone() {
    _lessonStill.bearDone();
    _play.bearDone();
    _life.bearDone();
    _accents.poke();
  }

  // --- Сигналы «обрадуйся» и «удивись» (КП 4.8) -----------------------------

  /// Сигналы контроллера (`BearController.showHappy`, `showSurprise`) —
  /// видимому мишке (заказчик 12.12: «Начинай делать»; до этого они уходили
  /// в риг старого файла `bear_main.riv`, которого не было на экране).
  /// Радость — №2 «Смех», удивление — №3 «Удивление» ([BearAccent]).
  late final BearAccentSink _accentSink = BearAccentSink(_onAccent);

  /// Сигнал ждёт, пока мишка освободится, и своей минуты
  /// ([BearAccentQueue]): сцены, которые сами ведут мишку, он не перебивает
  /// и поверх идущей эмоции не начинается.
  late final BearAccentQueue _accents = BearAccentQueue(
    ready: _accentReady,
    start: _playAccent,
    nextFrame: (run) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => run())
        ..ensureVisualUpdate();
    },
  );

  void _onAccent(BearAccent accent) {
    if (!mounted) return;
    // Урок: «обрадуйся» приходит с последним верным ответом уровня
    // (`completeLevel`), и радость этого ответа уже идёт или вот-вот
    // начнётся — ею сигнал и исполнен, второго «Смеха» подряд нет.
    if (accent == BearAccent.happy && _lessonOpen && _lessonJoy.active) {
      return;
    }
    _accents.signal(accent);
  }

  /// Мишка на экране и может показать акцент: не спит, своей сцены нет
  /// (купание, подгузник, бутылочка, готовка, рост, обустройство), поверх
  /// комнаты ничего не открыто — кроме урока, над листом которого мишка
  /// виден (U-33), — и сам он ничего не играет ([BearFaceCue.bearBusy]).
  bool _accentReady() {
    if (!mounted) return false;
    final shown = _lessonOpen || (ModalRoute.of(context)?.isCurrent ?? true);
    return shown &&
        !_launchHold &&
        !_asleep &&
        !_furnishing &&
        (_life.present || _lessonOpen) &&
        !_life.muted &&
        !_growth.busy &&
        !_play.busy &&
        !_bath.busy &&
        !_diaper.busy &&
        !_potty.busy &&
        !_toilet.busy &&
        !_bottleBusy &&
        _cooking == null &&
        _cookPending == null &&
        !_lessonJoy.active &&
        !_faceCue.bearBusy;
  }

  void _playAccent(BearAccent accent) {
    // В уроке радость — радостью урока: следующий верный ответ встанет за
    // ней в очередь, а не начнёт «Смех» заново посреди этого (U-33).
    if (accent == BearAccent.happy && _lessonOpen) {
      _lessonJoy.cheer();
      return;
    }
    _faceCue.show(accent.face);
  }

  /// Магазин — стеклянной панелью на полэкрана (заказчик 10.10): над ней
  /// видна комната, и купленное встаёт в ней прямо на глазах. Вещь для
  /// игровой — сразу показываем игровую, где бы ни стоял человек.
  ///
  /// Вещь для пола встаёт низко — под панель (проверка 06.12, U-23: ковёр
  /// «уже в комнате», а не видно): комната приподнимается, чтобы купленное
  /// было видно над панелью целиком ([_shopSlot], [_shopCover]); магазин
  /// не закрывается. Закрыли магазин — комната опускается на место.
  Future<void> _openShop({ShopSection? section}) async {
    // купленное встаёт в комнату на глазах — игра снимается
    _cancelPlay();
    await showShopSheet(
      context,
      game: widget.game,
      section: section,
      onApplied: (item) {
        _showRoom(RoomKind.nursery);
        final slot = widget.game.slotOf(item.id);
        setState(() => _shopSlot = slot == null ? null : slotById(slot));
      },
      onCover: (cover) {
        if (!mounted || (cover - _shopCover).abs() < 0.5) return;
        setState(() => _shopCover = cover);
      },
    );
    if (!mounted) return;
    setState(() {
      _shopSlot = null;
      _shopCover = 0;
    });
  }

  /// Место вещи, только что купленной в открытом магазине: комната держит
  /// его над панелью (U-23). `null` — ничего не купили или магазин закрыт.
  RoomSlot? _shopSlot;

  /// Сколько точек снизу экрана закрывает панель магазина; 0 — закрыт.
  double _shopCover = 0;

  /// «Купить ещё» в конце ленты «Обставить» (заказчик 06.12, U-20): магазин
  /// сразу в разделе мебели этой вкладки («Интерьер»; рядом — «Декор» и
  /// «Игрушки»), а не на списке категорий; закрыли магазин — снова
  /// расстановка, лента на месте.
  Future<void> _shopFromFurnish() async {
    // Лента уходит, пока открыт магазин: купленное встаёт в комнату у
    // всех на глазах, без рамок мест. Сцена роста при этом не играет —
    // человек ещё обставляет.
    setState(() {
      _furnishing = false;
      _picked = null;
      _surfaceTab = false;
    });
    await _openShop(section: ShopSection.furniture);
    if (!mounted) return;
    _startFurnishing();
  }

  /// Профиль — единственный экран с ветвлением: из него открываются рост и
  /// настройки (КП 14.1, 14.2) — на плотном фоне: профиль под ними
  /// прозрачный, и его строки читались сквозь них (тест 06.12, U-29).
  ///
  /// «Дневник» спрятан (заказчик 06.12, тест U-06: в ТЗ его нет, события в
  /// нём были выдуманные); идея — в `docs/irina-wishes.md`. Экран
  /// `DiaryScreen` остаётся в коде: вернуть — передать `onOpenDiary`.
  Widget _profileScreen() => ProfileScreen(
    controller: widget.controller,
    game: widget.game,
    calendar: widget.calendar,
    language: widget.language,
    onOpenGrowth: () => _openGlass(
      GrowthScreen(controller: widget.controller, profile: widget.game.profile),
      solid: true,
    ),
    onSignOut: widget.onSignOut == null ? null : _signOut,
    onRename: widget.onRename,
    // Портрет своего героя — живой мишка из комнаты (тест 06.12, U-18).
    portrait: (skin, trait) => HeroPortrait(skin: skin, trait: trait),
    onOpenSettings: () => _openGlass(
      SettingsScreen(
        game: widget.game,
        language: widget.language,
        onLanguageChanged: widget.onLanguageChanged,
        onSignOut: widget.onSignOut == null ? null : _signOut,
      ),
      solid: true,
    ),
  );

  /// Выход: сначала закрываем всё, что открыто поверх главного экрана, и
  /// только потом сообщаем наверх.
  ///
  /// Порядок здесь не косметический. Приложение по этому вызову подменяет
  /// корневой экран на вход, но профиль и настройки лежат в стеке **над**
  /// ним и сами никуда не денутся — вышедший человек остался бы смотреть на
  /// свой же профиль, а под ним висел бы экран входа.
  void _signOut() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onSignOut?.call();
  }

  /// Тап по месту в комнате — занятому или свободному.
  ///
  /// Один обработчик на оба случая: для человека это одно действие —
  /// решить, что здесь стоит. Лист сам покажет «убрать», если место занято.
  void _openSlotSheet(RoomSlot slot) {
    showSlotSheet(
      context: context,
      game: widget.game,
      slot: slot,
      keepBottom: _stripTop(context),
    );
  }

  /// Сколько точек снизу экрана занимают лапа и проверочная лента эмоций
  /// над ней (на планшете — слева от лапы) с зазором: окна в комнате встают
  /// выше (заказчик 10.10: «ничего поверх лапы и ленты»; окно вещи — 06.12,
  /// U-25). Места — те же, что у самой ленты в [_RoomScene].
  double _stripTop(BuildContext context) {
    final bottom = TabletScale.isTablet(context)
        ? math.max(
            _RoomScene._stripBottomTablet,
            MediaQuery.viewPaddingOf(context).bottom + 4,
          )
        : _RoomScene._stripBottom + TabletScale.bottomLift(context);
    return bottom + EmotionTestStrip.height + 8;
  }

  /// Купание (заказчик 01.12, ТЗ `act_wash`): мишка в облачке пара
  /// переносится в ванну, трёт лапками капюшон и хихикает, встряхивает
  /// головой, снова пар — и на коврике отряхивается ([BathScene]). Когда
  /// отряхнулся — `controller.washBear` (гигиена, монеты и задание дня — по
  /// серверной механике `record_care('wash')`). До 01.12 здесь было честное
  /// «Чиним душ» (заказчик 20.09): цифра росла без самого купания.
  ///
  /// Новорождённого не купают (решение 01.12 по ТЗ аниматора: `act_wash` —
  /// со стадии 2): с 06.12 кнопки «Искупаться» у него нет (U-48), у него —
  /// смена подгузника ([_changeDiaper]). Девочка на стадиях 1–2 купается
  /// «ребёнком» (U-02). Стадия — та же, что у кнопок
  /// ([buttonStage]): с проверочной плиткой «Новорождённый» не купают и на
  /// аккаунте другой стадии. Малыш стадии 2 купается своей сценой с 12.12
  /// (заказчик: «Да, делай купание малыша»; `BathScene.babyLook`,
  /// [washReply]) — тот же учёт [BathTicket] и тот же `washBear`.
  void _wash() {
    if (_bath.busy || _diaper.busy || _potty.busy || _toilet.busy || _asleep) {
      return;
    }
    final state = widget.controller.state;
    switch (washReply(
      hero: _faceCue.heroOr(state.skin),
      server: state.stage,
      picked: _faceCue.stage.value,
    )) {
      case WashReply.notYet:
        _soon(context.l10n.bathWashSoon);
        return;
      case WashReply.bath:
        break;
    }
    // Пока купается, «живой мишка» молчит: его реакция (проголодался,
    // зевнул) пришла бы через тот же `faceCue` и оборвала бы «Смех».
    _life.muted = true;
    setState(_bath.start);
  }

  /// Учёт купания: номер для сцены, занята ли кнопка, засчитано ли.
  final BathTicket _bath = BathTicket();

  /// Мишка на коврике отряхнулся — купание кончилось: «Гигиена» растёт
  /// (открытый ряд колец плавно встаёт на новое значение, свёрнутый так и
  /// остаётся свёрнутым — решение 12.12).
  void _bathDone() {
    if (!_bath.busy) return;
    setState(_bath.finish);
    // сначала голос «живому мишке»: гигиена поднялась из низкой — он сам
    // улыбнётся (реакция «облегчение»)
    _life.muted = false;
    widget.controller.washBear();
  }

  /// Купание оборвали (ушли из ванной кольцом или «Комнатой» в лапе, мишка
  /// уснул): мишка уже успел сесть в ванну — засчитать один раз.
  void _cancelBath() {
    if (!_bath.busy) return;
    _life.muted = false;
    if (_bath.cancel()) widget.controller.washBear();
  }

  /// Сцену ванной сняли посреди купания каким-то ещё путём
  /// ([BathScene.onAbort]) — страховка: то же, что [_cancelBath]. Если уход
  /// уже учтён, ничего не делает.
  void _bathAborted() {
    if (!mounted) return;
    // сцену сняли посреди горшка — кнопка свободна (засчитано, если успел
    // «Смех»)
    if (_potty.busy) {
      _cancelPotty();
      setState(() {});
    }
    // …или посреди туалета — так же
    if (_toilet.busy) {
      _cancelToilet();
      setState(() {});
    }
    if (!_bath.busy) return;
    _cancelBath();
    setState(() {});
  }

  /// Бутылочка новорождённого (КП 5; заказчик 01.12: «бутылка с малышом
  /// тоже нужна… анимировать»): малыш за столом пьёт из бутылочки
  /// ([KitchenBaby]). «Еда» растёт, когда он допил и бутылочка пошла от
  /// рта ([_bottleAway]), — той же цепочкой, что после блюда: на телефоне
  /// сразу, на сервер — уход «покормить» ([GameState.feedWithBottle]),
  /// пузырь «+N» летит в кружок «Еда». Ушли с кухни, не дождавшись, — не
  /// допил, «Еда» не меняется (проверка 01.12: засчитанная при нажатии
  /// давала в игровой «Теперь я сытый» у недопившего).
  ///
  /// Кнопка видна только у новорождённого (стадия сервера или плитка), и с
  /// 05.12 это всегда малыш (`kBabyByStage`): подсказка «где посмотреть»
  /// нужна, только если флаг снова выключат — тогда на экране «ребёнок».
  /// С 12.12 так же и у девочки — её малышка пьёт из той же бутылочки
  /// своими лапками (заказчик: «Вариант №1»).
  void _bottle() {
    final state = widget.controller.state;
    final hero = _faceCue.heroOr(state.skin);
    final look = babyLook(
      hero: hero,
      server: state.stage,
      picked: _faceCue.stage.value,
    );
    if (look != BabyLook.newborn) {
      _soon(kBottleHintToast);
      return;
    }
    if (_bottleBusy) return;
    // Сытый — бутылочка не появляется, «Я сыт!» (только в приложении:
    // сервер бутылочку не проверяет, решение заказчика 12.12).
    if (widget.game.full) {
      _refuseFull();
      return;
    }
    _bottleBusy = true;
    // голову до конца кормления ведёт кухня — реакции «живого мишки» молчат
    _life.muted = true;
    setState(() => _bottles++);
  }

  /// Подгузник новорождённого (КП 5; заказчик 01.12: «подгузник — сразу
  /// следом за бутылочкой»): малыш сидит на коврике ванной, под облачком
  /// пара старый подгузник улетает, свежий слетает с полки, малыш
  /// улыбается ([BathBaby]). Гигиена — когда свежий лёг на место
  /// ([_diaperChanged]).
  ///
  /// Как у бутылочки: с 05.12 (`kBabyByStage`) у новорождённого на экране
  /// всегда малыш (с 12.12 и у девочки), подсказка «где посмотреть» —
  /// только если флаг снова выключат.
  void _changeDiaper() {
    if (_asleep || _bath.busy || _potty.busy || _toilet.busy) return;
    final state = widget.controller.state;
    final hero = _faceCue.heroOr(state.skin);
    final look = babyLook(
      hero: hero,
      server: state.stage,
      picked: _faceCue.stage.value,
    );
    if (look != BabyLook.newborn) {
      _soon(kDiaperHintToast);
      return;
    }
    if (!_diaper.start()) return;
    // голову до конца смены ведёт ванная — реакции «живого мишки» молчат:
    // «полегчало» от выросшей гигиены пришло бы второй улыбкой
    _life.muted = true;
    setState(() {});
  }

  /// Учёт смены подгузника: номер для сцены, занята ли кнопка, засчитана
  /// ли смена.
  final DiaperTicket _diaper = DiaperTicket();

  /// Свежий подгузник на месте — гигиена, ровно один раз: тот же уход, что
  /// «Искупаться» (`controller.washBear` → `record_care('wash')`: гигиена,
  /// монеты ухода и задание дня — по серверной механике, в том же
  /// потолке). Уходит на сервер и под проверочной плиткой на аккаунте
  /// другой стадии — как купание «ребёнка» (⚠ ждёт согласования,
  /// `docs/baby-stage.md`). Свёрнутый ряд колец
  /// сам не раскрывается (решение 12.12).
  void _diaperChanged() {
    if (!_diaper.credit()) return;
    setState(() {});
    widget.controller.washBear();
  }

  /// Малыш доулыбался — кнопка свободна, «живой мишка» снова слышен.
  void _diaperDone() {
    if (!_diaper.busy) return;
    setState(_diaper.end);
    _life.muted = false;
  }

  /// Смену оборвали (ушли из ванной кольцом или «Комнатой» в лапе, малыш
  /// уснул). Засчитывать нечего: до зачёта смены не было, после — уже
  /// засчитана.
  void _cancelDiaper() {
    if (!_diaper.cancel()) return;
    _life.muted = false;
  }

  // --- «Поиграть» (КП 4.3, 6.4; заказчик 12.12) -------------------------------

  /// «Поиграть» — кнопка в игровой или облачко «Поиграем?»: игрушка у ковра
  /// подпрыгивает, мишка — №3 «Удивление» → №31 реакция своего характера →
  /// №2 «Смех» с двумя подскоками; малыш стадии 2 — «Удивление» → «Смех».
  /// Игрушка — ближняя к мишке, справа; её нет — слева; нет обеих — играет
  /// без игрушки (решения заказчика 12.12, [playToySlot]). Новорождённому
  /// игры нет (ТЗ аниматора: `act_play` — со стадии 2), кнопки у него нет.
  void _startPlay() {
    if (!mounted || _play.busy) return;
    if (_room != RoomKind.nursery) {
      _playPending = true;
      return;
    }
    _playPending = false;
    if (_asleep || _furnishing || _growth.busy || _lessonOpen) return;
    final state = widget.controller.state;
    final look = playLookOf(
      hero: _faceCue.heroOr(state.skin),
      server: state.stage,
      picked: _faceCue.stage.value,
    );
    if (look == null) return;
    // Сцена ведёт мишку сама: реакции «живого мишки» и ждущие сигналы её
    // не перебивают (как купание).
    _life.muted = true;
    _accents.drop();
    _play.start(
      look: look,
      toySlot: playToySlot(widget.game),
      reduced: _reduceMotion,
      onCredit: widget.controller.playWithBear,
      onEnd: _playEnded,
    );
  }

  /// Игра кончилась (доиграл или сняли): «живой мишка» снова слышен.
  /// Засчитано — `playWithBear` (сервер `record_care('play')`: «Игра» +30,
  /// «Гигиена» −10, монеты +5, задание дня), облачко «Это было весело!» /
  /// «Ещё разок, ещё!».
  void _playEnded() {
    _life.muted = false;
    if (!mounted) return;
    setState(() {});
    _maybePlayGrowth();
  }

  /// Снять игру (ушли из игровой, «Обставить», магазин, урок, рост, уснул).
  void _cancelPlay() {
    _playPending = false;
    _play.abort();
  }

  /// Сцену малыша в ванной сняли посреди смены каким-то ещё путём
  /// ([BathBaby.onDiaperAbort]: сменился вид, герой) — то же, что
  /// [_cancelDiaper]. Если уход уже учтён, ничего не делает.
  void _diaperAborted() {
    if (!mounted || !_diaper.busy) return;
    _cancelDiaper();
    setState(() {});
  }

  // --- «Горшок» малышу стадии 2 (п. 26, заказчик 16.12) ---------------------

  /// «Горшок» (заказчик 16.12: «горшок анимированно появлялся и на нём
  /// сидели мишки при нажатии на кнопку, как „Искупать“»; раскадровка
  /// `docs/plan-2026-12-12/26-1-potty-mock.jpg`): горшок вырастает из
  /// коврика с отскоком и поднимает малыша, «Прислушался», искорки и
  /// «Смех», горшок уходит в пол ([BathScene.potty], [BathPotty]). Только
  /// малыш стадии 2 (новорождённому — «Подгузник»). Сверх ТЗ — решение
  /// заказчика (пожелания Ирины, №4).
  void _usePotty() {
    if (_asleep || _bath.busy || _diaper.busy || _potty.busy || _toilet.busy) {
      return;
    }
    final state = widget.controller.state;
    final look = babyLook(
      hero: _faceCue.heroOr(state.skin),
      server: state.stage,
      picked: _faceCue.stage.value,
    );
    if (look != BabyLook.sitting) return;
    if (!_potty.start()) return;
    // голову до конца сценки ведёт ванная — «живой мишка» молчит
    _life.muted = true;
    setState(() {});
  }

  /// Учёт горшка — тот же, что у подгузника: номер для сцены, занята ли
  /// кнопка, засчитано ли.
  final DiaperTicket _potty = DiaperTicket();

  /// «Смех» на горшке — гигиена, ровно один раз: тот же уход, что подгузник
  /// и «Искупаться» (`controller.washBear` → `record_care('wash')`; решение
  /// заказчика 16.12: «Гигиена, как подгузник»).
  void _pottyCredit() {
    if (!_potty.credit()) return;
    setState(() {});
    widget.controller.washBear();
  }

  /// Горшок ушёл в пол — кнопка свободна, «живой мишка» снова слышен.
  void _pottyDone() {
    if (!_potty.busy) return;
    setState(_potty.end);
    _life.muted = false;
  }

  /// Сценку оборвали (ушли из ванной, уснул, сцену сняли).
  void _cancelPotty() {
    if (!_potty.cancel()) return;
    _life.muted = false;
  }

  // --- «В туалет» «ребёнку» стадий 3–5 (п. 29, 34, заказчик 16.12) ---------

  /// «В туалет» (вариант «облачко», макет `29-4-toilet-cloud.jpg`: «Да,
  /// делай»): мишка тает на своём месте, у прежнего унитаза облачко пара,
  /// в нём он сидит (картинка из листа, голова наклоняется), облачко
  /// закрывает его от пояса вниз вместе с крышкой; облачко пыхает — он
  /// снова стоит на месте ([BathScene.toilet], [BathToilet]). Только у
  /// кого кнопка есть ([bathButtons]: мальчик и девочка, стадии 3–5). Сверх
  /// ТЗ — решение заказчика, как горшок.
  void _useToilet() {
    if (_asleep || _bath.busy || _diaper.busy || _potty.busy || _toilet.busy) {
      return;
    }
    final state = widget.controller.state;
    final hero = _faceCue.heroOr(state.skin);
    final stage = buttonStage(
      hero: hero,
      server: state.stage,
      picked: _faceCue.stage.value,
    );
    if (!bathButtons(stage, hero: hero).contains(BathButton.toilet)) return;
    if (!_toilet.start()) return;
    _life.muted = true;
    setState(() {});
  }

  /// Учёт туалета — как у горшка.
  final DiaperTicket _toilet = DiaperTicket();

  /// Посидел — гигиена, ровно один раз: тот же уход, что горшок
  /// (`controller.washBear`; решение заказчика 16.12: «как у горшка»).
  void _toiletCredit() {
    if (!_toilet.credit()) return;
    setState(() {});
    widget.controller.washBear();
  }

  /// Снова стоит на месте — кнопка свободна, «живой мишка» снова слышен.
  void _toiletDone() {
    if (!_toilet.busy) return;
    setState(_toilet.end);
    _life.muted = false;
  }

  /// Сценку оборвали (ушли из ванной, уснул, сцену сняли).
  void _cancelToilet() {
    if (!_toilet.cancel()) return;
    _life.muted = false;
  }

  /// Сколько раз дали бутылочку и идёт ли кормление (до конца реакции).
  int _bottles = 0;
  bool _bottleBusy = false;

  /// Малыш допил, бутылочка пошла от рта — «Еда» засчитана, пузырь «+N»
  /// из места у рта малыша летит в её кружок; монеты за уход приходят
  /// только с сервера.
  ///
  /// На сервер бутылочка уходит только настоящему новорождённому. Если
  /// новорождённого показывает проверочная плитка на аккаунте другой
  /// стадии — кормление только на телефоне: плитка на сервер не уходит
  /// (⚠ решение за заказчиком, `docs/baby-stage.md`).
  void _bottleAway() {
    if (!_bottleBusy) return;
    _holdStats();
    widget.game.feedWithBottle(
      toServer: widget.controller.state.stage == BearStage.newborn,
    );
    final tablet = TabletScale.isTablet(context);
    _fx.launch(
      FeedLaunch(
        origin: (size) {
          final frame = RoomFrame.of(size, RoomKind.kitchen, tablet: tablet);
          return frame.rect.topLeft + KitchenBaby.mouthSpot(frame.rect.size);
        },
        gain: GameState.bottleFood.round(),
        coins: 0,
      ),
    );
  }

  /// Кормление кончилось: малыш доиграл реакцию — или ушёл со сцены
  /// посреди кормления (сменили комнату, открыли обустройство с кухни:
  /// [KitchenBaby] сам сообщает об этом, когда его убирают).
  void _bottleDone() {
    if (!_bottleBusy) return;
    _bottleBusy = false;
    _life.muted = false;
  }

  /// Ушли с кухни посреди кормления. Не допил — «Еда» не засчитана, и
  /// держать на экране нечего; допил — пузырь уже летит и сам донесёт
  /// числа.
  void _dropBottle() => _bottleDone();

  /// Сообщение «этого ещё нет». Нарочно одинаковое для всех недоделок:
  /// тестировщик по нему сразу понимает, что нажатие обработано, а работы
  /// ещё идут.
  void _soon(String text, {String? actionLabel, VoidCallback? onAction}) =>
      showTopToast(
        context,
        text,
        actionLabel: actionLabel,
        onAction: onAction,
        // С кнопкой — дольше: чтобы успеть нажать.
        duration: onAction == null
            ? TopToasts.defaultDuration
            : const Duration(seconds: 5),
      );

  /// Последнее кормление: по нему мишка на кухне ест и радуется.
  KitchenMeal? _meal;
  int _meals = 0;

  /// Стоят ли готовые блюда на столе (дуга, заказчик 24.09).
  bool _dishesShown = false;

  /// Любимое блюдо, которое мишка сейчас просит: о нём подсказка над
  /// кнопками, у него сердечко на табло.
  String? _craving;
  final math.Random _random = math.Random();

  /// Съеденные блюда: их нет на столе до следующего голода (заказчик
  /// 24.09). Пока список поднимается с телефона — пустой.
  EatenDishes _eaten = EatenDishes(returnAfter: null);

  /// Проверка «не проголодался ли мишка» — раз в полминуты: блюда
  /// возвращаются на стол без перезахода на кухню.
  Timer? _hungerTimer;

  /// Блюда на столе — каталог без съеденных, в том же порядке.
  List<Dish> _table = FoodCatalog.dishes;

  /// Какое блюдо перед мишкой. При входе на кухню — паста.
  final DishArc _dishArc = DishArc(
    count: FoodCatalog.dishes.length,
    initial: FoodCatalog.dishes.indexWhere((d) => d.id == 'pasta'),
  );

  /// Рецепты на столе — та же дуга, что у готовых блюд (готовка на кухне,
  /// вариант A, заказчик 24.09). Перед мишкой сначала сэндвич, как в
  /// утверждённом макете.
  bool _recipesShown = false;
  final DishArc _recipeArc = DishArc(
    count: FoodCatalog.recipes.length,
    initial: FoodCatalog.recipes.indexWhere((r) => r.id == 'sandwich'),
  );

  /// Что сейчас готовится. Пока готовится — стол пустой, продукты под
  /// столом. Номер — чтобы новая готовка начиналась с чистого листа.
  Recipe? _cooking;
  int _cookRun = 0;

  /// Сколько раз мишка мотал головой: положили не тот продукт — или сытый
  /// отказался от еды («Я сыт!», [_refuseFull]).
  int _refusals = 0;

  /// «Я сыт!» (КП 6.4; макет 12.12, вариант А): сколько раз сытый мишка
  /// отказался — по счётчику облачко на кухне печатает реплику заново;
  /// [_fullCook] — отказ рецепту (своя реплика: «Давайте попозже?»).
  int _fullRefusals = 0;
  bool _fullCook = false;

  /// Приготовленное, которое сервер не засчитал, потому что мишка сыт
  /// (`TT409`, телефон не знал порога): мишка его не ест, пузыря с наградой
  /// нет.
  bool _cookRefused = false;

  /// Пузырь сытости (заказчик 24.09): съеденное летит пузырьком с «+N» в
  /// кружок «Еда», монеты делают «у-у» в момент удара. Заменил строку
  /// «Пирог · еда +40, −15 монет» внизу экрана.
  final FeedFx _fx = FeedFx();

  /// Открыт ли ряд колец ухода — выбор человека (заказчик 12.12, список по
  /// TestFlight, п. 9): при запуске открыт, сворачивает и раскрывает его
  /// только нажатие на кнопку. Живёт здесь, а не в панели: выбор держится
  /// при смене комнат и после обустройства (там панели нет) до перезапуска.
  final ValueNotifier<bool> _careShown = ValueNotifier(true);

  /// Готовка засчитана, а пузырь ещё не вылетел: мишка ест.
  Recipe? _cookPending;

  /// Где на экране тарелка перед мишкой — оттуда рождается пузырь.
  Offset Function(Size) _plateSpot(String plateId) {
    final tablet = TabletScale.isTablet(context);
    return (size) => _plateAt(plateId, size, tablet);
  }

  static Offset _plateAt(String plateId, Size size, bool tablet) {
    final frame = RoomFrame.of(size, RoomKind.kitchen, tablet: tablet).rect;
    final plate = DishArcGeometry.plate(
      plateId,
      0,
      frame.size,
    ).shift(frame.topLeft);
    return Offset(plate.center.dx, plate.bottom - plate.width * 0.3);
  }

  /// Запомнить числа до еды: на экране они сменятся, когда пузырь ударит.
  void _holdStats() => _fx.hold(
    food: widget.controller.stats.food,
    coins: widget.game.profile.coins,
  );

  /// Готовку бросили после того, как блюдо засчитали: пузыря не будет,
  /// числа просто добегают до настоящих.
  void _dropCookPending() {
    if (_cookPending == null) return;
    _cookPending = null;
    _fx.settle();
  }

  @override
  void initState() {
    super.initState();
    _cover = GlassCover(vsync: this);
    _closeGap =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 650),
        )..addListener(
          () =>
              _dishArc.gap = 1 - Curves.easeOutCubic.transform(_closeGap.value),
        );
    _eaten.addListener(_onEatenChanged);
    EatenDishes.open().then((eaten) {
      if (!mounted) {
        eaten.dispose();
        return;
      }
      _eaten
        ..removeListener(_onEatenChanged)
        ..dispose();
      _eaten = eaten..addListener(_onEatenChanged);
      _refreshEaten();
      _onEatenChanged();
    });
    _hungerTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshEaten(),
    );
    widget.game.addListener(_onGame);
    _bearScreen = _BearScreen(widget.controller);
    _life
      ..addListener(_onLife)
      ..asleep = widget.game.asleep
      ..present = _bearShownIn(_room)
      ..inBed = _room == RoomKind.bedroom
      ..inKitchen = _room == RoomKind.kitchen;
    _lifeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _life.tick();
      // кончилась сцена, закрылось окно — ждущий сигнал не пропустит минуту
      _accents.poke();
      _checkAge();
    });
    // «Обрадуйся» и «удивись» — видимому мишке (КП 4.8, заказчик 12.12).
    widget.controller.attachRig(_accentSink);
    // Долго не заходил — мишка гостил у бабушки (миграция 0016): одна
    // тёплая строка при входе вместо молчаливо подросших шкал.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(() async {
        try {
          // Код и праздник пригласившего — запрос уходит сразу: пока
          // проявляется комната и идут рождение и имя, он успевает
          // вернуться, а окна ждут его не дольше 3 с (launch_wait.dart).
          if (!_inviterChecked) _launchReferral.start();
          // Первый запуск (рождение и имя) — сначала он.
          await _afterOnboarding();
          if (!mounted) return;
          // Сначала праздник пригласившего (друг пришёл по коду), потом
          // окно «Сегодня» — не друг поверх друга.
          await _maybeInviterReward();
          if (mounted) await _maybeShowDaily();
          if (mounted) await _maybeRedeemLink();
          // Мишке исполнился день — «Напоминать о малыше?» (КП 13.1).
          if (mounted) await maybeAskNotifications(context, widget.game);
          // «Гостил у бабушки» — последним, когда окна закрыты: строка не
          // должна прятаться под «Сегодня» или «Родился малыш!».
          if (mounted) _maybeWelcomeBack();
        } finally {
          // Окна запуска закрыты: кольца начинают отсчёт, мишка здоровается.
          // Сервер цепочку не держит: каждый его ответ ждём не дольше
          // [launchNetWait] (проверка 06.12 по U-12 — зависший my_referral
          // держал ряд колец раскрытым, мишку молчащим, а «Сегодня»
          // закрытым без единого окна на экране).
          if (mounted) setState(() => _launching = false);
        }
        // Мишка подрос, пока приложение было закрыто, — анимация роста при
        // входе (только со включённой сценой, `kGrowthSceneShown`).
        if (mounted) await _checkGrowthSeen();
      }());
    });
  }

  void _maybeWelcomeBack() {
    if (!widget.game.welcomeBack) return;
    widget.game.welcomeBack = false;
    final l10n = context.l10n;
    final name = widget.game.profile.name;
    // У девочки — «гостила», «соскучилась» (U-14).
    final text = girlVerb(_faceCue.heroOr(widget.controller.state.skin), name)
        ? l10n.welcomeBackGrandmaGirl
        : l10n.welcomeBackGrandma;
    _soon(text(petDisplayName(l10n, name)));
  }

  /// Сон пришёл с сервера (уложили на другом устройстве, выспался сам,
  /// разбудила еда) — спальня перерисовывается. Мишка подрос на сервере —
  /// праздник одной строкой (КП 5.6).
  void _onLife() {
    if (mounted) setState(() {});
  }

  /// Наступил новый день возраста — шапка показывает его в ту же секунду.
  /// Раньше её обновляло убывание показателей: оно перестраивало весь экран
  /// каждую секунду ([_BearScreen]).
  void _checkAge() {
    final shown = _shownAge;
    if (!mounted || shown == null) return;
    final age = widget.calendar.ageAt(widget.game.profile.birthAt);
    if (age != shown) setState(() {});
  }

  void _onGame() {
    final wasAsleep = _life.asleep;
    _life.asleep = widget.game.asleep;
    if (!mounted) return;
    // Уложили — в спальне идёт отсчёт до сна; проснулся (разбудили, выспался
    // сам, разбудила еда) — пробуждение. На время этих сцен свайп ждёт.
    if (widget.game.asleep != wasAsleep) {
      if (widget.game.asleep) {
        if (_room == RoomKind.bedroom) {
          _startSleepScene(BedroomScene.fallAsleep);
        }
      } else {
        _startSleepScene(_wakeScene);
      }
    }
    final refused = widget.game.fullRefused;
    if (refused != null) {
      widget.game.fullRefused = null;
      _serverRefusedFull(refused);
    }
    // Уснул посреди купания или смены подгузника (сон пришёл с сервера) —
    // сцены ванной нет.
    if (widget.game.asleep) {
      _cancelBath();
      _cancelDiaper();
      _cancelPotty();
      _cancelToilet();
      _cancelPlay();
      _growth.abort();
    }
    setState(() {});
    final stage = widget.game.stageUp;
    if (stage != null) {
      final from = widget.game.stageUpFrom ?? _stageBefore(stage);
      widget.game
        ..stageUp = null
        ..stageUpFrom = null;
      // Сцена роста у игроков включена с 11.12 (`kGrowthSceneShown`); если
      // её выключить — как было: одна строка сверху.
      _growth.stageUp(
        from,
        stage,
        toast: () {
          final l10n = context.l10n;
          final name = widget.game.profile.name;
          final hero = _faceCue.heroOr(widget.controller.state.skin);
          // У девочки — «подросла!» и стадия в женском роде (U-14).
          final celebrate = girlVerb(hero, name)
              ? l10n.stageUpCelebrateGirl
              : l10n.stageUpCelebrate;
          _soon(
            celebrate(
              petDisplayName(l10n, name),
              stageTitle(l10n, stage, girl: hero == BearSkin.girl),
            ),
            // Сверх ТЗ (заказчик 25.09): «подрос!» — карточкой в соцсети.
            actionLabel: l10n.shareAction,
            onAction: () => showShareCard(
              context,
              game: widget.game,
              stage: stage,
              grown: true,
            ),
          );
        },
      );
    }
    _maybePlayGrowth();
    _toastBonuses();
    // Запуск был из кеша, а «гостил у бабушки» пришло с поздним ответом
    // сервера (план 12.12). Окна запуска ещё идут — строка дождётся их
    // конца там же, где обычно ([_maybeWelcomeBack] последним).
    if (!_launching && widget.game.welcomeBack) _maybeWelcomeBack();
  }

  /// Монеты-бонус пришли с сервера — короткой плашкой сверху, откуда они:
  /// «Задание дня выполнено +10», «Завтрак вовремя +5» (заказчик 06.12,
  /// U-57). Несколько — по очереди ([TopToasts]).
  void _toastBonuses() {
    final bonuses = widget.game.takeBonuses();
    if (bonuses.isEmpty) return;
    final l10n = context.l10n;
    for (final bonus in bonuses) {
      showTopToast(
        context,
        coinBonusText(l10n, bonus),
        icon: Icons.monetization_on_rounded,
      );
    }
  }

  /// Стадия на ступень раньше (сервер не сказал, откуда подрос).
  static BearStage _stageBefore(BearStage stage) {
    final i = BearStage.values.indexOf(stage);
    return i > 0 ? BearStage.values[i - 1] : stage;
  }

  // --- Анимация роста (макет, ТЗ 5.6) ---------------------------------------

  /// В телефоне включено «уменьшить движение».
  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Сцена может идти: игровая, мишка не спит, не обустройство, поверх
  /// главного экрана ничего не открыто.
  bool get _growthStageReady =>
      _room == RoomKind.nursery &&
      !_asleep &&
      !_furnishing &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  /// Плитка «Подрос»: следующий переход по кругу у героя на экране, на
  /// сервер ничего не уходит. Идёт сцена — тап её пропускает (это делает
  /// лента, [GrowthDirector.tap]).
  void _growTest() {
    if (!_growthStageReady) return;
    // Вид на экране сейчас (как его считает комната) и вид «откуда»
    // следующего перехода: «ребёнок» и малыш — в начале сцены они сменятся
    // затуханием, и реакция подождёт его конца (не достанется гаснущему
    // мишке). Новорождённый и малыш — один экземпляр (сидят одинаково):
    // меняется только настроение головы, ждать нечего.
    final state = widget.controller.state;
    final hero = _faceCue.heroOr(state.skin);
    final shown = _growth.lookStage;
    final now = babyLook(
      hero: hero,
      server: shown != null && !_growth.test ? shown : state.stage,
      picked: shown != null && _growth.test ? shown : _faceCue.stage.value,
    );
    final from = babyLook(
      hero: hero,
      server: state.stage,
      picked: _growth.nextTest.from,
    );
    _growth.playTest(
      reduced: _reduceMotion,
      swapsLook: now.isBaby != from.isBaby,
    );
  }

  /// Настоящий рост ждёт своей минуты: мишка в игровой и не спит.
  /// ⚠ ждёт согласования (вопрос 10 плана 05.12): играть всегда в игровой
  /// или в той комнате, где мишка; спящего — ждать, пока проснётся.
  void _maybePlayGrowth() {
    if (!_growth.hasPending || _growth.busy || !mounted) return;
    if (!_growthStageReady) return;
    _growth.playPending(reduced: _reduceMotion);
  }

  /// Какую стадию телефон показал сценой в прошлый раз: мишка подрос, пока
  /// приложение было закрыто, — сцена при входе. Первый раз — просто
  /// запомнить нынешнюю. Только со включённой сценой.
  Future<void> _checkGrowthSeen() async {
    if (!_growth.sceneShown) return;
    final birth = widget.game.profile.birthAt;
    final seen = await GrowthSeen.read(birth);
    if (!mounted) return;
    final now = widget.controller.state.stage;
    if (seen == null) {
      await GrowthSeen.write(birth, now);
      return;
    }
    if (seen.riveValue < now.riveValue) {
      _growth.stageUp(seen, now, toast: () {});
      _maybePlayGrowth();
    }
  }

  /// Вид на экране после стадии [stage] в этом прогоне: в проверочном —
  /// как плитка стадии (малыш виден и без `kBabyByStage`), в настоящем —
  /// по стадии сервера.
  BabyLook _growthLook(BearStage stage) {
    final hero = _faceCue.heroOr(widget.controller.state.skin);
    return _growth.test
        ? babyLook(
            hero: hero,
            server: widget.controller.state.stage,
            picked: stage,
          )
        : babyLook(hero: hero, server: stage, picked: _faceCue.stage.value);
  }

  /// Девочка и малыш радуются «Радостью» с двумя подскоками; мальчик-
  /// «ребёнок» — «Восторгом» и «Ура» лапками. Пока сверх КП скрыто
  /// ([kOverKpShown]) — все №2 «Смехом», «Ура» лапками нет; подскоки
  /// девочки и малыша остаются.
  bool _growthHops(GrowthStep step) {
    final hero = _faceCue.heroOr(widget.controller.state.skin);
    return hero == BearSkin.girl || _growthLook(step.to).isBaby;
  }

  void _onGrowthEvent(GrowthEvent event, GrowthStep step) {
    switch (event) {
      case GrowthEvent.begin:
        // началась сцена роста — игра снимается (уже смеялся — засчитана)
        _cancelPlay();
        // своё «живой мишка» не показывает — сцена ведёт мишку сама; у неё
        // свои «Удивление» и радость — ждущий сигнал снимается
        _life.muted = true;
        _lessonJoy.drop();
        _accents.drop();
      case GrowthEvent.react:
        // «Удивление» у всех, и у новорождённого: он сидит, как малыш, и на
        // вспышке остаётся тем же экземпляром рига — «Зевок» (3,6 с) не
        // уместился бы в переход (3 с) и задержал бы радость; сцена знает
        // длину клипа и поверх него новый не начнёт
        _faceCue.show(BearFace.surprised);
        _growth.faceStarted(GrowthDirector.surpriseLength);
      case GrowthEvent.look:
        // «ребёнок» ↔ малыш — на экране новый экземпляр рига, без клипа;
        // новорождённый → малыш — тот же риг, клип идёт дальше
        if (_growthLook(step.from).isBaby != _growthLook(step.to).isBaby) {
          _growth.faceCleared();
        }
      case GrowthEvent.joy:
        if (!kOverKpShown) {
          // «Радость», «Восторг» и «Ура» лапками — сверх КП (заказчик 11.12,
          // `docs/over-kp.md`): радость по КП — №2 «Смех», без лапок
          _faceCue.show(BearFace.laugh);
        } else if (_growthHops(step)) {
          _faceCue.show(BearFace.joy);
        } else {
          _faceCue.show(BearFace.delight);
          _cheer();
        }
        _growth.faceStarted(GrowthDirector.joyLength);
      case GrowthEvent.phrase:
        widget.controller.say(BearPhraseContext.stageUp);
      case GrowthEvent.card || GrowthEvent.skipped:
        break;
      case GrowthEvent.finished:
        _life.muted = false;
        final last = _growth.steps.last.to;
        if (_growth.test) {
          // проверка: новый вид остаётся, как после плитки стадии
          _faceCue.stage.value = last;
        } else {
          unawaited(GrowthSeen.write(widget.game.profile.birthAt, last));
        }
    }
  }

  /// «Ура» лапками: клип рук целиком (с покоя до покоя, 2,95 с) — слой рук
  /// включается и снимается в покое, без скачка.
  void _cheer() {
    _growthArmsTimer?.cancel();
    setState(
      () => _growthArms = BearArmPose(
        'paw_cheer_both',
        at: 0,
        to: 2.95,
        serial: ++_growthArmsSerial,
      ),
    );
    _growthArmsTimer = Timer(const Duration(milliseconds: 3100), () {
      if (mounted) setState(() => _growthArms = null);
    });
  }

  /// Пришли по ссылке приглашения (`?ref=КОД`, веб-версия): код друга
  /// вводится сам, один раз за запуск. Отказы молча — код можно ввести и
  /// в профиле.
  static bool _linkTried = false;

  Future<void> _maybeRedeemLink() async {
    if (_linkTried || !kIsWeb) return;
    _linkTried = true;
    final code = Uri.base.queryParameters['ref']?.trim() ?? '';
    if (code.isEmpty) return;
    final info = await _launchReferral.info;
    if (info == null || !info.canRedeem || info.code == code.toUpperCase()) {
      return;
    }
    // Не дольше 3 с: дойдёт позже — монеты начислит сервер, праздника в
    // этот запуск не будет.
    final result = await withinLaunchWait(widget.game.redeemReferral(code));
    if (mounted && result == RedeemResult.ok) {
      await showCoinReward(
        context,
        amount: info.coins,
        total: widget.game.coins,
        title: context.l10n.rewardFromFriend,
      );
    }
  }

  /// Ждёт, пока закончится первый запуск: окна не должны открываться
  /// поверх «Родился малыш!» и выбора имени.
  Future<void> _afterOnboarding() async {
    final flag = widget.game.onboarding;
    if (!flag.value) return;
    final done = Completer<void>();
    void listener() {
      if (!flag.value && !done.isCompleted) done.complete();
    }

    flag.addListener(listener);
    await done.future;
    flag.removeListener(listener);
  }

  /// По коду пригласившего пришёл друг (заказчик 26.09): при входе —
  /// праздник монет, а не тихая прибавка в кошельке. Что уже показано,
  /// помнит телефон; сервер отдаёт, сколько всего принесли приглашения.
  static bool _inviterChecked = false;

  /// Мой код для окон запуска: запрос уходит заранее, ждут его не дольше
  /// [launchNetWait].
  late final LaunchReferral _launchReferral = LaunchReferral(
    widget.game.referral,
  );

  Future<void> _maybeInviterReward() async {
    if (_inviterChecked) return;
    _inviterChecked = true;
    final info = await _launchReferral.info;
    if (info == null) {
      // Нет связи или сервер не успел — праздник при следующем входе:
      // что показано, телефон запоминает только ниже, по ответу.
      _inviterChecked = false;
      return;
    }
    if (!mounted) return;
    int? seen;
    final key = 'referral_earned_seen_${info.code}';
    try {
      final prefs = await SharedPreferences.getInstance();
      seen = prefs.getInt(key);
      await prefs.setInt(key, info.earned);
    } on Object {
      return;
    }
    final gained = info.earned - (seen ?? 0);
    if (gained <= 0 || !mounted) return;
    await showCoinReward(
      context,
      amount: gained,
      total: widget.game.coins,
      title: context.l10n.rewardInviter,
    );
  }

  /// Подарок дня не забран — окно «Сегодня» открывается само, один раз за
  /// запуск (миграция 0017). В первый вход — нет (заказчик 06.12, решение
  /// 3: только рождение и имя; подарок первого дня ждёт в профиле →
  /// «Сегодня»), со следующего входа — как всегда.
  static bool _dailyShown = false;

  Future<void> _maybeShowDaily() async {
    if (widget.game.firstEntry) return;
    if (_dailyShown || !widget.game.daily.giftAvailable) return;
    _dailyShown = true;
    await showDailySheet(context, widget.game);
  }

  @override
  void dispose() {
    _roomReadyFallback?.cancel();
    widget.game.removeListener(_onGame);
    _bearScreen.dispose();
    _careShown.dispose();
    _gapTimer?.cancel();
    _eatingTimer?.cancel();
    _sleepSceneTimer?.cancel();
    _closeGap.dispose();
    _cover.dispose();
    _hungerTimer?.cancel();
    _lifeTimer?.cancel();
    widget.controller.detachRig();
    _accents.dispose();
    _life
      ..removeListener(_onLife)
      ..dispose();
    _eaten
      ..removeListener(_onEatenChanged)
      ..dispose();
    _dishArc.dispose();
    _recipeArc.dispose();
    _fx.dispose();
    _growthArmsTimer?.cancel();
    _growth
      ..onEvent = null
      ..dispose();
    _play.dispose();
    _faceCue.dispose();
    _roomSwap.dispose();
    _lessonSheet.dispose();
    _lessonJoy.dispose();
    _lessonStill.dispose();
    super.dispose();
  }

  void _refreshEaten() => _eaten.refresh(food: widget.controller.stats.food);

  /// Состав стола поменялся: перед мишкой остаётся то же блюдо, а если его
  /// съели — следующее за ним.
  void _onEatenChanged() {
    final before = _table;
    final after = [
      for (final dish in FoodCatalog.dishes)
        if (!_eaten.isEaten(dish.id)) dish,
    ];
    if (after.length == before.length) return;
    var current = 0;
    if (before.isNotEmpty && after.isNotEmpty) {
      final at = _dishArc.current.clamp(0, before.length - 1);
      for (var k = 0; k < before.length; k++) {
        final index = after.indexOf(before[(at + k) % before.length]);
        if (index >= 0) {
          current = index;
          break;
        }
      }
    }
    // Съели блюдо перед мишкой — на его месте пусто, и блюда справа
    // плавно съезжают туда (заказчик 24.09: «происходит сдвиг блюд»).
    final eatenCenter =
        after.length < before.length &&
        before.isNotEmpty &&
        _eaten.isEaten(before[_dishArc.current.clamp(0, before.length - 1)].id);
    setState(() {
      _table = after;
      _dishArc.reset(count: after.length, current: current);
    });
    if (eatenCenter && _dishesShown && after.isNotEmpty) {
      _dishArc.gap = 1;
      _holdGap();
    }
  }

  /// Съели блюдо перед мишкой — его место пустует, пока мишка ест: следующее
  /// блюдо въезжает, когда он доел (тест 06.12, U-55: раньше въезжало через
  /// 0,4 с, и мишка жевал уже перед ним). «Доел» приходит от мишки
  /// ([KitchenBear.onAte]); коснулись стола раньше — следующее въезжает
  /// сразу ([DishCarousel.onGapTouch]); не пришло ничего (мишка не
  /// доиграл) — через [_gapHoldMax].
  bool _gapHeld = false;
  Timer? _gapTimer;
  static const Duration _gapHoldMax = Duration(seconds: 12);

  void _holdGap() {
    _gapHeld = true;
    _gapTimer?.cancel();
    _gapTimer = Timer(_gapHoldMax, _releaseGap);
  }

  /// Подать следующее блюдо на место съеденного — плавно, за 650 мс.
  void _releaseGap() {
    _gapTimer?.cancel();
    _gapTimer = null;
    if (!_gapHeld || !mounted) return;
    _gapHeld = false;
    _closeGap.forward(from: 0);
  }

  /// Сдвиг блюд на место съеденного — плавно, с торможением, в тон
  /// доводке после свайпа. Создаётся сразу в initState.
  late final AnimationController _closeGap;

  /// Вход на кухню — перед мишкой паста (или первое, что осталось).
  ///
  /// Кухня из админки (17.12): пришла с сервера — встаёт здесь, при смене
  /// комнаты, а не под рукой на открытой кухне; стол и рецепты
  /// пересчитываются, картинки из сети подгружаются заранее.
  void _resetArc() {
    FoodCatalog.open = _room == RoomKind.kitchen;
    if (_room == RoomKind.kitchen) {
      FoodCatalog.adoptPending();
      _table = [
        for (final dish in FoodCatalog.dishes)
          if (!_eaten.isEaten(dish.id)) dish,
      ];
      final sandwich = FoodCatalog.recipes.indexWhere((r) => r.id == 'sandwich');
      _recipeArc.reset(
        count: FoodCatalog.recipes.length,
        current: sandwich < 0 ? 0 : sandwich,
      );
      _precacheKitchen();
    }
    final pasta = _table.indexWhere((d) => d.id == 'pasta');
    _dishArc.reset(count: _table.length, current: pasta < 0 ? 0 : pasta);
  }

  /// Картинки блюд и продуктов из админки — до того, как их подадут на стол.
  void _precacheKitchen() {
    final paths = {
      for (final d in FoodCatalog.dishes) d.image,
      for (final r in FoodCatalog.recipes) ...[
        r.image,
        for (final i in r.allChoices) i.image,
      ],
    };
    for (final path in paths) {
      if (!isNetworkImage(path)) continue;
      unawaited(
        precacheImage(FoodImage.provider(path), context, onError: (_, _) {}),
      );
    }
  }

  void _toggleDishes() {
    if (!_dishesShown) {
      _refreshEaten();
      if (_table.isEmpty) {
        _soon(context.l10n.dishesAllEaten);
        return;
      }
    }
    setState(() {
      _dishesShown = !_dishesShown;
      // На столе что-то одно: готовые блюда или готовка.
      if (_dishesShown) {
        // Стол убирали, пока место съеденного пустовало, — теперь блюда
        // стоят сомкнуто.
        if (_gapHeld) {
          _gapHeld = false;
          _gapTimer?.cancel();
          _closeGap.value = 1;
        }
        // Мишка просит одно из любимых блюд — каждый раз случайное (КП 8.1,
        // 7.4; заказчик 01.10). Сытый не просит: просьба спорила бы с «Я
        // сыт!» (макет 12.12).
        _craving = widget.game.full
            ? null
            : pickCraving(
                widget.controller.state.trait,
                _random,
                available: [for (final d in _table) d.id],
              );
        _recipesShown = false;
        _cooking = null;
        _dropCookPending();
      }
    });
  }

  /// «Приготовить»: рецепты выезжают на стол; ещё раз — убираются. Если
  /// уже готовится — готовка бросается.
  void _toggleRecipes() {
    setState(() {
      if (_cooking != null) {
        _cooking = null;
        _recipesShown = false;
        _dropCookPending();
        return;
      }
      _recipesShown = !_recipesShown;
      if (_recipesShown) _dishesShown = false;
    });
  }

  /// Крестик под табло рецептов.
  void _hideRecipes() => setState(() => _recipesShown = false);

  /// Нажали на рецепт перед мишкой — стол пустеет, под столом продукты.
  /// Сытый отказывается сразу, до готовки ([_refuseFull]): рецепты остаются
  /// на столе, продукты не выкладываются.
  void _startCooking(Recipe recipe) {
    if (widget.game.full) {
      _refuseFull(cook: true);
      return;
    }
    setState(() {
      _recipesShown = false;
      _cooking = recipe;
      _cookRun++;
      _cookRefused = false;
    });
  }

  /// Сытый мишка отказывается от еды («Я сыт!», КП 6.4; макет 12.12,
  /// вариант А): мотает головой — №23 «Встряхнулся», тот же счётчик, что
  /// «не тот продукт», — и облачко слева у окна «Спасибо, я сыт!» (рецепту
  /// — «Я уже наелся. Давайте попозже?»). Монеты, «Еда» и стол не меняются,
  /// пузыря «+N» нет. Порог — с сервера ([FoodRules]).
  void _refuseFull({bool cook = false}) {
    setState(() {
      _refusals++;
      _fullRefusals++;
      _fullCook = cook;
    });
  }

  /// Сервер не накормил сытого (`TT409`): телефон ещё не знал порога —
  /// настройки прочитаны раньше, чем его поставили (их уже перечитывает
  /// `ProgressSync`). Монеты GameState вернул сам; блюдо возвращается на
  /// стол, приготовленное мишка не ест — и тот же отказ.
  void _serverRefusedFull(FullRefusal refused) {
    if (refused.recipe) {
      if (_cookPending?.id == refused.id) _cookRefused = true;
    } else {
      _eaten.uneat(refused.id);
    }
    _refuseFull(cook: refused.recipe);
  }

  /// Крестик во время готовки — бросить её.
  void _stopCooking() => setState(() {
    _cooking = null;
    _dropCookPending();
  });

  /// Положили не тот продукт — мишка мотает головой.
  void _wrongIngredient() => setState(() => _refusals++);

  /// Всё собрано, блюдо появилось на столе: награда и еда — те же, что
  /// у готовки в листе кормления (КП 8.5). На экране они появятся, когда
  /// мишка доест и пузырь ударит в кружок «Еда».
  void _cooked(Recipe recipe) {
    _holdStats();
    widget.game.completeRecipe(recipe);
    _cookPending = recipe;
  }

  /// Мишка доел приготовленное — тарелка тает, вылетает пузырь. Сервер не
  /// засчитал (сыт, [_cookRefused]) — пузыря нет, числа добегают до
  /// настоящих: награды не было.
  void _cookEaten(Recipe recipe) {
    if (_cookPending == null) return;
    if (_cookRefused) {
      _dropCookPending();
      return;
    }
    _cookPending = null;
    _fx.launch(
      FeedLaunch(
        origin: _plateSpot(recipe.id),
        gain: recipe.foodGain.round(),
        coins: recipe.reward,
      ),
    );
  }

  /// Блюдо стоит перед мишкой — он ест. Любимое блюдо характера нежит.
  /// Сервер уже сказал «сыт» ([_cookRefused]) — не ест, отказ уже показан.
  void _serveCooked(Recipe recipe) {
    if (_cookRefused) return;
    final dish = recipe.id == 'fruit_salad' ? 'fruit' : recipe.id;
    final favourite = isFavouriteDish(widget.controller.state.trait, dish);
    setState(
      () => _meal = KitchenMeal(
        id: ++_meals,
        mood: favourite ? KitchenMood.love : KitchenMood.happy,
      ),
    );
  }

  /// Мишка доел, тарелка ушла.
  void _finishCooking() => setState(() {
    _cooking = null;
    _dropCookPending();
  });

  /// Крестик под табло — блюда уходят со стола.
  void _hideDishes() => setState(() => _dishesShown = false);

  /// Блюдо перед мишкой: нажали — мишка сразу ест. Окна подтверждения на
  /// кухне нет (заказчик 24.09: «в комнате еда убираем подтверждение —
  /// сразу он кушает»; само нажатие на блюдо и есть выбор). Монеты
  /// списываются, съеденное уходит со стола, мишка ест и показывает эмоцию —
  /// любимое блюдо его характера нежит, остальное радует.
  ///
  /// Дуга блюд остаётся на столе (заказчик 12.12, список по TestFlight,
  /// п. 8: «Одно блюдо съел — оно исчезло, и подвинулось следующее сразу»):
  /// на место съеденного въезжает следующее, когда мишка доел (U-55), и
  /// можно кормить блюдо за блюдом. До 12.12 стол закрывался, как только
  /// «Еда» доходила до 100, — и после одного блюда приходилось снова жать
  /// «Готовые блюда». Убирает дугу только крестик под табло — или пустой
  /// стол, когда съедено всё (блюда вернутся с голодом).
  ///
  /// Сытый ([GameState.full]) не ест: отказ «Я сыт!» ([_refuseFull]) —
  /// тарелка на месте, монеты не списаны.
  void _buyDish(Dish dish) {
    final l10n = context.l10n;
    final food = widget.controller.stats.food;
    final coins = widget.game.profile.coins;
    switch (widget.game.offerDish(dish)) {
      case FoodOffer.full:
        _refuseFull();
        return;
      case FoodOffer.noCoins:
        _soon(l10n.feedNotEnoughCoins);
        return;
      case FoodOffer.fed:
        break;
    }
    // Тарелка уходит со стола — на её месте рождается пузырь с «+N». Числа
    // наверху сменятся, когда он ударит в кружок «Еда» (заказчик 24.09).
    _fx.hold(food: food, coins: coins);
    _fx.launch(
      FeedLaunch(
        origin: _plateSpot(dish.id),
        gain: dish.foodGain.round(),
        coins: -dish.price,
      ),
    );
    // Съеденное уходит со стола до следующего голода (заказчик 24.09),
    // остальные сдвигаются на его место.
    _eaten.eat(dish.id);
    final favourite = isFavouriteDish(widget.controller.state.trait, dish.id);
    _startEating();
    setState(() {
      // Съели то, что мишка просил, — просьба над кнопками уходит
      // (заказчик 06.12, U-56: «…хочу большую тарелку пасты!» висела и
      // после пасты). Тает за 260 мс ([_KitchenHint]).
      if (_craving == dish.id) _craving = null;
      // Дуга остаётся (п. 8); пустой стол показывать нечем.
      if (_table.isEmpty) _dishesShown = false;
      _meal = KitchenMeal(
        id: ++_meals,
        mood: favourite ? KitchenMood.love : KitchenMood.happy,
      );
    });
  }

  /// Поглаживания (КП 7.6): показатель любви растёт, а мишка на кухне
  /// отзывается на руку. Счётчик — чтобы сцена увидела каждое касание.
  int _pets = 0;

  void _petBear() {
    widget.controller.petBear();
    setState(() => _pets++);
  }

  /// Открыть кормление с кухни, на нужной вкладке (КП 8.1). Лист
  /// возвращает настроение после еды — и сцена кухни играет её.
  Future<void> _openFeed(FeedTab tab) async {
    final mood = await _openSheet<KitchenMood>(
      FeedScreen(
        controller: widget.controller,
        game: widget.game,
        initialTab: tab,
      ),
    );
    if (mood == null || !mounted) return;
    _startEating();
    setState(() => _meal = KitchenMeal(id: ++_meals, mood: mood));
  }

  /// Под профилем размыто всё — комната, мишка, лента, лапа, кольцо
  /// (тест 06.12, U-17): главный экран целиком под [GlassCoverBlur].
  @override
  Widget build(BuildContext context) => GlassCoverBlur(
    cover: _cover,
    child: Builder(builder: _buildHome),
  );

  Widget _buildHome(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        // не сам контроллер: он сообщает о показателях раз в секунду
        _bearScreen,
        widget.game,
        widget.game.onboarding,
        _faceCue.hero,
        _faceCue.stage,
        _growth.revision,
        _play,
      ]),
      builder: (context, _) {
        final state = widget.controller.state;
        final profile = widget.game.profile;
        final age = _shownAge = widget.calendar.ageAt(profile.birthAt);
        final hold = _launchHold;

        return Scaffold(
          // Комната занимает весь телефон, включая полосу под нижним меню
          // (решение заказчика 20.09). Шапка и показатели лежат поверх неё
          // отдельными слоями, а не делят с ней высоту колонкой.
          extendBody: true,
          // Комната ещё не готова — главный экран прозрачен и не
          // нажимается; готова — проявляется целиком (U-07).
          body: _RoomReadyGate(
            ready: _roomReady,
            // StackFit.expand обязателен: слой управления — колонка по высоте
            // содержимого, и без него стек сжался бы до её высоты, а комната
            // вместе с ним.
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  // Свайп по комнате — соседняя комната (заказчик 12.12,
                  // список по TestFlight, п. 10). Шапка, кольца и лапа
                  // лежат выше и свайпом не листаются.
                  child: RoomSwipe(
                    enabled: _roomSwipeReady(),
                    onSwipe: _swipeRoom,
                    // Смена комнаты — гаснет и проявляется (U-46).
                    child: FadeTransition(
                      opacity: _roomSwap.opacity,
                      child: _RoomScene(
                        controller: widget.controller,
                        mood: _life.mood,
                        forgotten: _life.forgotten,
                        // Пока идут окна запуска, мишка молчит (U-07):
                        // приветствие — когда закрыто последнее.
                        showBubble: _showSpeechBubble && !hold,
                        language: widget.language,
                        onAcceptInitiative: (a) =>
                            _runAction(a, fromBubble: true),
                        game: widget.game,
                        onSlotTap: _furnishing ? _useSlot : _openSlotSheet,
                        furnishing: _furnishing,
                        slotHints: _furnishing && !_surfaceTab,
                        furnishBarHeight: _furnishing && !_surfaceTab
                            ? _furnishBarHeight
                            : 0,
                        lessonOpen: _lessonOpen,
                        lessonHold: _lessonStill.hold,
                        lessonSheet: _lessonSheet,
                        shopSlot: _shopSlot,
                        shopCover: _shopCover,
                        picked: _picked,
                        surfacePreview: _surfacePreview,
                        room: _room,
                        cameFrom: _cameFrom,
                        onRoomChanged: _showRoom,
                        asleep: _asleep,
                        meal: _meal,
                        pets: _pets,
                        onPet: _petBear,
                        onPutToBed: _putToBed,
                        onWake: _wake,
                        alarm: _alarm,
                        onPickAlarm: _pickAlarm,
                        onOpenFeed: _openFeed,
                        dishesShown: _dishesShown,
                        craving: _craving,
                        dishArc: _dishArc,
                        dishes: _table,
                        onToggleDishes: _toggleDishes,
                        onHideDishes: _hideDishes,
                        onBuyDish: _buyDish,
                        recipesShown: _recipesShown,
                        recipeArc: _recipeArc,
                        cooking: _cooking,
                        cookRun: _cookRun,
                        refusals: _refusals,
                        fullRefusals: _fullRefusals,
                        fullCook: _fullCook,
                        onToggleRecipes: _toggleRecipes,
                        onHideRecipes: _hideRecipes,
                        onStartCooking: _startCooking,
                        cookCallbacks: (
                          onClose: _stopCooking,
                          onWrong: _wrongIngredient,
                          onCooked: _cooked,
                          onServe: _serveCooked,
                          onEaten: _cookEaten,
                          onFinished: _finishCooking,
                        ),
                        onWash: _wash,
                        bathRun: _bath.run,
                        bathing: _bath.busy,
                        onBathSoaked: _bath.soak,
                        onBathWashed: _bathDone,
                        onBathAborted: _bathAborted,
                        onBottle: _bottle,
                        bottles: _bottles,
                        onBottleAway: _bottleAway,
                        onBottleDone: _bottleDone,
                        onDiaper: _changeDiaper,
                        diaperRun: _diaper.run,
                        changing: _diaper.busy,
                        onDiaperChanged: _diaperChanged,
                        onDiaperDone: _diaperDone,
                        onDiaperAborted: _diaperAborted,
                        onPotty: _usePotty,
                        pottyRun: _potty.run,
                        potting: _potty.busy,
                        onPottyCredit: _pottyCredit,
                        onPottyDone: _pottyDone,
                        onToilet: _useToilet,
                        toiletRun: _toilet.run,
                        toileting: _toilet.busy,
                        onToiletCredit: _toiletCredit,
                        onToiletDone: _toiletDone,
                        faceCue: _faceCue,
                        growth: _growth,
                        growthArms: _growthArms,
                        onGrowTest: _growTest,
                        onBearDone: _bearDone,
                        onServeNext: _releaseGap,
                        onAte: _bearAte,
                        play: _play,
                        onPlay: _startPlay,
                        onOpenCare: () => _open(
                          CareScreen(
                            controller: widget.controller,
                            onOpenFeed: () => _openSheet(
                              FeedScreen(
                                controller: widget.controller,
                                game: widget.game,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Слой управления: шапка и кольца показателей вверху, над
                // потолком. Пустота под ними касания не ловит — погладить
                // мишку можно прямо через неё.
                //
                // В режиме обустройства его не видно: комната должна быть
                // видна целиком, иначе не разглядеть, что получается.
                if (!_furnishing)
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimens.pagePadding,
                            ),
                            // На планшете шапка ещё крупнее (заказчик 17.11).
                            child: TabletBoost(
                              minWidth: TabletBoost.headerMinWidth,
                              child: PetHeader(
                                profile: profile,
                                // герой на экране — с плиткой «Мальчик /
                                // Девочка»: у девочки стадия в женском роде
                                // (U-14) и тёмная лапка профиля (U-44)
                                hero: _faceCue.heroOr(state.skin),
                                age: age,
                                stage: state.stage,
                                fx: _fx,
                                onOpenProfile: () =>
                                    _openGlass(_profileScreen()),
                                onShare: () => showShareCard(
                                  context,
                                  game: widget.game,
                                  stage: state.stage,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Во всю ширину; общий круг — на месте пятого
                          // кольца, свёрнутый — там же (заказчик 10.10).
                          // Кольца слушают контроллер сами: показатели
                          // убывают раз в секунду, и перестраивается только
                          // ряд колец, не весь экран ([_BearScreen]).
                          ListenableBuilder(
                            listenable: widget.controller,
                            builder: (context, _) => CareStatsPanel(
                              stats: widget.controller.state.stats,
                              stage: state.stage,
                              onAction: _runAction,
                              fx: _fx,
                              // Открыт или свёрнут — как выбрал человек,
                              // до перезапуска (заказчик 12.12, п. 9): ни
                              // время, ни вход в комнату его не меняют.
                              shown: _careShown,
                              // Свёрнутый ряд сам не раскрывается — ни
                              // уход, ни пузырь сытости (тот летит в общий
                              // круг; решение 12.12).
                              // идёт анимация роста — ряд свёрнут
                              collapsed: _growth.busy,
                              edgePadding: AppDimens.pagePadding,
                            ),
                          ),
                          const SizedBox(height: 10),
                          // Реплика идёт следом за кольцами в одной колонке, а
                          // не висит на своей высоте поверх них. Раньше высота
                          // была числом (178), а подписи колец занимают разное
                          // место: на телефоне с высоким вырезом пузырь ложился
                          // прямо на «Еда» и «Гигиена» — заказчик 20.09: «здесь
                          // у нас идут наложения, это никак не катит».
                          //
                          // Справа оставлено место под кнопку профиля и лапу.
                          //
                          // В спальне реплики нет вовсе: заказчик 22.09 — «во
                          // время сна они не должны присутствовать, убрать с
                          // комнаты сон». Нужна ли она там потом и в каком
                          // виде — решение отдельное.
                          //
                          // Заказчик 26.09: реплику пока убрать из всех
                          // комнат — вернём, когда решим, с какой логикой.
                          // С 27.09 пузырь — над головой мишки, в сцене
                          // (`_RoomScene`), не здесь.
                        ],
                      ),
                    ),
                  ),
                // Пузырь сытости летит над комнатой и кольцами. Касаний не
                // ловит.
                Positioned.fill(
                  child: IgnorePointer(
                    child: FeedBurstLayer(
                      fx: _fx,
                      liveFood: () => widget.controller.stats.food,
                      liveCoins: () => widget.game.profile.coins,
                    ),
                  ),
                ),
                // Разделы. Лежат выше всего: разлетевшиеся кружки должны
                // перекрывать и комнату, и кольца показателей.
                // Дуга меню — выше проверочной ленты эмоций (тест 06.12,
                // U-13): лента ниже кружков во всех комнатах, чтобы кружки
                // стояли на одном месте. Ленту уберут перед выпуском — тогда
                // и [PawMenu.clearance] убрать.
                if (!_furnishing)
                  PawMenu(
                    stage: state.stage,
                    onSelected: _openSection,
                    clearance: _RoomScene.stripTopOf(context),
                    girl: _faceCue.heroOr(state.skin) == BearSkin.girl,
                  ),
                if (_furnishing)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: _HeightReport(
                      onHeight: (h) {
                        if ((h - _furnishBarHeight).abs() < 0.5) return;
                        setState(() => _furnishBarHeight = h);
                      },
                      child: FurnishBar(
                        game: widget.game,
                        room: _room,
                        picked: _picked,
                        onPick: (item) => setState(() => _picked = item),
                        onSurface: _pickSurface,
                        onSurfaceTab: (on) => setState(() => _surfaceTab = on),
                        onShop: _shopFromFurnish,
                        onDone: _stopFurnishing,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Сообщает высоту ребёнка после раскладки — для ленты обустройства.
class _HeightReport extends SingleChildRenderObjectWidget {
  const _HeightReport({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReport(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReport renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderHeightReport extends RenderProxyBox {
  _RenderHeightReport(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    // Не посреди раскладки: setState сейчас запрещён.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}

/// Мишка — главному экрану: сообщает, только когда меняется то, что экран
/// показывает целиком, — стадия, герой, характер, образ, повод для реплики,
/// просьба мишка (КП 3.4).
///
/// Замер 60 к/с (12.12): показатели убывают раз в секунду, контроллер
/// каждый раз сообщает о новом состоянии — и главный экран перестраивался
/// целиком (комната, шапка, кольца, лапа, лента: 150–400 виджетов). Числа
/// показателей теперь слушают сами те, кто их показывает: кольца, облачко
/// (оно проверяет настроение и просьбу каждую секунду, как раньше) и
/// «Мишка спит» — каждый своим `ListenableBuilder` на контроллере.
/// Возраст в шапке — по таймеру экрана (`_checkAge`).
class _BearScreen extends ChangeNotifier {
  _BearScreen(this.controller) : _shown = _keyOf(controller) {
    controller.addListener(_check);
  }

  final BearController controller;
  Object _shown;

  /// Всё, что экран берёт у мишка, кроме чисел показателей: просьба
  /// ([BearController.initiative]) из них считается, но меняется редко —
  /// когда показатель пересёк порог.
  static Object _keyOf(BearController c) => (
    c.state.copyWith(stats: const BearCareStats()),
    c.phraseCue,
    c.initiative,
  );

  void _check() {
    final key = _keyOf(controller);
    if (key == _shown) return;
    _shown = key;
    notifyListeners();
  }

  @override
  void dispose() {
    controller.removeListener(_check);
    super.dispose();
  }
}

/// Главный экран проявляется, когда комната готова (тест 06.12, U-07): до
/// этого он прозрачен и касаний не ловит — видна кремовая подложка и окна
/// первого запуска поверх неё.
class _RoomReadyGate extends StatelessWidget {
  const _RoomReadyGate({required this.ready, required this.child});

  final bool ready;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !ready,
    child: AnimatedOpacity(
      key: const ValueKey('home-room-ready'),
      opacity: ready ? 1 : 0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      child: child,
    ),
  );
}

/// Место облачка-реплики в игровой: верх [top] и правый край [right] (к
/// голове), [tail] — куда тянется хвостик. Левый край — у края экрана, его
/// ставит [_RoomScene._bubble].
///
/// Меры — доли роста от макушки и вертикали того вида, что на сцене:
/// «ребёнок» мельче общего роста — доля [grownScale] по герою и стадии
/// ([grownBearScale]; [RoomFrame.grownBearHeight]), у малыша облачко — по
/// прежнему росту комнаты. Хвостик — от правого верхнего угла облачка к
/// левому боку капюшона на уровне ушей; у малыша — к его голове
/// ([NurseryBaby.tailPoint]).
@visibleForTesting
({double top, double right, Offset tail}) speechBubbleSpot(
  RoomFrame frame,
  BabyLook look, {
  required double grownScale,
}) {
  final h = look.isBaby ? frame.bearHeight : frame.grownBearHeight(grownScale);
  final bearTop = look.isBaby ? frame.bearTop : frame.grownBearTop(grownScale);
  return (
    top: bearTop + 0.035 * h,
    right: frame.bearCenterX - 0.14 * h,
    tail: look.isBaby
        ? NurseryBaby.tailPoint(frame)
        : Offset(frame.bearCenterX - 0.195 * h, bearTop + 0.24 * h),
  );
}

/// Место облачка «Я сыт!» на кухне: верх [top] и правый край [right] (к
/// голове), [tail] — куда тянется хвостик. Левый край — у края экрана, его
/// ставит [_RoomScene._kitchenBubble].
///
/// Меры — в единицах артборда головы за столом (1024 на сторону квадрата
/// [KitchenBear.side] у «ребёнка», [KitchenBaby.side] у малыша), сняты по
/// кадрам кухни (макет 12.12): облачко начинается на 115 ниже верха
/// квадрата — между дверцей холодильника и капюшоном, у окна; правый край —
/// 330 от левого края квадрата, левее капюшона; хвостик — к левому боку
/// капюшона на уровне ушей (280, 320). Ниже облачка — блюда стола, лапа и
/// кнопки кухни — внизу экрана.
@visibleForTesting
({double top, double right, Offset tail}) kitchenBubbleSpot(
  RoomFrame frame, {
  required bool baby,
}) {
  final r = frame.rect;
  final left = baby ? KitchenBaby.left : KitchenBear.left;
  final top = baby ? KitchenBaby.top : KitchenBear.top;
  final side = (baby ? KitchenBaby.side : KitchenBear.side) * r.width;
  final origin = Offset(r.left + left * r.width, r.top + top * r.height);
  final u = side / 1024;
  return (
    top: origin.dy + 115 * u,
    right: origin.dx + 330 * u,
    tail: origin + const Offset(280, 320) * u,
  );
}

/// Облачко «Я сыт!» в слое кухни ([SayBubble]): место — [kitchenBubbleSpot],
/// левый край у края экрана (за вырезом [leftInset]), правый — к голове,
/// хвостик к капюшону, как у облачка игровой ([_RoomScene._bubble]).
@visibleForTesting
Widget kitchenFullBubble({
  required RoomFrame frame,
  required bool baby,
  required String text,
  required int serial,
  double leftInset = 0,
}) {
  final spot = kitchenBubbleSpot(frame, baby: baby);
  final left = leftInset + 8;
  final width = math.max(96.0, spot.right - left);
  final tail = Offset(spot.tail.dx - (left + width), spot.tail.dy - spot.top);
  return Positioned(
    key: const ValueKey('kitchen-full-bubble'),
    left: left,
    top: spot.top,
    width: width,
    child: Align(
      alignment: Alignment.topRight,
      child: SayBubble(text: text, serial: serial, tailTo: tail),
    ),
  );
}

/// Где мишка на сцене — видимая фигура, приблизительно: по ней светит
/// свет сцены роста, стоит окно в затемнении и растёт мишка (от стоп —
/// низа коробки). «Ребёнок» — голова с ушами 230…795 и стопы на 978
/// артборда 1024 (артборд — рост мишки, по середине — вертикаль мишки), по
/// своему росту [RoomFrame.grownBearHeight] (доля [grownScale] по герою и
/// стадии, стопы на прежней линии); малыш — его тело и голова
/// ([NurseryBaby]).
@visibleForTesting
Rect growthBoxOf(RoomFrame frame, BabyLook look, {required double grownScale}) {
  if (!look.isBaby) {
    final h = frame.grownBearHeight(grownScale);
    final top = frame.grownBearTop(grownScale);
    return Rect.fromLTRB(
      frame.bearCenterX - 0.275 * h,
      top + 0.02 * h,
      frame.bearCenterX + 0.276 * h,
      top + grownBearFeet * h,
    );
  }
  final body = BabyBody.place(
    NurseryBaby.origin(frame),
    NurseryBaby.unit(frame),
    BabyBody.sitBox,
  );
  final head = Rect.fromPoints(
    NurseryBaby.toScene(frame, const Offset(250, 20)),
    NurseryBaby.toScene(frame, const Offset(780, 560)),
  );
  return body.expandToInclude(head);
}

/// Характер для кухни. Заглушка `kTestKitchenTrait` — снять любую
/// реакцию на угощение без смены характера.
BearTrait _kitchenTrait(BearTrait trait) {
  final forced = BearTrait.values.where((t) => t.name == kTestKitchenTrait);
  return forced.isNotEmpty ? forced.first : trait;
}

class _RoomScene extends StatelessWidget {
  const _RoomScene({
    required this.controller,
    required this.mood,
    required this.forgotten,
    required this.showBubble,
    required this.language,
    required this.onAcceptInitiative,
    required this.onOpenCare,
    required this.game,
    required this.onSlotTap,
    required this.furnishing,
    required this.slotHints,
    this.furnishBarHeight = 0,
    this.shopSlot,
    this.shopCover = 0,
    required this.lessonOpen,
    this.lessonHold = false,
    required this.lessonSheet,
    required this.picked,
    this.surfacePreview,
    required this.room,
    this.cameFrom,
    required this.onRoomChanged,
    required this.asleep,
    required this.meal,
    required this.pets,
    required this.onPet,
    required this.onPutToBed,
    required this.onWake,
    required this.alarm,
    required this.onPickAlarm,
    required this.onOpenFeed,
    required this.dishesShown,
    this.craving,
    required this.dishArc,
    required this.dishes,
    required this.onToggleDishes,
    required this.onHideDishes,
    required this.onBuyDish,
    required this.recipesShown,
    required this.recipeArc,
    required this.cooking,
    required this.cookRun,
    required this.refusals,
    this.fullRefusals = 0,
    this.fullCook = false,
    required this.onToggleRecipes,
    required this.onHideRecipes,
    required this.onStartCooking,
    required this.cookCallbacks,
    required this.onWash,
    this.bathRun = 0,
    this.bathing = false,
    this.onBathSoaked,
    this.onBathWashed,
    this.onBathAborted,
    required this.onBottle,
    this.bottles = 0,
    this.onBottleAway,
    this.onBottleDone,
    required this.onDiaper,
    this.diaperRun = 0,
    this.changing = false,
    this.onDiaperChanged,
    this.onDiaperDone,
    this.onDiaperAborted,
    this.onPotty,
    this.pottyRun = 0,
    this.potting = false,
    this.onPottyCredit,
    this.onPottyDone,
    this.onToilet,
    this.toiletRun = 0,
    this.toileting = false,
    this.onToiletCredit,
    this.onToiletDone,
    required this.faceCue,
    required this.growth,
    this.growthArms,
    this.onGrowTest,
    this.onBearDone,
    this.onServeNext,
    this.onAte,
    required this.play,
    required this.onPlay,
  });

  final BearController controller;

  /// Состояние покоя мишки по показателям (`BearLife`).
  final BearMood mood;

  /// Нужда ниже 15 — «Вы про меня забыли?».
  final bool forgotten;

  /// Облачко-реплика слева от мишки (заказчик 27.09, место — 10.10).
  final bool showBubble;
  final BearLanguage language;
  final ValueChanged<BearAction> onAcceptInitiative;

  /// Обстановка комнаты и кошелёк: сцена показывает, что где стоит.
  final GameState game;

  /// Тап по месту — занятому или свободному.
  final ValueChanged<RoomSlot> onSlotTap;

  /// Идёт ли обустройство: тогда свободные места подсвечены, а занятые
  /// отдают вещь обратно по тапу.
  final bool furnishing;

  /// Подсвечивать ли места крестиками: в обустройстве, но не на вкладках
  /// «Стены» и «Пол».
  final bool slotHints;

  /// Высота ленты обустройства внизу экрана; 0 — ленты нет. Комната
  /// приподнимается над ней ровно настолько, чтобы места, куда встанет вещь
  /// в руках, вышли из-под ленты ([furnishLift]).
  final double furnishBarHeight;

  /// Открыт магазин: место только что купленной вещи ([shopSlot]) и
  /// сколько точек снизу закрывает панель ([shopCover]). Комната
  /// приподнимается, чтобы вещь была видна над панелью (U-23).
  final RoomSlot? shopSlot;
  final double shopCover;

  /// Открыт лист обучения ([lessonOpen]) и его высота снизу экрана
  /// ([lessonSheet], 0 — закрыт): комната приподнимается над ним так, чтобы
  /// голова мишки была видна весь урок ([LessonLift], U-33).
  final bool lessonOpen;
  final ValueListenable<double> lessonSheet;

  /// Урок открыт — мишка игровой своих движений не начинает ([LessonStill]).
  final bool lessonHold;

  /// Вещь в руках: подсвечиваются только те места, куда она встанет.
  final ShopItem? picked;

  /// Стены или пол, которые примеряют до покупки (лента «Стены» / «Пол»).
  final ShopItem? surfacePreview;

  /// Какая комната показана и что делать при переключении.
  final RoomKind room;

  /// Откуда пришли в [room] (п. 33): «ребёнок» из игровой в ванную и обратно
  /// доезжает до своего места за 0,3 с (`RoomEnterGlide`); `null` — сразу.
  final RoomKind? cameFrom;
  final ValueChanged<RoomKind> onRoomChanged;

  /// Спит ли мишка, как уложить и как разбудить: кнопки на ковре спальни.
  final bool asleep;
  final VoidCallback onPutToBed;

  /// Последнее кормление — мишка на кухне ест и показывает эмоцию.
  final KitchenMeal? meal;

  /// Сколько раз погладили и что делать при поглаживании: на кухне мишка
  /// отзывается на руку (`act_pet`).
  final int pets;
  final VoidCallback onPet;
  final VoidCallback onWake;

  /// Будильник «проснёмся вместе»: на какое время стоит и как поменять.
  final TimeOfDay? alarm;
  final VoidCallback onPickAlarm;

  /// Открыть кормление с кухни на выбранной вкладке.
  final ValueChanged<FeedTab> onOpenFeed;

  /// Готовые блюда на столе: показаны ли, как открыть и убрать, что делать
  /// при покупке блюда перед мишкой.
  final bool dishesShown;

  /// Любимое блюдо, которое мишка просит (КП 8.1, 7.4).
  final String? craving;
  final DishArc dishArc;

  /// Блюда на столе — без съеденных.
  final List<Dish> dishes;
  final VoidCallback onToggleDishes;

  /// Крестик под табло.
  final VoidCallback onHideDishes;
  final ValueChanged<Dish> onBuyDish;

  /// «Приготовить» (вариант A, заказчик 24.09): рецепты на той же дуге
  /// стола, что и готовые блюда; выбрали — стол пустеет, продукты под
  /// столом ([KitchenCooking]). [cookRun] — номер готовки, [refusals] —
  /// сколько раз мишка мотал головой.
  final bool recipesShown;
  final DishArc recipeArc;
  final Recipe? cooking;
  final int cookRun;
  final int refusals;

  /// «Я сыт!»: счётчик отказов сытого — облачко на кухне печатает реплику
  /// заново; [fullCook] — отказ рецепту.
  final int fullRefusals;
  final bool fullCook;
  final VoidCallback onToggleRecipes;
  final VoidCallback onHideRecipes;
  final ValueChanged<Recipe> onStartCooking;
  final CookCallbacks cookCallbacks;

  /// Купание ([BathScene]). Кнопки «В туалет» нет: туалета в ТЗ нет
  /// (заказчик 06.12, U-26).
  final VoidCallback onWash;

  /// Купание: счётчик нажатий, идёт ли оно, мишка сел в ванну, купание
  /// кончилось, сцену сняли посреди купания.
  final int bathRun;
  final bool bathing;
  final VoidCallback? onBathSoaked;
  final VoidCallback? onBathWashed;
  final VoidCallback? onBathAborted;

  /// Новорождённый (КП 5): бутылочка на кухне и подгузник в ванной вместо
  /// горшка.
  final VoidCallback onBottle;
  final VoidCallback onDiaper;

  /// Смена подгузника ([BathBaby]): счётчик нажатий, идёт ли она, свежий
  /// на месте (гигиена), малыш доулыбался, сцену сняли посреди смены.
  final int diaperRun;
  final bool changing;
  final VoidCallback? onDiaperChanged;
  final VoidCallback? onDiaperDone;
  final VoidCallback? onDiaperAborted;

  /// Горшок малыша стадии 2 ([BathScene.potty]): кнопка, счётчик нажатий,
  /// идёт ли, «Смех» (гигиена), горшок ушёл в пол.
  final VoidCallback? onPotty;
  final int pottyRun;
  final bool potting;
  final VoidCallback? onPottyCredit;
  final VoidCallback? onPottyDone;

  /// «В туалет» мальчику стадий 3–5 ([BathScene.toilet], п. 29): кнопка,
  /// счётчик нажатий, идёт ли, посидел (гигиена), снова на месте.
  final VoidCallback? onToilet;
  final int toiletRun;
  final bool toileting;
  final VoidCallback? onToiletCredit;
  final VoidCallback? onToiletDone;

  /// Бутылочка малыша ([KitchenBaby]): счётчик нажатий, ушла от рта,
  /// кормление кончилось.
  final int bottles;
  final VoidCallback? onBottleAway;
  final VoidCallback? onBottleDone;

  /// Выражения лица мишки-проверки в игровой.
  final BearFaceCue faceCue;

  /// ⚠ Макет анимации роста (ТЗ 5.6): сцена, слой рук «Ура» и плитка
  /// «Подрос» проверочной ленты.
  final GrowthDirector growth;
  final BearArmPose? growthArms;
  final VoidCallback? onGrowTest;

  /// Мишка доиграл ([RiveBearTrial.onDone]) — в игровой, ванной, на кухне и
  /// в кровати; по нему `BearLife` ведёт цепочку: «Угощение» →
  /// «Облизнулся», пробуждение «Потянулся» → «Смех»
  /// (`BearLife.wakeSequence`).
  final VoidCallback? onBearDone;

  /// Подать на место съеденного блюда следующее: мишка на кухне доел
  /// ([KitchenBear.onAte]) или стола коснулись, пока место пустует
  /// (тест 06.12, U-55).
  final VoidCallback? onServeNext;

  /// Мишка на кухне доел блюдо ([KitchenBear.onAte]): подать следующее и
  /// снова листать комнаты свайпом.
  final VoidCallback? onAte;

  /// «Поиграть» (заказчик 12.12): сцена ([PlayDirector]) и кнопка в
  /// игровой слева внизу, как «Искупаться» в ванной.
  final PlayDirector play;
  final VoidCallback onPlay;

  /// Открыть список действий ухода (КП 6.4). На макете это отдельный экран
  /// «Что будем делать?», но кнопки, ведущей туда, в макете не видно —
  /// ДОПУЩЕНИЕ: ставим её в угол комнаты.
  final VoidCallback onOpenCare;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final tablet = TabletScale.isTablet(context);
        final frame = RoomFrame.of(
          Size(c.maxWidth, c.maxHeight),
          room,
          tablet: tablet,
          topReserve: tablet ? _headerBottom(context, c.maxWidth) + 6 : 0,
          // Спальня новорождённого: колыбель не срезается справа (02.12).
          focusX: _cradle ? CradleScene.focusX : null,
        );
        final held = picked;
        final topInset = MediaQuery.paddingOf(context).top;
        final shop = shopSlot;
        final double lift;
        double? slotBottom;
        if (furnishBarHeight > 0) {
          // Обустройство: места, куда встанет вещь в руках (без вещи — все),
          // видны целиком над лентой (U-51).
          final shown = shownSlotBoxes(
            game,
            room,
            framed: framedSlots(game, room, hint: slotHints, picked: held),
          );
          final barTop = c.maxHeight - furnishBarHeight;
          lift = furnishLift(
            boxes: [
              for (final MapEntry(key: slot, value: box) in shown.entries)
                if (held == null || slot.takes(held)) box,
            ],
            frame: frame.rect,
            barTop: barTop,
            topInset: topInset,
          );
          // Все места сразу над лентой не помещаются (маленький телефон,
          // планшет): комната поднята, насколько пускает верх, а рамки
          // пустых мест укорачиваются до части над лентой (U-51).
          slotBottom = furnishVisibleBottom(
            frame: frame.rect,
            barTop: barTop,
            lift: lift,
          );
        } else if (shop != null && shopCover > 0 && shop.room == room) {
          // Открыт магазин: купленное видно над его панелью (U-23).
          lift = furnishLift(
            boxes: [slotBoxIn(game, shop)],
            frame: frame.rect,
            barTop: c.maxHeight - shopCover,
            topInset: topInset,
          );
        } else {
          lift = 0;
        }
        return ClipRect(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: lift),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder: (context, dy, child) =>
                Transform.translate(offset: Offset(0, -dy), child: child),
            child: LessonLift(
              sheet: lessonSheet,
              topReserve:
                  _headerBottom(context, c.maxWidth) +
                  14 +
                  CareStatsPanel.height,
              child: _build(
                context,
                frame,
                // комнату приподняли над магазином — лента эмоций не едет
                // вместе с ней поверх купленного (U-23)
                shopLift: furnishBarHeight <= 0 && lift > 0,
                slotBottom: slotBottom,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Низ шапки главного экрана (имя, монеты, кнопки) на сцене шириной
  /// [width]: под ним на планшете встаёт облако сна
  /// (`RoomCamera.tabletTopKeep`). Отступы — те же, что у самой шапки в
  /// [_HomeScreenState.build].
  static double _headerBottom(BuildContext context, double width) =>
      MediaQuery.paddingOf(context).top +
      8 +
      PetHeader.height *
          TabletBoost.factor(
            width - 2 * AppDimens.pagePadding,
            minWidth: TabletBoost.headerMinWidth,
          );

  /// Спальня новорождённого — колыбель вместо кровати (заказчик 02.12): у
  /// новорождённого (стадия 1). Со стадии «малыш» — кровать, как всегда.
  bool get _cradle =>
      room == RoomKind.bedroom &&
      babyLook(
            hero: faceCue.heroOr(controller.state.skin),
            server: controller.state.stage,
            picked: faceCue.stage.value,
          ) ==
          BabyLook.newborn;

  Widget _build(
    BuildContext context,
    RoomFrame frame, {
    bool shopLift = false,
    double? slotBottom,
  }) {
    // Малыш стадий 1–2 (`docs/baby-stage.md`): по стадии сервера
    // (`kBabyByStage`, включено 05.12), проверочная плитка подменяет её до
    // перезапуска. Кнопки кухни и ванной — по той же стадии.
    final hero = faceCue.heroOr(controller.state.skin);
    // Анимация роста (макет) держит вид: до вспышки — прежняя стадия, после
    // — новая. Проверочный прогон — как плитка стадии, настоящий — по
    // стадии сервера.
    final growthStage = growth.lookStage;
    final serverStage = growthStage != null && !growth.test
        ? growthStage
        : controller.state.stage;
    final pickedStage = growthStage != null && growth.test
        ? growthStage
        : faceCue.stage.value;
    final look = babyLook(hero: hero, server: serverStage, picked: pickedStage);
    // Рост «ребёнка» в игровой и стоя в ванной — по стадии на экране:
    // 0,80 / 0,88 / 0,95 (мальчик — заказчик 08.12, девочка так же — 12.12).
    final grownK = grownBearScale(
      hero: hero,
      stage: pickedStage ?? serverStage,
    );
    // Сцена роста меняет рост «ребёнка» плавно, вокруг стоп: коробка стоит
    // по стадии на экране (до вспышки — «откуда», после — «куда»), слой
    // мишка дотягивается до промежуточного роста. Только когда вид на
    // экране идёт за сценой (проверочный прогон или нет плитки стадии).
    final growthStep = growth.step;
    final followsScene =
        growth.visible &&
        growthStep != null &&
        (growth.test || faceCue.stage.value == null);
    final growthResize = followsScene && !look.isBaby
        ? (
            from: grownBearScale(hero: hero, stage: growthStep.from),
            to: grownBearScale(hero: hero, stage: growthStep.to),
            box: grownK,
          )
        : null;
    final growthBox = growthBoxOf(frame, look, grownScale: grownK);
    final buttons = buttonStage(
      hero: hero,
      server: controller.state.stage,
      picked: faceCue.stage.value,
    );
    final newborn = buttons == BearStage.newborn;
    final probe = hero == BearSkin.boy ? kBabyProbe : '';
    // Над панелью навигации Android-планшета с кнопками (01.12); на телефоне
    // и iPad — ноль.
    final navLift = TabletScale.bottomLift(context);
    // Согласовано заказчиком 01.12. Проверочная лента эмоций на планшете — в
    // нижнем ряду, слева от лапы (01.12), а не над лапой, как записано для
    // телефона: кадр там срезан снизу, мишка крупнее, и ноги у него на
    // 92–121 точки от низа экрана — лента над лапой (102–188) закрывала бы
    // их на всех шести планшетах. Низ ленты — над панелью навигации и
    // полосой «домой» с тем же зазором 4, что у лапы. На телефоне — над
    // лапой, как была.
    final tablet = frame.tablet;
    final stripBottom = stripBottomOf(context, tablet: tablet);
    // На планшете лента в нижнем ряду, и окна профиля, настроек и диалоги
    // ложились бы стеклом прямо на неё: «Выйти» внизу профиля стояло на
    // плитках (второй осмотр 01.12). Пока поверх главного экрана открыто
    // что-то ещё, лента на планшете тает.
    //
    // Комната приподнята над панелью магазина (U-23): лента ехала бы вверх
    // вместе с комнатой и ложилась на купленный ковёр — пока магазин
    // открыт, она тает и на телефоне (под панелью её и так не видно).
    // Открыт урок (U-33) — тоже: комната над листом приподнята, лента —
    // нет ([LessonLiftSteady]): гаснет на месте, лист её накрывает.
    final stripShown =
        !shopLift &&
        !lessonOpen &&
        (!tablet || ModalRoute.isCurrentOf(context) != false);
    // «Поиграть» (заказчик 12.12): пока идёт игра, мишка своих движений не
    // начинает, облачко молчит, плитки ленты не нажимаются.
    final playing = play.busy;
    // ванная — из слоёв (03.12): фон — вся комната без шторки
    // (`bath_layers.dart`), остальное кладут слои ниже
    final backdrop = _cradle
        ? CradleScene.backdrop
        : room == RoomKind.bath
        ? bathBase
        : null;
    return Stack(
      children: [
        // Потолок — всё, что выше кадра комнаты. Рисуется кодом, пока нет
        // арта, и сходится в ту же точку, что и доски пола на картинке.
        if (frame.ceilingHeight > 0)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: frame.ceilingHeight,
            child: RoomCeiling(
              room: room,
              vanishingY: frame.vanishingY,
              centerX: frame.centerX,
            ),
          ),
        // Спальня и ванная на длинном экране (п. 28, заказчик 16.12): кадр
        // вписан по ширине, над ним — продолжение верха картинки.
        if (frame.topStretch > 0)
          Positioned(
            left: frame.rect.left,
            top: 0,
            width: frame.rect.width,
            height: frame.topStretch,
            child: RoomTopStretch(
              frame: frame.rect,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RoomSceneBackdrop(room: room, asset: backdrop),
                  ),
                  if (room == RoomKind.bath)
                    ...BathRoom.surfaces(Offset.zero & frame.rect.size),
                ],
              ),
            ),
          ),
        // Кадр комнаты: фон прижат к низу, чтобы пол доходил до края
        // экрана.
        Positioned.fromRect(
          rect: frame.rect,
          child: RoomSceneBackdrop(room: room, asset: backdrop),
        ),
        // Игровая: выбранные стены и пол — слои поверх картинки (09.10).
        if (room == RoomKind.nursery)
          Positioned.fromRect(
            rect: frame.rect,
            child: RoomSurfaces(game: game, preview: surfacePreview),
          ),
        // Вид за окном живой (заказчик 08.12, «Двор»): облака плывут, дерево
        // и кусты качаются, ласточки пролетают. Над стенами, под мебелью и
        // мишкой; вне стекла не рисует ничего.
        if (room == RoomKind.nursery && kNursery3d)
          Positioned.fromRect(rect: frame.rect, child: const DayWindow()),
        // Спальня живая: мишка лежит отдельным слоем поверх комнаты, дышит
        // и моргает, а передний край одеяла и свет ночника идут над ним.
        // Буквы z рисуются последними — они выше всего, в просвете стены.
        // Кухня живая так же: мишка за столом собран из частей, дышит,
        // моргает, ест и радуется. Голоден — иногда грустит (ТЗ:
        // `idle_hungry`).
        // Спит — на кухне его нет (заказчик 26.09: он в спальне); разбудили
        // — плавно появляется за столом.
        if (room == RoomKind.bedroom) ...[
          // Окно живёт под мишкой: луна и звёзды мерцают, звёзды падают.
          Positioned.fromRect(rect: frame.rect, child: const NightWindow()),
          // С 10.10 в кровати тот же Rive-мишка, что в игровой (заказчик:
          // «во сне поменять мишку на того, что в главной комнате»).
          Positioned.fromRect(
            rect: frame.rect,
            child: _cradle
                // Новорождённый — в колыбели: качается, пока он засыпает.
                ? CradleScene(
                    key: ValueKey('cradle-${hero.name}'),
                    skin: hero,
                    asleep: asleep,
                    cue: faceCue,
                    mood: mood,
                    trait: controller.state.trait,
                    onDone: onBearDone,
                  )
                : BedroomScene(
                    asleep: asleep,
                    cue: faceCue,
                    mood: mood,
                    trait: controller.state.trait,
                    skin: controller.state.skin,
                    headScale: look.isBaby ? BabyBody.headScale : 1,
                    onDone: onBearDone,
                  ),
          ),
          // Буквы z и облако мыслей ждут одного момента: мишку уложили и
          // он закрыл глаза.
          Positioned.fromRect(
            rect: frame.rect,
            child: SleepZzz(
              shown: asleep,
              fromAt: _cradle ? CradleScene.zzzFrom : null,
              toAt: _cradle ? CradleScene.zzzTo : null,
            ),
          ),
          Positioned.fromRect(
            rect: frame.rect,
            child: SleepThought(
              shown: asleep,
              bear: _cradle ? CradleScene.bear : null,
              wall: _cradle ? CradleScene.wall() : null,
            ),
          ),
          // Секунды до сна — на одеяле, пока мишка засыпает (заказчик 25.09).
          Positioned.fromRect(
            rect: frame.rect,
            child: SleepCountdown(
              shown: asleep,
              spotAt: _cradle ? CradleScene.countdownSpot : null,
            ),
          ),
        ],
        // Погладить (КП 7.6) ловится самым нижним слоем, а не самим
        // мишкой. Мишка лежит между двумя слоями мест, и будь тап на нём —
        // он перехватывал бы касания по дальним вещам, которые рисуются
        // под ним. Внизу же он проигрывает всему, что выше: сначала вещи,
        // и только если тапнули мимо — поглаживание.
        // В ванной тап «Любовь» и монеты не прибавляет (проверка 17.11 —
        // тогда мишки там не было). С 01.12 мишка стоит на коврике, но
        // ⚠ ждёт согласования: включать ли поглаживание в ванной (сервер
        // `record_care('pet')`) — вопрос заказчику; до его «да» — как было.
        // В игровой мишка ловит нажатие сам и только по своей фигуре
        // (U-22, заказчик 06.12): тап мимо него — по пустой стене, полу,
        // мебели рядом — мишка не гладит.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: room == RoomKind.bath || room == RoomKind.nursery
                ? null
                : onPet,
          ),
        ),
        // Ванная (заказчик 01.12): мишка стоит на коврике, по «Искупаться» —
        // пар, ванна с пеной, брызги, пузыри, отряхивание ([BathScene]).
        // Тап по самому мишке — только его реакция на касание (риг), без
        // «Любви» и монет (⚠ см. выше).
        // Новорождённый — [BathBaby]: сидит на коврике (заказчик 06.12: мишка
        // не лежит на полу нигде), по «Подгузнику» — смена под облачком
        // пара. Малыш стадии 2 сидит там же, но в [BathScene] (заказчик
        // 12.12: «Да, делай купание малыша»): по «Искупаться» — его купание,
        // риг в ванне ×0,8 ([BabyBody.headScale]). Смена вида — затуханием,
        // как в игровой и на кухне (1 → 2 в ванной — тоже затуханием: это
        // уже разные сцены).
        //
        // Ванна закрыта шторкой (заказчик 03.12: «ванная сама чем-то
        // перекрыта, чтобы сразу не было видно пены»): слои ванной с
        // закрытой шторкой лежат всегда — под малышом, под спящим «в другой
        // комнате» и под сценой купания (та рисует свои слои поверх и
        // открывает свою шторку); пока сцены меняются затуханием, ванна с
        // пеной сквозь них не просвечивает.
        // ⚠ ждёт согласования: стены и пол ванной на выбор — вместе с
        // 3D-ванной (`bath_layers.dart`); пока вид по умолчанию.
        if (room == RoomKind.bath)
          Positioned.fill(child: BathRoomLayers(frame: frame.rect)),
        if (room == RoomKind.bath && !asleep && !furnishing)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: look == BabyLook.newborn
                  ? BathBaby(
                      key: ValueKey('bath-baby-${hero.name}'),
                      skin: hero,
                      look: look,
                      frame: frame,
                      cue: faceCue,
                      mood: mood,
                      trait: controller.state.trait,
                      topReserve:
                          _headerBottom(context, frame.scene.width) +
                          14 +
                          CareStatsPanel.height,
                      diaper: diaperRun,
                      onDiaperChanged: onDiaperChanged,
                      onDiaperDone: onDiaperDone,
                      onDiaperAbort: onDiaperAborted,
                      onDone: onBearDone,
                    )
                  : BathScene(
                      key: ValueKey(
                        look.isBaby ? 'bath-baby-2-${hero.name}' : 'bath-child',
                      ),
                      babyLook: look.isBaby ? look : null,
                      tubScale: look.isBaby ? BabyBody.headScale : 1,
                      frame: frame,
                      cue: faceCue,
                      mood: mood,
                      trait: controller.state.trait,
                      skin: controller.state.skin,
                      // стоит на коврике ростом «ребёнка» по герою и стадии
                      // (как в игровой; мальчик — по стадиям, 08.12)
                      grownScale: grownK,
                      // из игровой — доезжает с её места (п. 33)
                      enterFrom: cameFrom == RoomKind.nursery
                          ? RoomFrame.of(
                              frame.scene,
                              RoomKind.nursery,
                              tablet: frame.tablet,
                            ).grownBearBox(grownK)
                          : null,
                      run: bathRun,
                      potty: pottyRun,
                      onPottyCredit: onPottyCredit,
                      onPottyDone: onPottyDone,
                      toilet: toiletRun,
                      onToiletCredit: onToiletCredit,
                      onToiletDone: onToiletDone,
                      onSoaked: onBathSoaked,
                      onWashed: onBathWashed,
                      onAbort: onBathAborted,
                      onDone: onBearDone,
                    ),
            ),
          ),
        // Мишка на кухне — над слоем «погладить», чтобы палец доходил до
        // него самого: тап — реакция на касание, ведёт по голове — ласка,
        // по животу — щекотка (заказчик 27.09: «включи поглаживание на
        // кухне»). Рисуется он по-прежнему под местами и блюдами.
        if (room == RoomKind.kitchen && _kitchenBearShown)
          Positioned.fromRect(
            rect: frame.rect,
            child: IgnorePointer(
              ignoring: asleep,
              child: AnimatedOpacity(
                opacity: asleep ? 0 : 1,
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOut,
                // С 27.09 на кухне тот же анимированный мишка, что в
                // игровой (заказчик: «переноси мишку на кухню»; ножки под
                // столом убраны — наши скрыты скатертью).
                // Малыш стадий 1–2 — за тем же столом, мельче; у
                // новорождённого — бутылочка. Смена вида — затуханием.
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: look.isBaby || probe.isNotEmpty
                      ? KitchenBaby(
                          key: ValueKey('kitchen-baby-${hero.name}'),
                          skin: hero,
                          cue: faceCue,
                          mood: mood,
                          trait: _kitchenTrait(controller.state.trait),
                          newborn: newborn,
                          meal: meal,
                          pet: pets,
                          refuse: refusals,
                          bottle: bottles,
                          onTap: controller.petBear,
                          onAte: onAte,
                          onBottleAway: onBottleAway,
                          onBottleDone: onBottleDone,
                          onDone: onBearDone,
                          probe: probe == 'check' ? probe : '',
                        )
                      : KitchenBear(
                          key: const ValueKey('kitchen-child'),
                          cue: faceCue,
                          mood: mood,
                          skin: controller.state.skin,
                          trait: _kitchenTrait(controller.state.trait),
                          meal: meal,
                          pet: pets,
                          refuse: refusals,
                          onTap: controller.petBear,
                          onAte: onAte,
                          onDone: onBearDone,
                        ),
                ),
              ),
            ),
          ),
        // Дальние места — под мишкой: он стоит на трети глубины комнаты,
        // и кроватка у задней стены должна быть за ним, а не поперёк него.
        // Оба слоя мест лежат ровно в кадре комнаты: их координаты —
        // доли кадра, а не экрана.
        Positioned.fromRect(
          rect: frame.rect,
          child: RoomSlotLayer(
            game: game,
            room: room,
            depth: SlotDepth.behind,
            hint: slotHints,
            picked: picked,
            visibleBottom: slotBottom,
            onTapItem: (slot, _) => onSlotTap(slot),
            onTapEmpty: onSlotTap,
            play: room == RoomKind.nursery ? play : null,
          ),
        ),
        // Прежний мишка полосами (`BearView`, старый файл `bear_main.riv`)
        // убран 12.12: у кухни и спальни мишка «в картинке» (`bearInArt`),
        // полос не было ни одной — живой мишка там свой (`KitchenBear`,
        // `BedroomScene`).
        // ⚠ Проверка файла аниматора (заказчик 26.09: «ставь в игровую на
        // проверку»): Rive-мишка (`bearAsset`) — живой покой, касания —
        // выражения по кругу, «Игра» — смех.
        // Не финальный: действий ухода в файле нет.
        // Анимация роста (макет): тёплый свет за мишкой. Слой стоит всегда,
        // пока стоит мишка, — вне сцены пустой (мишка не пересоздаётся).
        if (room == RoomKind.nursery && !asleep && !furnishing)
          Positioned.fill(
            child: GrowthGlowLayer(director: growth, box: growthBox),
          ),
        if (room == RoomKind.nursery && !asleep && !furnishing)
          // Малыш стадий 1–2 ([NurseryBaby]) или «ребёнок»; смена вида —
          // затуханием 300 мс (новая голова успевает загрузиться; с
          // «уменьшить движение» в сцене роста — 0,5 с). Новорождённый и
          // малыш сидят одинаково — один экземпляр (ключ без стадии):
          // меняется только настроение головы, двух одинаковых фигур в
          // затухании нет.
          // Анимация роста двигает весь слой ([GrowthBearMotion]): дрожь,
          // рост к вспышке, «пружинка», подскоки — вокруг стоп.
          Positioned.fill(
            child: GrowthBearMotion(
              director: growth,
              pivot: growthBox.bottomCenter,
              // рост того вида, что на сцене: «ребёнок» мельче (07.12),
              // мальчик — по стадии (08.12)
              height: look.isBaby
                  ? frame.bearHeight
                  : frame.grownBearHeight(grownK),
              resize: growthResize,
              // «Поиграть»: два подскока в «Смехе» (у «ребёнка»).
              child: PlayBearMotion(
                director: play,
                height: look.isBaby
                    ? frame.bearHeight
                    : frame.grownBearHeight(grownK),
                child: AnimatedSwitcher(
                  duration: Duration(
                    milliseconds: growth.visible && growth.reduced ? 500 : 300,
                  ),
                  child: look.isBaby || probe.isNotEmpty
                      ? NurseryBaby(
                          key: ValueKey('nursery-baby-${hero.name}-$probe'),
                          skin: hero,
                          look: look.isBaby ? look : BabyLook.sitting,
                          frame: frame,
                          cue: faceCue,
                          trait: controller.state.trait,
                          mood: mood,
                          onTap: controller.petBear,
                          onDone: onBearDone,
                          holdStill: growth.busy || lessonHold || playing,
                          probe: probe,
                        )
                      : Stack(
                          key: const ValueKey('nursery-child'),
                          children: [
                            // Мельче общего роста, стопы на прежней линии:
                            // по стадиям 0,80 / 0,88 / 0,95 — мальчик с
                            // 08.12, девочка так же с 12.12 ([grownBearScale]).
                            Positioned.fromRect(
                              rect: frame.grownBearBox(grownK),
                              // Из ванной — доезжает с её места (п. 33).
                              child: RoomEnterGlide(
                                from: cameFrom == RoomKind.bath
                                    ? RoomFrame.of(
                                        frame.scene,
                                        RoomKind.bath,
                                        tablet: frame.tablet,
                                      ).grownBearBox(grownK)
                                    : null,
                                to: frame.grownBearBox(grownK),
                                // Без приветственной эмоции при входе (заказчик
                                // 26.09): мишка просто стоит и дышит.
                                child: RiveBearTrial(
                                  cue: faceCue,
                                  trait: controller.state.trait,
                                  mood: mood,
                                  skin: controller.state.skin,
                                  // в сцене роста, на уроке и в игре — без
                                  // своих разбивок и эмоций
                                  holdStill:
                                      growth.busy || lessonHold || playing,
                                  arms: growthArms,
                                  onTap: controller.petBear,
                                  onDone: onBearDone,
                                  // только по фигуре (U-22)
                                  hitFigureOnly: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        // Облачко-реплика слева от мишки, у окна, на уровне головы
        // (заказчик 10.10): над головой оно закрывало картины на стене.
        if (showBubble &&
            room == RoomKind.nursery &&
            !asleep &&
            !furnishing &&
            probe.isEmpty)
          // В сцене роста обычное облачко прячется (под затемнением), его
          // место занимает облачко сцены — над затемнением ([GrowthOverlay]).
          _bubble(
            context,
            frame,
            look,
            grownScale: grownK,
            hidden: growth.visible || playing,
          ),
        // Ближние места — поверх мишки. Слой занимает только площадь мест,
        // остальное прозрачно для касаний: погладить мишку по-прежнему
        // можно где угодно.
        Positioned.fromRect(
          rect: frame.rect,
          child: RoomSlotLayer(
            game: game,
            room: room,
            hint: slotHints,
            picked: picked,
            visibleBottom: slotBottom,
            onTapItem: (slot, _) => onSlotTap(slot),
            onTapEmpty: onSlotTap,
            play: room == RoomKind.nursery ? play : null,
          ),
        ),
        // Действия стоят в самой комнате, а не открываются поверх неё:
        // решение заказчика 20.09. На кухне это выбор еды, в ванной — что
        // именно делаем с гигиеной.
        // Справа оставлено место под лапу: она круглая, стоит в углу и
        // занимает 86 пикселей от края. Раньше здесь было 100, и кнопка
        // «Приготовить» подходила к ней вплотную — заказчик 20.09 прочитал
        // это как наложение.
        // Готовые блюда дугой на столе (заказчик 24.09): появляются и
        // уходят по кнопке «Готовые блюда». Лежат поверх мишки целиком:
        // на лету блюдо может пройти по нему, но ничем не срезается
        // (заказчик 24.09: «никаких масок»). Касания ловятся в полосе
        // стола — мимо неё мишку по-прежнему можно погладить.
        if (room == RoomKind.kitchen)
          Positioned.fromRect(
            rect: frame.rect,
            child: AnimatedOpacity(
              opacity: dishesShown ? 1 : 0,
              duration: const Duration(milliseconds: 260),
              child: DishPlates(
                arc: dishArc,
                dishes: dishes,
                shown: dishesShown,
                // Блюдо, которое мишка просит, — с сердечком на табло.
                board: (l10n, dish) =>
                    dishBoard(l10n, dish, favourite: craving),
              ),
            ),
          ),
        if (room == RoomKind.kitchen && dishesShown)
          Positioned.fromRect(
            rect: frame.rect,
            child: DishCarousel(
              arc: dishArc,
              dishes: dishes,
              spinTo: craving,
              onBuy: onBuyDish,
              onTapElsewhere: onPet,
              onClose: onHideDishes,
              onGapTouch: onServeNext,
            ),
          ),
        // Рецепты — на той же дуге стола, что готовые блюда; нажали на
        // рецепт перед мишкой — начинается готовка.
        if (room == RoomKind.kitchen && recipesShown) ...[
          Positioned.fromRect(
            rect: frame.rect,
            child: DishPlates<Recipe>(
              arc: recipeArc,
              dishes: FoodCatalog.recipes,
              board: recipeBoard,
              tag: 'recipe',
            ),
          ),
          Positioned.fromRect(
            rect: frame.rect,
            child: DishCarousel<Recipe>(
              arc: recipeArc,
              dishes: FoodCatalog.recipes,
              onBuy: onStartCooking,
              onTapElsewhere: onPet,
              onClose: onHideRecipes,
              closeLabel: context.l10n.cookClose,
              tag: 'recipe',
            ),
          ),
        ],
        // Готовка: стол пустой, продукты под столом, блюдо появится на
        // столе, когда всё собрано.
        if (room == RoomKind.kitchen && cooking != null)
          Positioned.fill(
            child: KitchenCooking(
              key: ValueKey('cook-$cookRun'),
              frame: frame.rect,
              recipe: cooking!,
              onClose: cookCallbacks.onClose,
              onWrong: cookCallbacks.onWrong,
              onCooked: cookCallbacks.onCooked,
              onServe: cookCallbacks.onServe,
              onEaten: cookCallbacks.onEaten,
              onFinished: cookCallbacks.onFinished,
              // ряд продуктов не заходит на лапу (U-27)
              keepClear: PawZone.rect(frame.scene, lift: navLift),
            ),
          ),
        // Подсказка от характера (КП 8.1) — над кнопками, пока на столе
        // готовые блюда: какое из любимых мишке сейчас хочется.
        if (room == RoomKind.kitchen && !asleep && !newborn)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: 34 + 44 + 12 + navLift,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: switch (dishesShown ? craving : null) {
                  final dish? => KitchenHint(
                    key: ValueKey('kitchen-hint-$dish'),
                    text:
                        cravingText(
                          context.l10n,
                          controller.state.trait,
                          dish,
                        ) ??
                        '',
                  ),
                  null => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        // «Я сыт!» (КП 6.4; макет 12.12, вариант А): облачко слева от
        // головы, у окна, хвостик к голове — как в игровой (CLAUDE.md,
        // «Главный экран»). Касаний не ловит; лапу и кнопки не закрывает.
        if (room == RoomKind.kitchen && !asleep && !furnishing)
          _kitchenBubble(context, frame, look.isBaby || probe.isNotEmpty),
        if (room == RoomKind.kitchen && !asleep)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: 34 + navLift,
            child: _KitchenMenu(
              onBottle: newborn ? onBottle : null,
              dishesShown: dishesShown,
              onToggleDishes: onToggleDishes,
              cookShown: recipesShown || cooking != null,
              onToggleCook: onToggleRecipes,
            ),
          ),
        // В спальне — «Уложить спать» на ковре, там, где заказчик 22.09
        // обвёл на скрине. Когда уснул, на её месте — «Разбудить», а выше
        // над ней «Давай проснёмся вместе»: на какое время будильник.
        if (room == RoomKind.bedroom)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: 34 + navLift,
            child: _BedroomMenu(
              asleep: asleep,
              onPutToBed: onPutToBed,
              onWake: onWake,
            ),
          ),
        if (room == RoomKind.bedroom && asleep)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: 34 + 44 + 12 + navLift,
            child: _WakeMenu(alarm: alarm, onPickAlarm: onPickAlarm),
          ),
        if (room == RoomKind.bath && !asleep)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: 34 + navLift,
            child: _BathMenu(
              buttons: bathButtons(buttons, hero: hero),
              onWash: onWash,
              washing: bathing,
              onDiaper: onDiaper,
              changing: changing,
              onPotty: onPotty,
              potting: potting,
              onToilet: onToilet,
              toileting: toileting,
            ),
          ),
        // Игровая — «Поиграть» (заказчик 12.12): слева внизу, как
        // «Искупаться» в ванной и «Уложить спать» в спальне; на телефоне —
        // под лентой эмоций, слева от лапы, на планшете — над лентой (там
        // она в нижнем ряду). Лапу и ленту не закрывает. Новорождённому
        // кнопки нет (`act_play` — со стадии 2, как «Искупаться», U-48). Пока
        // открыт магазин или урок, идёт сцена роста — кнопка гаснет.
        if (room == RoomKind.nursery &&
            !asleep &&
            !furnishing &&
            !newborn &&
            probe.isEmpty)
          Positioned(
            left: 16,
            right: _pawSpace,
            bottom: tablet
                ? stripBottom + EmotionTestStrip.height + 8
                : 34 + navLift,
            child: _NurseryMenu(
              shown: !shopLift && !lessonOpen && !growth.visible,
              playing: playing,
              onPlay: onPlay,
            ),
          ),
        // ⚠ Проверка показателей живого мишки — снять перед публикацией
        // вместе с лентой. Заказчик 15.12 (п. 22): столбиком справа, ниже
        // полки — от [_statsPanelTop] кадра; на низком экране столбик
        // уменьшается, чтобы не уйти ниже [_statsPanelBottom] (стык стены с
        // полом). Пока открыты магазин, урок или идёт сцена роста — нет.
        if (kShowStatsTestPanel &&
            room == RoomKind.nursery &&
            !asleep &&
            !furnishing &&
            !shopLift &&
            !lessonOpen &&
            !growth.visible)
          Positioned(
            right: 10,
            top: frame.rect.top + _statsPanelTop * frame.rect.height,
            height: math.min(
              StatsTestPanel.height,
              (_statsPanelBottom - _statsPanelTop) * frame.rect.height,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topRight,
              child: StatsTestPanel(controller: controller),
            ),
          ),
        // ⚠ Проверочная лента всех 33 эмоций под мишкой — снять перед
        // публикацией (заказчик 30.09: пронумеровать, подписать, листать
        // влево-вправо — для заказчицы). Стоит над лапой в углу.
        // ⚠ Макет анимации роста (ТЗ 5.6): затемнение, свет, вспышка,
        // конфетти и карточка — над комнатой и мишкой, под лентой эмоций и
        // лапой (их не закрывает ничто). Вне сцены — пусто.
        if (room == RoomKind.nursery && !asleep && !furnishing)
          Positioned.fill(
            child: GrowthOverlay(
              director: growth,
              box: growthBox,
              cardBottom: stripBottom + EmotionTestStrip.height + 10,
              cardTop:
                  _headerBottom(context, frame.scene.width) +
                  14 +
                  CareStatsPanel.height,
              bubble: showBubble && probe.isEmpty
                  ? _bubble(
                      context,
                      frame,
                      look,
                      grownScale: grownK,
                      scene: true,
                    )
                  : null,
              card: growth.steps.isEmpty ? null : _growthCard(context, hero),
            ),
          ),
        if (room == RoomKind.nursery && !asleep && !furnishing)
          Positioned(
            left: 0,
            right: tablet ? _pawSpace : 0,
            bottom: stripBottom,
            // Пока идёт сцена роста, плитки ждут: касание ленты пропускает
            // сцену (на карточке — закрывает её).
            //
            // Комната поднимается над листом урока, а лента — нет: гаснет
            // на своём месте над лапой, и лист её накрывает (U-33).
            child: LessonLiftSteady(
              child: _GrowthGate(
                director: growth,
                child: IgnorePointer(
                  ignoring: !stripShown || playing,
                  child: AnimatedOpacity(
                    opacity: stripShown ? 1 : 0,
                    duration: const Duration(milliseconds: 250),
                    child: EmotionTestStrip(
                      cue: faceCue,
                      skin: controller.state.skin,
                      serverStage: controller.state.stage,
                      growth: growth,
                      onGrow: onGrowTest,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Мишка спит, а мы в другой комнате (заказчик 26.09): посередине —
        // «Мишка спит»: разбудить и позвать сюда или оставить спать.
        if (asleep && room != RoomKind.bedroom && !furnishing)
          Positioned.fill(
            child: Align(
              alignment: const Alignment(0, 0.15),
              // «Сон» в карточке следует за показателем сам, без
              // перестройки всего экрана ([_BearScreen]).
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => SleepingElsewhere(
                  room: room,
                  sleep: controller.stats.sleep,
                  girl: faceCue.heroOr(controller.state.skin) == BearSkin.girl,
                  onWake: onWake,
                  onLetSleep: () => onRoomChanged(RoomKind.bedroom),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Облачко-реплика: слева от капюшона, между низом картин и спинкой
  /// кресла, правым краем к голове, хвостик — к уху.
  ///
  /// Меры — доли роста мишки от его макушки и середины, снятые с силуэта
  /// мишки в игровой: у макушки капюшон узкий (до 0,11 роста от середины
  /// на высоте облачка), у ушей — 0,19, у щёк — 0,22. Картины кончаются
  /// чуть выше макушки, спинка кресла начинается на четверти роста.
  /// Поэтому на любом экране облачко встаёт на то же место относительно
  /// головы и не залезает ни на картины, ни на кресло, ни на кольца и
  /// кнопки.
  ///
  /// [hidden] — в сцене роста обычное облачко тает и молчит (новых поводов
  /// не берёт); [scene] — облачко самой сцены «Смотри, я подрос!» над её
  /// затемнением, на том же месте, касаний не ловит.
  Widget _bubble(
    BuildContext context,
    RoomFrame frame,
    BabyLook look, {
    required double grownScale,
    bool hidden = false,
    bool scene = false,
  }) {
    final spot = speechBubbleSpot(frame, look, grownScale: grownScale);
    final left = MediaQuery.paddingOf(context).left + 8;
    final top = spot.top;
    final width = math.max(96.0, spot.right - left);
    final to = spot.tail;
    final tail = Offset(to.dx - (left + width), to.dy - top);
    final bubble = Align(
      alignment: Alignment.topRight,
      // Облачко слушает контроллер само: повод, просьба и настроение
      // проверяются каждую секунду, как раньше, но без перестройки всего
      // экрана ([_BearScreen]).
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => PetSpeechBubble(
          key: scene ? ValueKey('growth-bubble-${growth.serial}') : null,
          mood: mood,
          forgotten: !scene && forgotten,
          cue: hidden ? null : controller.phraseCue,
          initiative: scene ? null : controller.initiative,
          // зовёт снова по характеру: активный — раз в 3 мин, замкнутый — в 20
          // (КП 7.4, `BearInitiativePolicy.cooldownFor`)
          initiativeEvery: scene ? null : controller.initiativeCooldown,
          language: language,
          // облачко сцены — от лица героя на экране (плитка «Мальчик /
          // Девочка» учитывается, как в карточке)
          girl:
              (scene
                  ? faceCue.heroOr(controller.state.skin)
                  : controller.state.skin) ==
              BearSkin.girl,
          // «Я скучал» — только после долгого перерыва (U-42)
          afterBreak: game.longBreak,
          onTap: scene ? null : onAcceptInitiative,
          tailTo: tail,
        ),
      ),
    );
    return Positioned(
      left: left,
      top: top,
      width: width,
      child: scene
          ? IgnorePointer(child: bubble)
          : IgnorePointer(
              ignoring: hidden,
              child: AnimatedOpacity(
                opacity: hidden ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                child: bubble,
              ),
            ),
    );
  }

  /// Облачко «Я сыт!» на кухне ([kitchenFullBubble]). Реплика — от лица
  /// героя на экране (у девочки — «сыта»), рецепту — своя.
  Widget _kitchenBubble(BuildContext context, RoomFrame frame, bool baby) {
    final girl = faceCue.heroOr(controller.state.skin) == BearSkin.girl;
    final l10n = context.l10n;
    return kitchenFullBubble(
      frame: frame,
      baby: baby,
      leftInset: MediaQuery.paddingOf(context).left,
      serial: fullRefusals,
      text: fullCook
          ? (girl ? l10n.kitchenFullCookGirl : l10n.kitchenFullCook)
          : (girl ? l10n.kitchenFullDishGirl : l10n.kitchenFullDish),
    );
  }

  /// Карточка после роста: стадия, что открылось, рост, монеты (если
  /// сервер прислал), «Поделиться» и «Ура!».
  Widget _growthCard(BuildContext context, BearSkin hero) {
    final steps = growth.steps;
    final last = steps.last.to;
    return GrowthCard(
      name: petDisplayName(context.l10n, game.profile.name),
      // имя по умолчанию «Мой малыш» — глагол по нему: «Мой малыш подрос!»
      // и у девочки (не «Мой малыш подросла!»)
      girl: girlVerb(hero, game.profile.name),
      girlStage: hero == BearSkin.girl,
      steps: steps,
      heightCm: game.profile.heightAt(last),
      coins: StageRewards.total(steps),
      onShare: () {
        growth.close();
        showShareCard(context, game: game, stage: last, grown: true);
      },
      onHooray: growth.close,
    );
  }

  /// Сколько места вдоль правого края держим свободным под лапу.
  static const double _pawSpace = 112;

  /// ⚠ Проверочная панель показателей (п. 22, 15.12): верх столбика — доля
  /// кадра игровой ниже места полки справа (низ полки — 0,306 кадра), низ —
  /// не ниже стыка стены с полом (`floorLine` 0,525) с запасом.
  static const double _statsPanelTop = 0.36;
  static const double _statsPanelBottom = 0.52;

  /// Низ проверочной ленты эмоций от низа экрана: на телефоне — над лапой
  /// (и над панелью навигации планшета), на планшете — в нижнем ряду, над
  /// полосой «домой».
  static double stripBottomOf(BuildContext context, {required bool tablet}) =>
      tablet
      ? math.max(
          _stripBottomTablet,
          MediaQuery.viewPaddingOf(context).bottom + 4,
        )
      : _stripBottom + TabletScale.bottomLift(context);

  /// Верх проверочной ленты эмоций от низа экрана — выше него раскрывается
  /// меню лапы (U-13).
  static double stripTopOf(BuildContext context) =>
      stripBottomOf(context, tablet: TabletScale.isTablet(context)) +
      EmotionTestStrip.height;

  /// Низ проверочной ленты эмоций: над лапой в правом нижнем углу. Числа
  /// — в [HomeZones]: по ним окна знают, докуда им можно опускаться (U-11).
  static const double _stripBottom = HomeZones.stripBottomPhone;

  /// Он же на планшете: лента слева от лапы, вровень с ней (согласовано
  /// заказчиком 01.12, см. [_build]).
  static const double _stripBottomTablet = HomeZones.stripBottomTablet;

  /// Мишка на кухне. Был спрятан 30.09 («пока не отработаем игровую
  /// комнату»), вернулся 10.10 — тот же Rive-мишка, что в игровой
  /// (заказчик: «нынешнего мишку на кухню… лапки на столе»).
  static const bool _kitchenBearShown = true;
}

/// Лента эмоций во время сцены роста: плитки и поглаживание ждут её
/// конца (план 05.12, «Правила»), касание ленты пропускает сцену, на
/// карточке — закрывает её. Обёртка стоит всегда — лента не пересоздаётся.
class _GrowthGate extends StatelessWidget {
  const _GrowthGate({required this.director, required this.child});

  final GrowthDirector director;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: director.revision,
      child: child,
      builder: (context, _, child) {
        final busy = director.busy;
        return GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onTap: busy ? director.tap : null,
          child: AbsorbPointer(absorbing: busy, child: child),
        );
      },
    );
  }
}

/// Ряд кнопок комнаты вдоль нижнего края.
///
/// Кнопки стоят в строку, как на макете, и вместе уменьшаются, если в
/// отведённую полосу не помещаются: справа в углу лапа, и подходить к ней
/// вплотную нельзя — заказчик 20.09 прочитал это как наложение. Перенос на
/// вторую строку здесь хуже уменьшения: ряд тогда лезет вверх на мишку.
class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

/// Кнопка спальни: уложить спать — или, если уже спит, разбудить.
class _BedroomMenu extends StatelessWidget {
  const _BedroomMenu({
    required this.asleep,
    required this.onPutToBed,
    required this.onWake,
  });

  final bool asleep;
  final VoidCallback onPutToBed;
  final VoidCallback onWake;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ActionRow(
      children: [
        if (asleep)
          _Pill(
            label: l10n.bedroomActionWake,
            icon: Icons.wb_sunny_outlined,
            onTap: onWake,
          )
        else
          _Pill(
            label: l10n.bedroomActionSleep,
            icon: Icons.bedtime_outlined,
            onTap: onPutToBed,
          ),
      ],
    );
  }
}

/// Кнопка ванной: «Искупаться» — или у новорождённого «Подгузник».
///
/// Заказчик 06.12: «В туалет» спрятана — туалета в ТЗ нет, кнопка только
/// отвечала «скоро» (U-26); у новорождённого «Искупаться» спрятана — по ТЗ
/// 5 купания на стадии 1 нет, кнопка только отказывала (U-48). У него в
/// ванной одна кнопка — «Подгузник».
class _BathMenu extends StatelessWidget {
  const _BathMenu({
    required this.buttons,
    required this.onWash,
    this.washing = false,
    required this.onDiaper,
    this.changing = false,
    this.onPotty,
    this.potting = false,
    this.onToilet,
    this.toileting = false,
  });

  /// Какие кнопки стоят ([bathButtons]).
  final List<BathButton> buttons;

  final VoidCallback onWash;

  /// Купание идёт: «Искупаться» залита зелёным и не нажимается.
  final bool washing;

  /// Новорождённому — подгузник вместо купания (КП 5).
  final VoidCallback onDiaper;

  /// Смена подгузника идёт: «Подгузник» залита зелёным и не нажимается.
  final bool changing;

  /// «Горшок» малышу стадии 2 (п. 26); пока сценка идёт — залита зелёным.
  final VoidCallback? onPotty;
  final bool potting;

  /// «В туалет» мальчику стадий 3–5 (п. 29); пока сценка идёт — залита
  /// зелёным.
  final VoidCallback? onToilet;
  final bool toileting;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _ActionRow(
      children: [
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          switch (button) {
            BathButton.diaper => _Pill(
              key: const ValueKey('bath-diaper'),
              label: l10n.bathActionDiaper,
              icon: Icons.baby_changing_station_outlined,
              selected: changing,
              onTap: changing ? null : onDiaper,
            ),
            BathButton.wash => _Pill(
              key: const ValueKey('bath-wash'),
              label: l10n.bathActionWash,
              icon: Icons.bathtub_outlined,
              selected: washing,
              onTap: washing ? null : onWash,
            ),
            BathButton.potty => _Pill(
              key: const ValueKey('bath-potty'),
              label: l10n.bathActionPotty,
              icon: Icons.child_care_outlined,
              selected: potting,
              onTap: potting ? null : onPotty,
            ),
            BathButton.toilet => _Pill(
              key: const ValueKey('bath-toilet-button'),
              label: l10n.bathActionToilet,
              icon: Icons.wc_rounded,
              selected: toileting,
              onTap: toileting ? null : onToilet,
            ),
          },
        ],
      ],
    );
  }
}

/// Кнопка игровой: «Поиграть» (КП 4.3, 6.4; заказчик 12.12). Пока игра
/// идёт — залита зелёным и не нажимается, как «Искупаться».
class _NurseryMenu extends StatelessWidget {
  const _NurseryMenu({
    required this.shown,
    required this.playing,
    required this.onPlay,
  });

  /// Видна ли: гаснет, пока открыт магазин или урок, идёт сцена роста.
  final bool shown;

  /// Игра идёт.
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: _ActionRow(
          children: [
            _Pill(
              key: const ValueKey('nursery-play'),
              label: context.l10n.nurseryActionPlay,
              icon: Icons.sports_baseball_outlined,
              selected: playing,
              onTap: playing ? null : onPlay,
            ),
          ],
        ),
      ),
    );
  }
}

/// Кнопка уснувшей спальни: «Давай проснёмся вместе» — на какое время
/// поставить будильник. Две строки: приглашение и вопрос; когда время
/// выбрано, вместо вопроса — оно само, а тап меняет его.
class _WakeMenu extends StatelessWidget {
  const _WakeMenu({required this.alarm, required this.onPickAlarm});

  final TimeOfDay? alarm;
  final VoidCallback onPickAlarm;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final alarm = this.alarm;
    final second = alarm == null
        ? l10n.bedroomAlarmQuestion
        : l10n.bedroomAlarmSet(
            MaterialLocalizations.of(context).formatTimeOfDay(alarm),
          );

    return _ActionRow(
      children: [
        Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimens.radiusPill),
          elevation: 3,
          shadowColor: AppColors.textPrimary.withValues(alpha: 0.3),
          child: InkWell(
            onTap: onPickAlarm,
            borderRadius: BorderRadius.circular(AppDimens.radiusPill),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: AppColors.statSleep,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      alarm == null
                          ? Icons.alarm_add_outlined
                          : Icons.alarm_on_outlined,
                      size: 19,
                      color: AppColors.surface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.bedroomWakeTogether,
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        second,
                        style: text.labelMedium?.copyWith(
                          color: alarm == null
                              ? AppColors.textSecondary
                              : AppColors.sageDark,
                          fontWeight: alarm == null
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Две кнопки выбора еды, стоящие прямо на кухне.
class _KitchenMenu extends StatelessWidget {
  const _KitchenMenu({
    this.onBottle,
    required this.dishesShown,
    required this.onToggleDishes,
    required this.cookShown,
    required this.onToggleCook,
  });

  /// Новорождённому — бутылочка, и только она (КП 5). `null` — не
  /// новорождённый: готовые блюда и готовка.
  final VoidCallback? onBottle;

  final bool dishesShown;
  final VoidCallback onToggleDishes;

  /// Рецепты на столе или идёт готовка — кнопка залита зелёным.
  final bool cookShown;
  final VoidCallback onToggleCook;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return _ActionRow(
      children: [
        if (onBottle case final bottle?) ...[
          _Pill(
            key: const ValueKey('kitchen-bottle'),
            label: l10n.kitchenBottle,
            icon: Icons.local_drink_outlined,
            onTap: bottle,
          ),
          const SizedBox(width: 8),
        ],
        // Новорождённого кормят только из бутылочки (ТЗ 5; заказчик 01.10:
        // «там точно никаких рыб, брокколи — просто бутылочка»). Меню
        // остальных стадий — ⚠ ждёт решения заказчика (docs/irina-wishes.md).
        if (onBottle == null) ...[
          // Готовые блюда — прямо на стол, не в отдельный лист: нажал — блюда
          // выехали, нажал ещё раз — убрались.
          _Pill(
            label: l10n.feedTabReady,
            icon: Icons.room_service_outlined,
            selected: dishesShown,
            onTap: onToggleDishes,
          ),
          const SizedBox(width: 8),
          // «Приготовить» — тоже прямо на стол (вариант A, заказчик 24.09):
          // рецепты выезжают дугой, готовка идёт в самой кухне, без шторки.
          _Pill(
            label: l10n.feedTabCook,
            icon: Icons.soup_kitchen_outlined,
            selected: cookShown,
            onTap: onToggleCook,
          ),
        ],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData icon;

  /// `null` — не нажимается (купание уже идёт).
  final VoidCallback? onTap;

  /// Включена ли: блюда на столе — кнопка залита зелёным.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.sageDark : AppColors.surface,
      borderRadius: BorderRadius.circular(AppDimens.radiusPill),
      elevation: 3,
      shadowColor: AppColors.textPrimary.withValues(alpha: 0.3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : AppColors.sageDark,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Что делать по ходу готовки на кухне: см. [KitchenCooking].
typedef CookCallbacks = ({
  VoidCallback onClose,
  VoidCallback onWrong,
  ValueChanged<Recipe> onCooked,
  ValueChanged<Recipe> onServe,
  ValueChanged<Recipe> onEaten,
  VoidCallback onFinished,
});
