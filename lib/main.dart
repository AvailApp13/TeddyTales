import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' show RiveNative;

import 'package:flutter_localizations/flutter_localizations.dart';

import 'backend/apple_sign_in.dart';
import 'backend/bootstrap.dart';
import 'backend/store_purchases.dart';
import 'backend/supabase_store.dart';
import 'backend/email_auth.dart' show SignUpOutcome;
import 'backend/pet_snapshot.dart'
    show AccountInfo, DailyInfo, GrowthOutlook, PetSnapshot;
import 'backend/memory_store.dart';
import 'backend/progress_store.dart';
import 'backend/progress_sync.dart';
import 'bear/bear.dart';
import 'game/edu_tasks.dart';
import 'game/food.dart';
import 'game/game_calendar.dart';
import 'game/referral_info.dart';
import 'game/game_state.dart';
import 'game/growth_steps.dart' show StageRewards;
import 'game/pet_name.dart';
import 'game/pet_profile.dart';
import 'game/shop_items.dart' show ItemOverrides, ItemPrices;
import 'l10n/app_language.dart';
import 'l10n/l10n.dart';
import 'notifications/notification_service.dart';
import 'notifications/push_registration.dart';
import 'widgets/tablet_scale.dart';
import 'notifications/smart_texts.dart'
    show NotificationTexts, notificationName;
import 'alarm/wake_alarm.dart';
import 'audio/sounds.dart';
import 'game/test_stubs.dart';
import 'backend/telemetry.dart';
import 'backend/web_host.dart';
import 'game/first_run.dart';
import 'game/photo_frame.dart';
import 'game/last_visit.dart';
import 'widgets/birth_intro.dart';
import 'widgets/rename_pet_dialog.dart';
import 'screens/email_auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/loading_screen.dart';
import 'screens/sign_in_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/top_toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Ошибки — в админку (заказчик 16.12, 0046): перехват с первого кадра,
  // отправка — когда поднимется сервер. Игрок ничего не видит.
  if (!kIsWeb) Telemetry.installErrorHooks();

  // Только вертикально — на телефонах и планшетах (заказчик 10.10: лёжа
  // комната и лента эмоций разъезжаются). То же в Info.plist и манифесте
  // Android: там — до первого кадра, здесь — для самого движка. В вебе
  // повернуть вкладку браузера нельзя, там не просим.
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
  }

  // Экран загрузки — первым кадром (КП 1.1): дальше движок мишки и сервер.
  // При плохой сети это до ~3 с, если свой мишка есть в кеше (дальше
  // сервер догоняет в фоне, план 12.12), и до ~9 с без кеша, и всё это
  // время человек видит сцену с мишками и «Загружаем мишку…», а не пустой
  // экран.
  runApp(const LoadingApp());

  // Обязательно для rive >= 0.14: инициализация нативного рантайма до
  // первого мишки (экран загрузки Rive не использует).
  //
  // Обёрнуто в таймаут намеренно. В вебе рантайм подтягивает wasm с CDN
  // (jsdelivr), и если сети нет, `init()` не падает, а просто не завершается —
  // без таймаута приложение так и осталось бы на экране загрузки. КП 1.1
  // требует обратного: при отсутствии сети приложение работает офлайн. Не
  // поднялся рантайм — мишка покажет плейсхолдер, остальное живо.
  try {
    await RiveNative.init().timeout(const Duration(seconds: 5));
  } on Object catch (error, stack) {
    debugPrint('[TeddyTales] Rive runtime не инициализировался: $error');
    Telemetry.report('rive', 'RiveNative.init: $error', stack);
  }

  // Прогресс поднимается до первого кадра: показать демонстрационные
  // значения, а через секунду подменить их настоящими — значит мигнуть
  // пользователю чужими цифрами. Не вышло достучаться до сервера — идём
  // офлайн (КП 1.1), приложение открывается в любом случае.
  // Кухня из админки, сохранённая в прошлый раз, — до первого кадра игры:
  // без сети стол тот же, что был с сервера (17.12).
  await FoodCatalog.loadCached();

  final boot = await Bootstrap.start();
  if (boot.error != null) Telemetry.report('server', 'Bootstrap: ${boot.error}');
  // Устройство, «в игре», время в приложении, страна и город — в админку.
  unawaited(Telemetry.instance.attach());

  // Напоминания не обязательны для игры: не поднялись — она работает молча.
  final notifications = await NotificationService.create();

  // Звуки грузятся в фоне: игра не ждёт их, первый «блоп» — ждёт.
  Sounds.start();

  // Замедленная съёмка для проверки плавности по кадрам: сборка с
  // --dart-define=SLOW_MOTION=8 идёт в восемь раз медленнее, и моргание в
  // 90 мс раскладывается на кадры. В обычной сборке множитель 1.
  timeDilation = kSlowMotion;
  runApp(AppRoot(boot: boot, notifications: notifications));
}

/// Держит текущий запуск и перезапускает приложение при смене человека.
///
/// Вход, регистрация и выход меняют всё сразу: кабинет, кошелёк, мишку,
/// покупки. Проще и надёжнее, чем подменять каждое поле, — собрать игру
/// заново от нового снимка: ключ меняется, и всё состояние создаётся с нуля.
class AppRoot extends StatefulWidget {
  const AppRoot({
    super.key,
    required this.boot,
    this.notifications,
    this.start = Bootstrap.start,
  });

  final BootResult boot;
  final NotificationService? notifications;

  /// Запуск заново (вход, «Пропустить», выход). В тестах — подмена с
  /// задержкой вместо настоящего сервера.
  final Future<BootResult> Function({bool guest}) start;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  late BootResult _boot = widget.boot;
  int _generation = 0;

  /// Пустить сразу, минуя стартовую страницу: гость без сети.
  bool _enter = false;

  /// Перезапуск, который идёт сейчас. Пока он идёт — «Загружаем мишку…», а
  /// второе нажатие получает тот же итог (план 12.12): при медленной сети
  /// стартовая страница стояла без колеса 6–14 с, человек нажимал
  /// «Пропустить» ещё раз, и на сервере появлялся второй гость со своим
  /// мишкой.
  Future<void>? _restarting;

  Future<void> _restart({bool guest = false}) {
    final running = _restarting;
    if (running != null) return running;
    final next = _run(guest);
    setState(() {
      _restarting = next;
    });
    return next;
  }

  Future<void> _run(bool guest) async {
    try {
      final boot = await widget.start(guest: guest);
      if (!mounted) return;
      setState(() {
        _boot = boot;
        _enter = guest;
        _generation++;
      });
    } finally {
      if (mounted) {
        setState(() {
          _restarting = null;
        });
      }
    }
  }

  Future<void> _signOut() async {
    await _boot.auth?.signOut();
    // Кеш — снимок прежнего человека. Следующий, кто войдёт на этом
    // телефоне, не должен увидеть чужого мишку даже на секунду.
    final cache = _boot.cache;
    await cache?.clear();
    // И его язык не должен достаться следующему (U-01): выбор без учётки и
    // ключ прежних сборок забываем, выбор с id учётки следующему не
    // достаётся и так (`LanguageChoice`).
    if (cache != null) {
      await cache.saveSettings(
        LanguageChoice.afterSignOut(cache.loadSettings()),
      );
    }
    await _restart();
  }

  @override
  Widget build(BuildContext context) {
    return TeddyTalesApp(
      key: ValueKey(_generation),
      boot: _boot,
      notifications: widget.notifications,
      enter: _enter,
      loading: _restarting != null,
      onSignedIn: () => _restart(),
      onGuest: () => _restart(guest: true),
      onSignedOut: _signOut,
    );
  }
}

class TeddyTalesApp extends StatefulWidget {
  const TeddyTalesApp({
    super.key,
    required this.boot,
    this.notifications,
    this.enter = false,
    this.loading = false,
    this.onSignedIn,
    this.onGuest,
    this.onSignedOut,
  });

  /// С чем запустились: хранилище прогресса и состояние на момент старта.
  final BootResult boot;

  /// Пустить внутрь, даже если сессии нет (гость без сети).
  final bool enter;

  /// Идёт перезапуск (вход, «Пропустить», «Повторить», выход): на экране
  /// «Загружаем мишку…» с колесом, кнопок нет (план 12.12).
  final bool loading;

  /// Вошли по почте: перезапустить от нового кабинета.
  final Future<void> Function()? onSignedIn;

  /// «Пропустить» и способы входа, которые ещё не подключены.
  final Future<void> Function()? onGuest;

  /// Выйти из аккаунта.
  final Future<void> Function()? onSignedOut;

  /// Напоминания об уходе. `null` — механизм не поднялся.
  final NotificationService? notifications;

  @override
  State<TeddyTalesApp> createState() => _TeddyTalesAppState();
}

class _TeddyTalesAppState extends State<TeddyTalesApp> {
  static const GameCalendar _calendar = GameCalendar();

  /// Локальное затухание работает и при живом сервере — но только ради
  /// плавности: между действиями показатели должны сползать на глазах, а не
  /// прыгать раз в запрос. Истина всё равно приходит с сервера, который
  /// пересчитывает их по своим часам (КП 1.5) и присылает при каждом
  /// действии.
  late final BearController _bear = BearController(
    initialState: widget.boot.hasRealSnapshot
        ? widget.boot.snapshot.state
        : const BearState(
            stage: BearStage.growing,
            stats: BearCareStats(
              food: 60,
              hygiene: 80,
              sleep: 70,
              play: 90,
              love: 100,
            ),
          ),
    // Скорости с сервера: сон, возраст, распорядок (миграция 0016).
    decay: widget.boot.snapshot.decay ?? const BearDecayConfig(),
    // С 12.12 «Еда» живая (`kTestFood` = null, `lib/game/test_stubs.dart`).
    pinnedFood: kTestFood,
    // Склонности знака зодиака смещают характер, который считается из
    // действий (КП 7.2, 7.3). Таблица с сервера; нет сервера — не влияет.
    traitTracker: BearTraitTracker(
      zodiac: widget.boot.snapshot.profile.zodiac,
      zodiacInfluence: widget.boot.snapshot.zodiacInfluence,
    ),
  )..startDecay();

  late final GameState _game = GameState(
    bear: _bear,
    profile: _profile,
    account: widget.boot.hasRealSnapshot ? widget.boot.snapshot.account : null,
    // Пустые наборы означают, что сервера не было: тогда GameState сам
    // выдаст стартовый набор из двенадцати предметов (КП 10.8).
    owned: widget.boot.snapshot.inventory.isEmpty
        ? null
        : widget.boot.snapshot.inventory,
    placed: widget.boot.snapshot.placed.isEmpty
        ? null
        : widget.boot.snapshot.placed,
    slots: widget.boot.snapshot.slots,
  )..setEduProgress(widget.boot.snapshot.eduProgress);

  /// Мост к серверу: отправляет действия и применяет ответы (КП 1.4).
  ///
  /// Создаётся после мишки и состояния игры, потому что подписывается на
  /// оба. Работает и в офлайне: там хранилище в памяти, действия копятся в
  /// очереди и уходят, когда связь вернётся.
  late final ProgressSync _sync = ProgressSync(
    store: widget.boot.store,
    bear: _bear,
    game: _game,
    onSnapshot: (snapshot) => widget.boot.cache?.save(snapshot),
    localOnly: !widget.boot.hasSession && !widget.boot.isOnline,
    // Уровни и расстановка без связи — на телефоне, досылаются (макет
    // 12.12, п. 6); с прошлого запуска — при старте (`retry` в initState).
    outbox: widget.boot.outbox,
  );

  /// Язык: выбранный игроком этой учётки на этом телефоне, иначе выбранный
  /// им же в кабинете (на новом телефоне, после переустановки), иначе язык
  /// телефона (U-01, решение заказчика 06.12) — `LanguageChoice`. Раньше
  /// язык кабинета шёл вторым всегда, а сервер ставил всем «ru», и после
  /// «Пропустить» игра у китайского игрока становилась русской. Выбор на
  /// телефоне привязан к id игрока: после «Выйти» и входа в другую учётку
  /// он ей не достаётся.
  ///
  /// Вход гостем, регистрация, вход по почте и выход пересоздают это
  /// состояние от нового снимка (`AppRoot._restart`), так что порядок
  /// применяется и к только что полученному кабинету.
  late final LanguageChoice _languageChoice = LanguageChoice(
    settings: widget.boot.cache?.loadSettings() ?? const {},
    account: widget.boot.snapshot.account,
    playerId: widget.boot.playerId,
    phone: WidgetsBinding.instance.platformDispatcher.locale.languageCode,
    // Хранилище берётся в момент выбора: после выхода на связь мост
    // работает уже с сервером, а не с памятью (память бросает ошибку —
    // выбор остаётся неотправленным).
    saveOnServer: (locale) => _sync.store.setLocale(locale),
    // Сервер принял выбор (или выбор без учётки закреплён за ней) —
    // отметка на телефоне меняется.
    onStoredChanged: _saveSettings,
  );

  BearLanguage get _language => _languageChoice.current;

  void _setLanguage(BearLanguage value) {
    // Выбор игрока: на экран, в настройки телефона и в кабинет на сервере.
    setState(() => _languageChoice.choose(value));
    // Язык регистрации здесь не меняется: после «Выйти» приложение
    // перезапускается, и стартовая страница (и регистрация с неё) — на
    // языке телефона, выбор этой учётки следующей не достаётся (U-01).
    // Названия каналов уведомлений в настройках Android — на новом языке.
    unawaited(widget.notifications?.setLanguage(value));
    _saveSettings();
  }

  void _saveSettings() => unawaited(
    widget.boot.cache?.saveSettings({
      // Язык — только если игрок выбрал его сам (U-01), своим ключом:
      // иначе первое же переключение уведомлений закрепило бы на телефоне
      // язык, который случайно был на экране. Ключ прежних сборок — как
      // был, пока выбора нет (`LanguageChoice.toSettings`).
      ..._languageChoice.toSettings(),
      'notifications': _game.notificationSettings,
      'quiet_hours': _game.quietHours,
    }),
  );

  /// Пускать ли дальше стартовой страницы: есть сессия (человек уже
  /// входил на этом телефоне), гость или стартовая страница выключена.
  late bool _signedIn = widget.boot.hasSession || widget.enter || !kShowSignIn;

  /// Первый запуск без связи с сервером (тест 06.12, U-16): мишки ещё нет ни
  /// на сервере, ни в кеше, а показ для работы без сервера дал бы новичку
  /// чужого «подросшего» мишку. Вместо него — «Для рождения малыша нужен
  /// интернет» и «Повторить». Показ остаётся там, где им пользуются: в
  /// живом приложении заказчика (артефакт, где запросы к серверу закрыты
  /// всегда — `isArtifactPreview`) и в демо-съёмках (`kDemoDay`,
  /// `kDemoBirth`).
  ///
  /// И когда вход гостем прошёл, а мишка не загрузился (план 12.12: при
  /// медленной сети так выходило примерно в 3 случаях из 4) — раньше тут
  /// открывался тот самый показной мишка с 1250 монетами.
  bool get _needsInternet => needsInternetForBirth(
    hasRealSnapshot: widget.boot.hasRealSnapshot,
    artifact: isArtifactPreview,
    demo: kDemoDay || kDemoBirth,
  );

  /// Работаем ли с сервером. При запуске — как решил `Bootstrap`; запуск
  /// был из кеша или без сети — становится `true`, когда сервер догнал
  /// ([_goOnline]).
  late bool _online = widget.boot.isOnline;

  /// Снимок, с которым игра вышла на связь (при запуске или позже).
  PetSnapshot? _serverSnapshot;

  /// Карточка питомца. С сервера, если он ответил; иначе — прежние
  /// демонстрационные значения из макета, чтобы офлайн не выглядел пустым
  /// экраном.
  late final PetProfile _profile = widget.boot.hasRealSnapshot
      ? widget.boot.snapshot.profile
      : PetProfile(
          name: PetProfile.defaultName,
          birthAt: DateTime.now().subtract(
            _calendar.realTimePerGameMonth * 3 +
                _calendar.realTimePerGameDay * 12,
          ),
          skin: BearSkin.boy,
          coins: 1250,
        );

  /// Наблюдатель хранится полем, а не создаётся на лету: снять его можно
  /// только по той же ссылке, а неснятый переживёт экран и продолжит
  /// дёргать уничтоженный мост.
  late final _Lifecycle _lifecycle = _Lifecycle(
    onPaused: () {
      // Ушёл из игры: от этой минуты считается перерыв (U-42).
      unawaited(widget.boot.cache?.markSeen(DateTime.now()));
      _planReminders();
    },
    onResumed: () {
      _sync.retry();
      unawaited(_reconnect());
      // Выбор языка, который сервер не принял (запрос не прошёл), — ещё
      // раз (U-01). Нечего отправлять — запроса нет.
      if (_online) {
        unawaited(
          _languageChoice.syncWith(
            _game.account ?? widget.boot.snapshot.account,
          ),
        );
      }
      // Игрок открыл приложение — напоминания ему больше не нужны, он уже
      // здесь. Оставить их значит показать «малыш проголодался» человеку,
      // который в эту секунду его кормит.
      widget.notifications?.cancelAll();
    },
  );

  /// Строит расписание напоминаний от текущих показателей (КП 13.1).
  ///
  /// Момент выбран — уход в фон. Планировать на каждое действие значит
  /// перестраивать расписание десятки раз за сессию впустую: пока
  /// приложение открыто, напоминания всё равно не показываются.
  void _planReminders() {
    // Типы уведомлений могли переключить в настройках — сервер должен
    // знать, кому слать «Событие» и «Новинки магазина» (КП 13.2).
    if (_online) unawaited(_registerPush());
    final service = widget.notifications;
    if (service == null) return;

    service
      ..enabled = {
        for (final kind in NotificationKind.values)
          if (_game.isNotificationOn(kind.id)) kind.id,
      }
      ..quietHours = _game.quietHours;
    service.reschedule(
      stats: _bear.stats,
      decay: _bear.decay,
      language: _language,
      stageAt: _game.growth.nextStageAt,
      learningLeft: _game.hasLearningLeft,
      name: notificationName(
        _game.profile.name,
        _language,
        PetProfile.defaultName,
      ),
      trait: _bear.state.trait,
      giftAvailable: _game.daily.giftAvailable,
      girl: _bear.state.skin == BearSkin.girl,
    );
  }

  Timer? _reconnectTimer;

  /// Можно ли подключиться позже: запустились без сети или из кеша, но
  /// человек уже входил (есть кабинет на сервере). Гость без входа и без
  /// сети играет в памяти до перезапуска — сверять его покупки не с кем.
  /// Экран «нужен интернет» подключается сам — кнопкой «Повторить».
  bool get _canReconnect =>
      !widget.boot.isOnline &&
      widget.boot.hasSession &&
      widget.boot.auth is ProgressStore &&
      !_needsInternet;

  /// Подключиться к серверу. [loading] — запрос, начатый ещё при запуске
  /// (`BootResult.pendingLoad`): игра открылась из кеша, не дождавшись его.
  Future<void> _reconnect({Future<PetSnapshot>? loading}) async {
    if (!_canReconnect || _sync.store is! MemoryStore) return;
    final online = widget.boot.auth! as ProgressStore;
    // Снимок сервера мост применяет сам и отдаёт в кеш (onSnapshot). Пока
    // идёт одно подключение, второе (таймер, возвращение в приложение)
    // получает его итог, а не шлёт свой запрос.
    if (await _sync.reconnect(online, loading: loading)) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      final snapshot = _sync.connectedWith;
      if (mounted && snapshot != null) _goOnline(snapshot, late: true);
    }
  }

  /// Сервер на связи: включается всё, что без него не работает. При запуске
  /// с сервером — сразу; запуск был из кеша или без сети — когда сервер
  /// догнал ([late]; план 12.12). Раньше после позднего подключения цены,
  /// покупки App Store, push, удаление аккаунта и привязка почты так и
  /// оставались выключенными до перезапуска.
  void _goOnline(PetSnapshot snapshot, {required bool late}) {
    // Одно подключение могли дождаться двое (таймер и возвращение в
    // приложение) — включаем один раз.
    if (late && _online) return;
    _online = true;
    _serverSnapshot = snapshot;
    // Своё фото в рамке — этого мишки на этом телефоне (п. 24, 16.12).
    unawaited(PhotoFrame.load(_petKey));
    if (late) {
      // Рост, сон, подарок дня и задания уже применил мост (`_apply`).
      // «Гостил у бабушки» приходит только с этим ответом — показать его.
      if (snapshot.welcomeBack) _game.greetAfterBreak();
    } else {
      _game
        ..setGrowth(snapshot.growth)
        ..setAsleep(snapshot.asleep)
        ..setDaily(snapshot.daily)
        ..welcomeBack = snapshot.welcomeBack;
    }
    // Выбор этой учётки на этом телефоне, который сервер ещё не принял
    // (не было связи, запрос не прошёл), и выбор без учётки (гостем без
    // связи, прежней сборкой), если в кабинете своего нет, — в кабинет
    // (U-01). Выбор другой учётки не уходит.
    unawaited(_languageChoice.syncWith(_game.account ?? snapshot.account));
    _game.onDeleteAccount = _deleteAccount;
    _offerLinks(snapshot.account);
    _startStore();
    unawaited(_loadFoodPrices());
    unawaited(_registerPush());
    // Имя ещё не дано или модератор его отклонил — спросить, как при
    // запуске с сервером (`_askNameOnFirstRun` зовётся при перестройке).
    if (late && mounted) setState(() {});
  }

  /// Гость привязывает Apple или почту к своему же кабинету (КП 1.3).
  void _offerLinks(AccountInfo account) {
    final auth = widget.boot.auth;
    if (auth == null || !account.isAnonymous) return;
    // Гость привязывает Apple, чтобы не потерять мишку (КП 1.3). Пока
    // Apple не настроена (`kAppleSignIn`), пункта нет.
    if (appleSignInReady && !auth.hasApple) {
      _game.onLinkApple = auth.signInWithApple;
    }
    // Гость привязывает почту к своему же кабинету (КП 1.3): тот же id —
    // тот же мишка, монеты и вещи. После привязки пункты исчезают, а
    // кабинет больше не гостевой — окно выхода не пугает потерей мишки.
    _game.onLinkEmail = (email, password) async {
      final outcome = await auth.linkEmail(email, password);
      if (outcome == SignUpOutcome.signedIn) {
        final was = _game.account ?? account;
        _game
          ..onLinkEmail = null
          // Apple для не-гостя — уже отдельный вход, а не привязка.
          ..onLinkApple = null
          ..setAccount(
            AccountInfo(
              isAnonymous: false,
              email: email.trim(),
              providers: {...was.providers, 'email'},
              playerAge: was.playerAge,
              locale: was.locale,
              localeChosen: was.localeChosen,
              registeredAt: was.registeredAt,
              emailConfirmed: true,
            ),
          );
      }
      return outcome;
    };
  }

  @override
  void initState() {
    super.initState();
    // Долго ли игрока не было (U-42): «Я скучал» — только после долгого
    // перерыва. Отметка — сейчас и при каждом уходе в фон.
    final now = DateTime.now();
    _game.longBreak = isLongBreak(widget.boot.cache?.lastSeen(), now);
    unawaited(widget.boot.cache?.markSeen(now));
    // Настройки этого телефона (КП 13.2): что включено и тихие часы.
    final saved = widget.boot.cache?.loadSettings() ?? const {};
    _game
      ..restoreSettings(
        notifications: switch (saved['notifications']) {
          final Map map => {
            for (final e in map.entries)
              if (e.value is bool) e.key.toString(): e.value as bool,
          },
          _ => null,
        },
        quietHours: saved['quiet_hours'] is bool
            ? saved['quiet_hours'] as bool
            : null,
      )
      ..onSettingsChanged = _saveSettings;
    // Своё фото в рамке «мишка с сердцем» хранится только на телефоне
    // (п. 24, решение заказчика 16.12).
    unawaited(PhotoFrame.load(_petKey));
    // Обращение к полю поднимает `late final` и включает подписку на
    // действия. Без этой строки мост создался бы только при первом
    // обращении из разметки, то есть никогда.
    _sync.retry();
    // Запуск без сети у того, кто уже входил: раз в минуту и при каждом
    // возвращении в приложение пробуем выйти на сервер (проверка 17.11).
    if (_canReconnect) {
      _reconnectTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => unawaited(_reconnect()),
      );
    }
    if (!widget.boot.isOnline && kDemoDay) _demoDay();
    // Разрешение на уведомления спрашивает телефон (КП 13.1). Нет
    // сервиса или это веб — нет и вопроса «Напоминать о малыше?».
    final notifications = widget.notifications;
    // Каналы уведомлений Android называются на языке приложения, а не
    // по-русски всегда (05.12): сразу при запуске и при смене языка.
    unawaited(notifications?.setLanguage(_language));
    // «Пропустить» и регистрация по почте заводят аккаунт с языком, на
    // котором человек видит стартовую страницу (U-01).
    SupabaseStore.signUpLocale = _language.name;
    if (notifications != null && !kIsWeb) {
      _game.onAskNotifications = () async {
        final granted = await notifications.requestPermission();
        if (granted) unawaited(_registerPush());
        return granted;
      };
    }
    if (widget.boot.isOnline) {
      _goOnline(widget.boot.snapshot, late: false);
    } else if (widget.boot.pendingLoad case final loading?) {
      // Открылись из кеша, не дождавшись сервера (план 12.12): тот же
      // запрос догоняет в фоне, ответ встаёт без перезапуска.
      unawaited(_reconnect(loading: loading));
    }
    WidgetsBinding.instance.addObserver(_lifecycle);
  }

  /// Что последним отдали серверу для push — чтобы не слать то же самое
  /// при каждом уходе в фон.
  String? _pushSent;

  /// Адрес телефона для push с сервера (КП 13.1) вместе с языком и
  /// включёнными типами. Нет токена — тихо выходим: локальные напоминания
  /// работают и без него.
  Future<void> _registerPush() async {
    final token = await PushRegistration.deviceToken();
    if (token == null || !mounted) return;
    final kinds = [
      for (final kind in NotificationKind.values)
        if (_game.isNotificationOn(kind.id)) kind.id,
    ];
    final locale = _language.name;
    final offset = DateTime.now().timeZoneOffset.inMinutes;
    final quiet = _game.quietHours;
    final key = '$token|$locale|${kinds.join(',')}|$offset|$quiet';
    if (key == _pushSent) return;
    try {
      // Хранилище — у моста: после позднего подключения это уже сервер.
      await _sync.store.registerPushToken(
        token: token,
        platform: 'ios',
        locale: locale,
        kinds: kinds,
        utcOffsetMinutes: offset,
        quietHours: quiet,
      );
      _pushSent = key;
    } on Object catch (error) {
      debugPrint('Адрес для push не сохранён: $error');
    }
  }

  /// Цены блюд, награды рецептов и цены вещей из панели управления
  /// (КП 15.3, 15.4). Не пришли — остаются цены из каталога; списывает всё
  /// равно сервер.
  Future<void> _loadFoodPrices() async {
    try {
      final config = await _sync.store.config();
      FoodPrices.apply(config);
      // Порог сытости «Я сыт!» (`food_rules.refuse_at`; 0 — отказа нет).
      FoodRules.apply(config);
      ItemPrices.apply(config);
      // Скрытые вещи и показ по датам — из админки (0046).
      ItemOverrides.apply(config);
      // Кухня из админки: блюда, рецепты, продукты (0047, 17.12).
      FoodCatalog.apply(config);
      // Монеты за новую стадию — в карточке анимации роста (ТЗ 5.6).
      StageRewards.apply(config);
      BearPhrases.applyServer(config[kPhrasesKey]);
      NotificationTexts.applyServer(config[kNotificationTextsKey]);
      EduTasks.applyServer(config[kEduTasksKey]);
      if (mounted) setState(() {});
    } on Object catch (error) {
      debugPrint('Цены блюд с сервера не пришли: $error');
    }
  }

  /// Покупки за деньги (КП 11.3). Только с сервером и в приложении из
  /// магазина; пока товаров на сервере нет — «Восстановить покупки» не
  /// появляется. ⚠ Ждёт списка премиальных предметов и цен.
  StorePurchases? _purchases;

  void _startStore() {
    final store = _sync.store;
    if (kIsWeb || !_online || store is! SupabaseStore || _purchases != null) {
      return;
    }
    final purchases = StorePurchases(
      verify: store.verifyStorePurchase,
      catalog: store.storeProducts,
      onGranted: (grant) =>
          _game.applyStoreGrant(item: grant.item, balance: grant.balance),
    );
    _purchases = purchases;
    purchases.products.addListener(() {
      _game.onRestorePurchases = purchases.products.value.isEmpty
          ? null
          : purchases.restore;
    });
    unawaited(purchases.start());
  }

  bool _demoRedeemed = false;
  bool _demoRestored = false;

  /// Съёмка экранов без сервера ([kDemoDay]): примерный день игрока.
  void _demoDay() {
    const next = kDemoGiftDay;
    DailyInfo day({required bool gift}) => DailyInfo.fromJson({
      'gift': {
        'available': gift,
        // Вчера пропуск (демо): до выкупа серия с первого дня, после —
        // продолжается.
        'next_day': gift ? (_demoRestored ? next : 1) : next % 7 + 1,
        'claimed_day': gift ? next - 1 : next,
        'rewards': [20, 20, 20, 20, 20, 20, 70],
        'can_restore': gift && !_demoRestored,
        'restore_price': 30,
        if (!gift) 'last': {'day': next, 'coins': next == 7 ? 70 : 20},
      },
      'tasks': [
        {'id': 'cook', 'target': 1, 'progress': 1, 'done': true, 'reward': 15},
        {'id': 'pet', 'target': 3, 'progress': 1, 'done': false, 'reward': 10},
        {
          'id': 'meal_on_time',
          'target': 2,
          'progress': 0,
          'done': false,
          'reward': 15,
        },
      ],
      'weekly': {'days_done': 2, 'target': 5, 'reward': 50, 'claimed': false},
    });
    _game
      ..setProfile(
        _game.profile.copyWith(birthHeightCm: 15.3, birthWeightG: 184),
      )
      ..setDaily(day(gift: true))
      ..setGrowth(
        GrowthOutlook(
          progress: 0.4,
          nextStageAt: DateTime.now().add(const Duration(hours: 20)),
        ),
      )
      ..welcomeBack = true
      ..onClaimGift = () async {
        _game.setDaily(day(gift: false));
        return true;
      }
      ..onRestoreStreak = () async {
        _demoRestored = true;
        _game.setDaily(day(gift: true));
        return RestoreResult.ok;
      }
      ..onReferral = () async {
        return ReferralInfo(
          code: 'ZP65BM',
          invited: 2,
          coins: 100,
          // Страница приглашения на GitHub TeddyTales (тест 06.12, U-32).
          link: 'https://teddytales.github.io/TeddyTales/invite.html',
          canRedeem: !_demoRedeemed,
          earned: 250,
          milestones: const [
            (friends: 3, bonus: 50),
            (friends: 5, bonus: 100),
            (friends: 10, bonus: 250),
          ],
        );
      }
      ..onRedeemReferral = (code) async {
        if (code.toUpperCase() != 'E576DR') return RedeemResult.notFound;
        _demoRedeemed = true;
        return RedeemResult.ok;
      };
    // Праздник новой стадии — через полминуты после входа.
    Future<void>.delayed(const Duration(seconds: 30), () {
      if (mounted) _game.celebrateStage(BearStage.growing);
    });
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    WidgetsBinding.instance.removeObserver(_lifecycle);
    _sync.dispose();
    _purchases?.dispose();
    _game.dispose();
    _bear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TeddyTales',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Язык один на всё приложение: реплики питомца и интерфейс
      // переключаются одним значением из настроек (КП 16.1: ru/en/zh).
      locale: _language.locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      // На планшете всё крупнее (заказчик 17.11) — см. TabletScale.
      //
      // Перезапуск (план 12.12): «Загружаем мишку…» — поверх навигатора,
      // а не вместо `home`: уже открытая страница от смены `home` не
      // перестраивается. Касания до кнопок под ним не доходят.
      builder: (context, child) => TabletScale(
        child: Stack(
          fit: StackFit.expand,
          children: [
            child!,
            if (widget.loading)
              const Positioned.fill(
                child: AbsorbPointer(child: LoadingScreen()),
              ),
          ],
        ),
      ),
      home: !_signedIn
          ? _start()
          : _needsInternet
          ? LoadingScreen(onRetry: _retryBirth)
          : _home(),
    );
  }

  /// «Повторить» на экране «нужен интернет»: снова войти гостем. Удалось —
  /// приложение перезапускается от снимка сервера и малыш рождается; нет —
  /// снова тот же экран.
  Future<void> _retryBirth() async {
    final guest = widget.onGuest;
    if (guest != null) await guest();
  }

  /// Стартовая страница: Apple, Google, ниже почта (КП 1.2, 1.3).
  Widget _start() {
    return SignInScreen(
      onSignedIn: () {
        final guest = widget.onGuest;
        if (guest == null) {
          setState(() => _signedIn = true);
        } else {
          guest();
        }
      },
      onApple: appleSignInReady && widget.boot.auth != null
          ? _signInWithApple
          : null,
      onEmail: (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmailAuthScreen(
            auth: widget.boot.auth,
            onSignedIn: () async => widget.onSignedIn?.call(),
          ),
        ),
      ),
    );
  }

  /// «Войти через Apple» на стартовой странице (КП 1.3).
  Future<void> _signInWithApple(BuildContext context) async {
    final toasts = topToasts(context);
    final failed = context.l10n.signInAppleFailed;
    try {
      if (await widget.boot.auth!.signInWithApple()) {
        widget.onSignedIn?.call();
      }
    } on Object catch (error) {
      debugPrint('[TeddyTales] Apple: $error');
      toasts.show(failed);
    }
  }

  /// «Удалить аккаунт» в настройках: сервер стирает учётную запись со
  /// всем прогрессом, дальше — как выход, на стартовую страницу.
  Future<bool> _deleteAccount() async {
    try {
      await _sync.store.deleteAccount();
    } on Object catch (error) {
      debugPrint('[TeddyTales] аккаунт не удалён: $error');
      return false;
    }
    _signOut();
    return true;
  }

  /// Выход из аккаунта (КП 14.2).
  ///
  /// Напоминания снимаем обязательно. Они запланированы на часы вперёд и
  /// говорят от лица питомца — «малыш проголодался» человеку, который из
  /// аккаунта вышел, выглядит как чужое уведомление на своём телефоне.
  void _signOut() {
    widget.notifications?.cancelAll();
    // Будильник «проснёмся вместе» тоже от лица питомца — снимаем. Из
    // «Часов» Android он не снимается, это ограничение самой системы.
    _wakeAlarm.cancel();
    final out = widget.onSignedOut;
    if (out == null) {
      setState(() => _signedIn = false);
    } else {
      out();
    }
  }

  /// Будильник «проснёмся вместе»: в будильник телефона, а где его нет —
  /// уведомлением со звуком.
  late final WakeAlarm _wakeAlarm = WakeAlarm(
    fallback: widget.notifications?.scheduleWake,
    cancelFallback: widget.notifications?.cancelWake,
  );

  /// Навигатор приложения: окно имени открывается поверх любого экрана.
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

  /// Спрашивали ли имя в этот запуск. «Позже» — спросим в следующий.
  bool _askedName = false;

  /// Первый запуск: имени ещё не давали (КП 2.3).
  ///
  /// Только при связи: имя проверяет сервер по списку модератора, без него
  /// принять имя нельзя, а спрашивать и отказывать — хуже, чем подождать.
  /// Перед ним — ролик и карточка рождения (КП 2.1, 2.2).
  void _askNameOnFirstRun() {
    if (_askedName || !_signedIn) return;
    // Веб-песочница без сервера (живое приложение в панели заказчика): после
    // «Пропустить» один раз показать «Родился малыш!» с примерными данными,
    // чтобы первый запуск было видно. Имя там не спрашиваем — его проверяет
    // и сохраняет только сервер.
    if (kIsWeb && !widget.boot.isOnline && !kDemoBirth) {
      _askedName = true;
      _game
        ..onboarding.value = true
        ..firstEntry = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final context = _navigator.currentContext;
        if (context != null) {
          await showBirthIntro(context, game: _game, trait: _bear.state.trait);
        }
        _game.onboarding.value = false;
      });
      return;
    }
    // Запуск был из кеша, а сервер догнал позже (план 12.12), — решает его
    // ответ: имя дано или нет, отклонил ли его модератор.
    final snapshot = _serverSnapshot ?? widget.boot.snapshot;
    if (_online && snapshot.named && snapshot.nameRejected) {
      _askNewName();
      return;
    }
    // Карточка рождения — один раз (тест 06.12, U-08): после «Позже» в окне
    // имени малыш «рождался» при каждом запуске. Дальше — только окно
    // имени, пока имя не дано.
    final pet = _petKey;
    final cache = widget.boot.cache;
    final steps = firstRunSteps(
      online: _online,
      named: snapshot.named,
      birthSeen: cache?.birthSeen(pet) ?? false,
      movieSeen: cache?.birthMovieSeen(pet) ?? false,
    );
    if (steps.isEmpty) return;
    final birth = steps.contains(FirstRunStep.birth);
    final movie = steps.contains(FirstRunStep.movie);
    _askedName = true;
    // Остальные окна ждут конца первого запуска (см. GameState.onboarding).
    _game.onboarding.value = true;
    // Первый вход — только рождение и имя (решение 3): «Сегодня» — со
    // следующего входа.
    if (birth) _game.firstEntry = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final context = _navigator.currentContext;
        if (context == null) return;
        if (birth) {
          // Ролик рождения на весь экран, «Родился малыш!» на его золоте
          // (КП 2.1, 2.2; раскадровка 12.12), потом имя. Ролик — один раз:
          // отмечается, как только кончился. Готовых файлов пока нет —
          // заглушка с субтитрами (docs/birth-scene.md).
          await showBirthIntro(
            context,
            game: _game,
            trait: _bear.state.trait,
            movie: movie,
            onMovieEnded: () => unawaited(cache?.markBirthMovieSeen(pet)),
          );
          unawaited(cache?.markBirthSeen(pet));
          if (!context.mounted) return;
        }
        await showRenamePetDialog(
          context: context,
          current: '',
          onSubmit: _rename,
          firstRun: true,
        );
        // «Тебя пригласил друг?» само больше не открывается (заказчик
        // 06.12, решение 3): код друга вводят в «Поделиться» → «Есть код
        // друга?».
      } finally {
        _game.onboarding.value = false;
      }
    });
  }

  /// Чей мишка: по нему телефон помнит, что карточку рождения уже
  /// показывал (U-08).
  String get _petKey {
    final snapshot = _serverSnapshot ?? widget.boot.snapshot;
    final id = snapshot.petId;
    return id.isNotEmpty
        ? id
        : snapshot.profile.birthAt.toUtc().toIso8601String();
  }

  /// Модератор отклонил имя в панели (КП 15.6): сервер вернул «Мой
  /// малыш», просим придумать другое. Без видео рождения — малыш уже есть.
  void _askNewName() {
    _askedName = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final context = _navigator.currentContext;
      if (context == null) return;
      await showRenamePetDialog(
        context: context,
        current: '',
        onSubmit: _rename,
        lead: context.l10n.nameRejectedLead,
      );
    });
  }

  /// Переименовать питомца. `null` — сервер имя принял.
  ///
  /// Текст ошибки от сервера человеку не показываем: он на языке базы и
  /// говорит про `check_violation`. Здесь только разбираем, отказали нам
  /// из-за имени или не достучались вовсе, — переводит экран.
  Future<PetNameError?> _rename(String name) async {
    // С именем — язык игры (тест 06.12, U-61): проверяющий видит, что
    // «泰迪» — китайское имя, а не русское.
    final error = await _sync.rename(name, locale: _language.name);
    if (error == null) return null;

    return error.contains('check_violation') || error.contains('запрещ')
        ? PetNameError.rejected
        : PetNameError.network;
  }

  /// Демо-съёмка «Родился малыш!» ([kDemoBirth]) — уже в комнате.
  bool _demoBirthShown = false;

  Widget _home() {
    _askNameOnFirstRun();
    if (kDemoBirth && !_demoBirthShown) {
      _demoBirthShown = true;
      _game.onboarding.value = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final context = _navigator.currentContext;
        if (context != null) {
          await showBirthIntro(context, game: _game, trait: _bear.state.trait);
        }
        _game.onboarding.value = false;
      });
    }
    return HomeScreen(
      controller: _bear,
      game: _game,
      calendar: _calendar,
      language: _language,
      onLanguageChanged: _setLanguage,
      onSignOut: _signOut,
      wakeAlarm: _wakeAlarm,
      // Переименование идёт через мост: имя проверяет сервер (КП 2.3), он
      // же возвращает снимок с новым именем, и оно доезжает до всех
      // экранов разом.
      onRename: _rename,
    );
  }
}

/// Две точки, где приложение переключается между «на экране» и «в кармане».
///
/// Уход в фон — момент, когда имеет смысл строить расписание напоминаний:
/// показатели актуальны, а показывать уведомления станет кому.
///
/// Возвращение — момент, когда стоит дослать накопленное: телефон,
/// пролежавший без связи, почти всегда находит её в первые секунды после
/// разблокировки. Без этого очередь ждала бы следующего действия игрока, а
/// он мог бы и не прийти.
class _Lifecycle extends WidgetsBindingObserver {
  _Lifecycle({required this.onPaused, required this.onResumed});

  final VoidCallback onPaused;
  final VoidCallback onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        onPaused();
      case AppLifecycleState.resumed:
        onResumed();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }
}
