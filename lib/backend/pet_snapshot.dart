import '../bear/bear_rig_spec.dart';
import '../bear/bear_stats.dart';
import '../bear/bear_state.dart';
import '../bear/bear_zodiac.dart';
import '../game/pet_profile.dart';

/// Состояние игрока целиком, как его отдаёт сервер одним запросом (КП 1.4).
///
/// Разбор вынесен в отдельный класс с тестами не из любви к слоям. Это
/// граница, где данные перестают быть нашими: за ней JSON, пришедший по
/// сети, и любое поле в нём может оказаться не того типа, пустым или
/// отсутствовать — после правки схемы, после отката миграции, после сбоя.
/// Разбор, размазанный по экранам, падал бы каждый раз в новом месте.
///
/// Поэтому правило здесь одно: **ни одно отсутствующее поле не роняет
/// приложение**. Нет показателей — берём значения по умолчанию, нет
/// гардероба — мишка голый, нет прогресса обучения — он нулевой. Пустой
/// экран лучше сообщения об ошибке, а сообщение об ошибке лучше вылета.
class PetSnapshot {
  const PetSnapshot({
    required this.petId,
    required this.profile,
    required this.state,
    required this.inventory,
    required this.placed,
    required this.eduProgress,
    required this.serverTime,
    this.slots = const {},
    this.account = const AccountInfo(),
    this.named = true,
    this.nameRejected = false,
    this.inclinations = const {},
    this.growth = const GrowthOutlook(),
    this.asleep = false,
    this.rates = const {},
    this.welcomeBack = false,
    this.daily = const DailyInfo(),
  });

  /// Идентификатор питомца — с ним ходят все действия ухода и покупки.
  final String petId;

  final PetProfile profile;
  final BearState state;

  /// Что куплено (КП 10.8) и что расставлено в комнате (КП 10.7).
  final Set<String> inventory;
  final Set<String> placed;

  /// Где что стоит в игровой: место → вещь (КП 10.7). Сервер хранит место
  /// в `room_layout.slot` (миграция 0032), снимок функций его не несёт —
  /// `SupabaseStore.load` дочитывает отдельно; кеш телефона хранит сам.
  final Map<String, String> slots;

  /// Сколько уровней пройдено по категориям (КП 9.2).
  final Map<String, int> eduProgress;

  /// Момент по серверным часам, на который снимок верен (КП 1.5).
  ///
  /// Держится рядом с данными, потому что показатели уже пересчитаны на
  /// него: сравнив с часами телефона, можно узнать расхождение, не
  /// доверяя ни тем ни другим по отдельности.
  final DateTime serverTime;

  /// Личный кабинет: как вошли, возраст, язык (КП 1.2, 1.3).
  final AccountInfo account;

  /// Дал ли человек имя малышу (КП 2.3). `false` — приложение спросит имя
  /// на первом запуске.
  final bool named;

  /// Модератор отклонил имя в панели (КП 15.6): сервер вернул «Мой малыш»,
  /// приложение попросит придумать другое.
  final bool nameRejected;

  /// Склонности своего знака зодиака (КП 7.2): добавка к счёту каждой
  /// черты. Таблицу правит Заказчик в панели (миграция 0014); пустая —
  /// знак ни на что не влияет.
  final Map<BearTrait, double> inclinations;

  /// Сколько пройдено на стадии и когда ждать следующую (КП 5.6, 5.7) —
  /// сервер растит мишку сам (миграция 0015).
  final GrowthOutlook growth;

  /// Спит ли мишка на сервере (уложили и ещё не проснулся, миграция 0016).
  final bool asleep;

  /// Скорости показателей «прямо сейчас», % шкалы в час; отрицательная —
  /// растёт. Пусто — старый сервер или офлайн.
  final Map<String, double> rates;

  /// Долго не заходил — мишка гостил у бабушки: сыт, доволен, подарок
  /// (миграция 0016). Приходит только в ответе на вход.
  final bool welcomeBack;

  /// Подарок дня, задания дня и недели (миграция 0017). Пусто — офлайн.
  final DailyInfo daily;

  /// Скорости для плавного хода шкал между ответами; `null` — нет данных.
  BearDecayConfig? get decay =>
      rates.isEmpty ? null : BearDecayConfig.fromPerHour(rates);

  /// Та же таблица в виде, который понимает счётчик характера.
  BearZodiacInfluence get zodiacInfluence {
    final zodiac = profile.zodiac;
    if (zodiac == null || inclinations.values.every((v) => v == 0)) {
      return BearZodiacInfluence.neutral;
    }
    return BearZodiacInfluence({zodiac: inclinations});
  }

  factory PetSnapshot.fromJson(Map<String, dynamic> json) {
    final pet = _map(json['pet']);
    final stats = _map(json['stats']);
    final outfit = _map(json['outfit']);
    // Кошелёк живёт на кабинете (миграция 0010). Старый ответ сервера и
    // старый кеш держали его на мишке — их тоже читаем.
    final account = _map(json['account']);
    final name = _name(pet['name']);

    return PetSnapshot(
      petId: pet['id']?.toString() ?? '',
      profile: PetProfile(
        name: name,
        birthAt: _time(pet['birth_at']) ?? DateTime.now(),
        skin: _skin(pet['skin']),
        zodiac: _zodiac(pet['zodiac']),
        coins: _int(account['coins'] ?? pet['coins']),
        birthHeightCm: _doubleOrNull(pet['birth_height_cm']),
        birthWeightG: _doubleOrNull(pet['birth_weight_g']),
      ),
      state: BearState(
        stats: BearCareStats(
          food: _double(stats['food'], 100),
          hygiene: _double(stats['hygiene'], 100),
          sleep: _double(stats['sleep'], 100),
          play: _double(stats['play'], 100),
          love: _double(stats['love'], 100),
        ),
        stage: _enumOf(BearStage.values, pet['stage'], BearStage.newborn),
        trait: _enumOf(BearTrait.values, pet['trait'], BearTrait.active),
        skin: _skin(pet['skin']),
        outfit: BearOutfit(
          outfitId: _int(outfit['outfit_id']),
          topId: _int(outfit['top_id']),
          bottomId: _int(outfit['bottom_id']),
          headwearId: _int(outfit['headwear_id']),
          shoesId: _int(outfit['shoes_id']),
          accessoryId: _int(outfit['accessory_id']),
        ),
      ),
      inventory: _ids(json['inventory']),
      placed: _ids(json['placed']),
      slots: _slotMap(json['slots']),
      eduProgress: _progress(json['edu']),
      serverTime: _time(json['server_time']) ?? DateTime.now(),
      account: AccountInfo(
        isAnonymous: account['is_anonymous'] != false,
        email: _text(account['email']),
        providers: _ids(account['providers']),
        playerAge: _intOrNull(account['player_age']),
        locale: _text(account['locale']),
        // Старый ответ сервера и старый кеш (до миграции 0034) поля не
        // знают: тогда язык считается не выбранным — его ставил сервер.
        localeChosen: account['locale_chosen'] == true,
        registeredAt: _time(account['registered_at']),
        emailConfirmed: account['email_confirmed'] == true,
      ),
      // Имя, данное до появления отметки named_at, тоже считается: такой
      // человек уже называл малыша в профиле, спрашивать заново незачем.
      named: pet['named_at'] != null || name != PetProfile.defaultName,
      nameRejected: pet['name_status'] == 'rejected',
      asleep: json['asleep'] == true,
      daily: DailyInfo.fromJson(_map(json['daily'])),
      welcomeBack: json['welcome_back'] == true,
      rates: {
        for (final entry in _map(json['rates']).entries)
          if (_doubleOrNull(entry.value) case final v?) entry.key: v,
      },
      growth: GrowthOutlook(
        progress: _doubleOrNull(_map(json['growth'])['progress']),
        nextStageAt: _time(_map(json['growth'])['next_stage_at']),
      ),
      inclinations: {
        for (final entry in _map(json['zodiac_inclinations']).entries)
          if (_traitOf(entry.key) case final trait?)
            if (_doubleOrNull(entry.value) case final bonus?) trait: bonus,
      },
    );
  }

  static BearTrait? _traitOf(String name) {
    for (final trait in BearTrait.values) {
      if (trait.name == name) return trait;
    }
    return null;
  }

  /// Тот же снимок с другим кабинетом — для кеша и тестов. Шкалы и момент
  /// ([state], [serverTime]) — запуск из кеша досчитывает их до «сейчас»
  /// (`Bootstrap.caughtUp`); места, уровни и монеты ([placed], [slots],
  /// [eduProgress], [profile]) — то, что ещё не дошло до сервера
  /// (`Outbox.overlay`).
  PetSnapshot copyWith({
    PetProfile? profile,
    BearState? state,
    Set<String>? placed,
    Map<String, String>? slots,
    Map<String, int>? eduProgress,
    DateTime? serverTime,
    AccountInfo? account,
    Map<String, double>? rates,
  }) =>
      PetSnapshot(
        petId: petId,
        profile: profile ?? this.profile,
        state: state ?? this.state,
        inventory: inventory,
        placed: placed ?? this.placed,
        slots: slots ?? this.slots,
        eduProgress: eduProgress ?? this.eduProgress,
        serverTime: serverTime ?? this.serverTime,
        account: account ?? this.account,
        named: named,
        nameRejected: nameRejected,
        inclinations: inclinations,
        growth: growth,
        asleep: asleep,
        rates: rates ?? this.rates,
        // «Гостил у бабушки»: отметка сервера «давно не заходил» должна
        // пережить дочитку мест вещей и досчёт кеша (до 12.12 терялась,
        // окно не показывалось никогда).
        welcomeBack: welcomeBack,
        daily: daily,
      );

  // --- Разбор отдельных значений ------------------------------------------
  //
  // Все читалки ниже терпимы к мусору намеренно: сервер может прислать
  // число строкой, строку числом, null вместо значения. Падать на этом
  // нельзя — за неверным полем стоит живой игрок со своим прогрессом.

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static String _name(Object? value) {
    final name = value?.toString().trim() ?? '';
    return name.isEmpty ? PetProfile.defaultName : name;
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static int? _intOrNull(Object? value) => value == null ? null : _int(value);

  static int _int(Object? value) => switch (value) {
    int v => v,
    num v => v.round(),
    String v => int.tryParse(v) ?? 0,
    _ => 0,
  };

  static double? _doubleOrNull(Object? value) =>
      value is num ? value.toDouble() : null;

  static double _double(Object? value, double fallback) => switch (value) {
    num v => v.toDouble(),
    String v => double.tryParse(v) ?? fallback,
    _ => fallback,
  };

  static DateTime? _time(Object? value) {
    if (value is DateTime) return value;
    final text = value?.toString();
    if (text == null || text.isEmpty) return null;
    // Время с сервера приходит со смещением, приводим к UTC: иначе
    // сравнение с локальными часами даст разницу в часовой пояс.
    return DateTime.tryParse(text)?.toUtc();
  }

  static BearSkin _skin(Object? value) =>
      _enumOf(BearSkin.values, value, BearSkin.boy);

  static BearZodiac? _zodiac(Object? value) {
    final name = value?.toString();
    if (name == null || name.isEmpty) return null;
    for (final zodiac in BearZodiac.values) {
      if (zodiac.name == name) return zodiac;
    }
    return null;
  }

  /// Ищет вариант перечисления по имени. Имена в базе совпадают с именами
  /// в Dart буква в букву — ради этого они там и заведены так.
  static T _enumOf<T extends Enum>(List<T> values, Object? value, T fallback) {
    final name = value?.toString();
    for (final item in values) {
      if (item.name == name) return item;
    }
    return fallback;
  }

  static Set<String> _ids(Object? value) =>
      value is List ? value.map((item) => item.toString()).toSet() : <String>{};

  static Map<String, String> _slotMap(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        if (entry.value != null) entry.key.toString(): entry.value.toString(),
    };
  }

  static Map<String, int> _progress(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        entry.key.toString(): _int(entry.value),
    };
  }
}

/// Личный кабинет пользователя: как он вошёл и что о себе сказал.
///
/// Учётная запись создаётся сама при первом запуске, без регистрации
/// (КП 1.2), — это [isAnonymous]. Вход через Apple, Google или почту
/// привязывается к ней же (КП 1.3): id не меняется, кошелёк и мишка
/// остаются, а в [providers] появляется способ входа.
class AccountInfo {
  const AccountInfo({
    this.isAnonymous = true,
    this.email,
    this.providers = const {},
    this.playerAge,
    this.locale,
    this.localeChosen = false,
    this.registeredAt,
    this.emailConfirmed = false,
  });

  /// Без привязанного входа: удалишь приложение — потеряешь мишку.
  final bool isAnonymous;

  final String? email;

  /// Способы входа: `apple`, `google`, `email`… Пусто — только анонимный.
  final Set<String> providers;

  /// Возраст игрока (КП 9.1). `null` — ещё не спрашивали.
  final int? playerAge;

  /// Язык кабинета (`ru`, `en`, `zh`). Главнее языка телефона, только если
  /// игрок выбрал его сам — [localeChosen] (U-01, решение заказчика 06.12).
  final String? locale;

  /// Язык выбран игроком в настройках и сохранён на сервере (миграция
  /// 0034). `false` — язык не выбирали: при регистрации сервер записал язык
  /// стартовой страницы, а старые учётки держали «ru» по умолчанию, — такой
  /// язык приложение не слушает.
  final bool localeChosen;

  /// Когда заведена учётная запись. В этот же момент родился мишка
  /// (миграция 0011).
  final DateTime? registeredAt;

  /// Подтвердил ли человек почту по ссылке из письма.
  final bool emailConfirmed;

  bool get hasEmail => providers.contains('email') || email != null;

  bool get hasApple => providers.contains('apple');
}

/// Прогноз роста от сервера (КП 5.6, 5.7): доля пройденной стадии 0–1 и
/// когда при нынешнем уходе ждать следующую. У взрослого оба `null`.
class GrowthOutlook {
  const GrowthOutlook({this.progress, this.nextStageAt});

  final double? progress;
  final DateTime? nextStageAt;
}

/// Сегодняшний день игрока (миграция 0017): подарок из календаря на 7 дней,
/// три задания дня и задание недели.
class DailyInfo {
  const DailyInfo({
    this.giftAvailable = false,
    this.giftNextDay = 1,
    this.giftClaimedDay = 0,
    this.giftRewards = const [],
    this.tasks = const [],
    this.weeklyDone = 0,
    this.weeklyTarget = 5,
    this.weeklyReward = 0,
    this.weeklyClaimed = false,
    this.lastCoins = 0,
    this.canRestore = false,
    this.restorePrice = 0,
    this.day,
    this.rhythm = const [],
  });

  factory DailyInfo.fromJson(Map<String, dynamic> json) {
    if (json.isEmpty) return const DailyInfo();
    final gift = PetSnapshot._map(json['gift']);
    final weekly = PetSnapshot._map(json['weekly']);
    int number(Object? v, int fallback) =>
        v is num ? v.round() : int.tryParse('$v') ?? fallback;
    return DailyInfo(
      giftAvailable: gift['available'] == true,
      giftNextDay: number(gift['next_day'], 1),
      giftClaimedDay: number(gift['claimed_day'], 0),
      giftRewards: [
        for (final r
            in (gift['rewards'] is List ? gift['rewards'] as List : const []))
          number(r, 0),
      ],
      tasks: [
        for (final t
            in (json['tasks'] is List ? json['tasks'] as List : const []))
          if (t is Map)
            DailyTask(
              id: '${t['id']}',
              target: number(t['target'], 1),
              progress: number(t['progress'], 0),
              done: t['done'] == true,
              reward: number(t['reward'], 0),
            ),
      ],
      weeklyDone: number(weekly['days_done'], 0),
      weeklyTarget: number(weekly['target'], 5),
      weeklyReward: number(weekly['reward'], 0),
      weeklyClaimed: weekly['claimed'] == true,
      lastCoins: number(PetSnapshot._map(gift['last'])['coins'], 0),
      canRestore: gift['can_restore'] == true,
      restorePrice: number(gift['restore_price'], 0),
      day: json['day'] is String ? json['day'] as String : null,
      rhythm: [
        for (final r
            in (json['rhythm'] is List ? json['rhythm'] as List : const []))
          if (r is Map && r['window'] is String)
            RhythmBonus(
              window: r['window'] as String,
              coins: number(r['coins'], 0),
            ),
      ],
    );
  }

  /// Можно забрать подарок сегодня.
  final bool giftAvailable;

  /// Какой день календаря (1–7) будет следующим.
  final int giftNextDay;

  /// Какой день забран последним; 0 — ещё ни разу.
  final int giftClaimedDay;

  /// Награды дней 1–7.
  final List<int> giftRewards;

  final List<DailyTask> tasks;
  final int weeklyDone;
  final int weeklyTarget;
  final int weeklyReward;
  final bool weeklyClaimed;

  /// Сколько монет выдал последний подарок.
  final int lastCoins;

  /// Вчера пропущен день — серию можно выкупить за [restorePrice] монет
  /// (миграция 0023).
  final bool canRestore;
  final int restorePrice;

  /// День игрока по его часам (`2026-12-06`), к которому относятся задания и
  /// бонусы. `null` — старый ответ или старый кеш.
  final String? day;

  /// Бонусы «вовремя», уже начисленные сегодня (миграция 0039): завтрак,
  /// обед, ужин, сон. По их появлению приложение говорит игроку, откуда
  /// монеты (тест 06.12, U-57). Старый сервер их не присылает — пусто.
  final List<RhythmBonus> rhythm;

  bool get isEmpty => giftRewards.isEmpty && tasks.isEmpty;

  Map<String, dynamic> toJson() => {
    'gift': {
      'available': giftAvailable,
      'next_day': giftNextDay,
      'claimed_day': giftClaimedDay,
      'rewards': giftRewards,
      'last': {'coins': lastCoins},
      'can_restore': canRestore,
      'restore_price': restorePrice,
    },
    'tasks': [
      for (final t in tasks)
        {
          'id': t.id,
          'target': t.target,
          'progress': t.progress,
          'done': t.done,
          'reward': t.reward,
        },
    ],
    'weekly': {
      'days_done': weeklyDone,
      'target': weeklyTarget,
      'reward': weeklyReward,
      'claimed': weeklyClaimed,
    },
    if (day != null) 'day': day,
    'rhythm': [
      for (final r in rhythm) {'window': r.window, 'coins': r.coins},
    ],
  };
}

/// Бонус «вовремя» (распорядок дня, миграция 0016): в каком окне и сколько
/// монет.
class RhythmBonus {
  const RhythmBonus({required this.window, required this.coins});

  /// `breakfast`, `lunch`, `dinner` или `bedtime`.
  final String window;
  final int coins;
}

/// Одно задание дня: сколько нужно, сколько сделано, награда.
class DailyTask {
  const DailyTask({
    required this.id,
    required this.target,
    required this.progress,
    required this.done,
    required this.reward,
  });

  /// pet, play, wash, feed, cook, learn, meal_on_time, bedtime.
  final String id;
  final int target;
  final int progress;
  final bool done;
  final int reward;
}
