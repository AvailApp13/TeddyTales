import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../bear/bear_phrases.dart' show BearLanguage;
import '../bear/bear_rig_spec.dart' show BearTrait;
import '../bear/bear_stats.dart';
import '../l10n/l10n.dart';
import 'care_schedule.dart';
import 'smart_texts.dart';

/// Напоминания об уходе (КП 13).
///
/// Уведомления здесь **локальные**: телефон показывает их сам, по заранее
/// рассчитанному времени. Так они работают без сети и без серверной части —
/// а серверные пуши (новинки магазина, события, подарки) добавятся рядом,
/// когда будут ключи, и займут те же восемь типов.
///
/// Разделение не временное, а правильное: «проголодался» телефон знает сам,
/// потому что скорость падения показателей ему известна, и гонять ради
/// этого запрос на сервер незачем. А «сегодня акция» знает только сервер.
///
/// ## Как считается время
///
/// Не «через шесть часов», а «когда сытость дойдёт до тридцати процентов» —
/// расчёт в [CareSchedule]. Поэтому напоминание не приходит тому, кто минуту
/// назад покормил, и не опаздывает к тому, кто не заходил сутки.
///
/// ## Почему перепланируем целиком
///
/// После каждого действия расписание отменяется и строится заново. Покормил —
/// прежнее «проголодался» уже неверно, и подправить его нельзя: сдвинулось
/// не только оно, но и порядок остальных, которые разводятся по времени.
class NotificationService {
  NotificationService(this._plugin, {this.schedule = const CareSchedule()});

  final FlutterLocalNotificationsPlugin _plugin;
  final CareSchedule schedule;

  bool _ready = false;

  /// Включённые типы (КП 13.2). Пустое множество — молчим совсем.
  Set<String> enabled = {'hungry', 'play', 'sleep'};

  /// Тихие часы из настроек (КП 13.2): ночные напоминания — на утро.
  bool quietHours = true;

  /// Язык приложения (КП 16.1) — на нём названия каналов Android и
  /// запасной будильник. Ставит [setLanguage].
  BearLanguage _language = BearLanguage.ru;

  /// Значок уведомлений в строке состояния Android — белый знак «голова
  /// мишки» (`res/drawable/ic_stat_teddy.xml`, `tool/android_icon.py`).
  /// Android берёт у значка только прозрачность: фото-иконка приложения
  /// здесь была бы белым квадратом (12.12). Имя — без «@drawable/»: так
  /// плагин ищет картинку; в релизе её хранит `res/raw/keep.xml`.
  static const String statusIcon = 'ic_stat_teddy';

  /// Канал напоминаний об уходе (КП 13). Название и описание канала
  /// Android показывает в настройках телефона, поэтому они на языке
  /// приложения, а не на русском всегда (05.12).
  static AndroidNotificationChannel careChannel(BearLanguage language) {
    final l10n = lookupAppLocalizations(language.locale);
    return AndroidNotificationChannel(
      'care',
      l10n.notifyChannelCare,
      description: l10n.notifyChannelCareHint,
      importance: Importance.defaultImportance,
    );
  }

  /// Канал запасного будильника «проснёмся вместе».
  static AndroidNotificationChannel wakeChannel(BearLanguage language) {
    final l10n = lookupAppLocalizations(language.locale);
    return AndroidNotificationChannel(
      'wake',
      l10n.notifyChannelWake,
      description: l10n.notifyChannelWakeHint,
      importance: Importance.max,
      // Звук как у будильника, а не как у уведомления: громкость
      // будильника и игнор «не беспокоить» там, где это разрешено.
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
  }

  /// Настройки уведомления об уходе — тот же канал, что [careChannel]:
  /// канал, которого ещё нет, Android создаёт из них при первом показе.
  static AndroidNotificationDetails careDetails(BearLanguage language) {
    final channel = careChannel(language);
    return AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      importance: channel.importance,
      priority: Priority.defaultPriority,
    );
  }

  /// Настройки запасного будильника — тот же канал, что [wakeChannel].
  static AndroidNotificationDetails wakeDetails(BearLanguage language) {
    final channel = wakeChannel(language);
    return AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      importance: channel.importance,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: channel.audioAttributesUsage,
    );
  }

  /// Язык приложения сменился (или приложение запустилось): каналы
  /// Android переименовываются на этом языке.
  ///
  /// Android разрешает переименовать канал, создав его заново с тем же
  /// номером: название и описание меняются, а звук, важность и всё, что
  /// человек поменял в настройках канала сам, остаются прежними. Каналы
  /// прежних сборок назывались по-русски на любом языке.
  Future<void> setLanguage(BearLanguage language) async {
    _language = language;
    if (!_ready) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    for (final channel in [careChannel(language), wakeChannel(language)]) {
      try {
        await android.createNotificationChannel(channel);
      } on Object catch (error) {
        debugPrint('[TeddyTales] канал ${channel.id} не обновлён: $error');
      }
    }
  }

  /// Поднимает механизм уведомлений.
  ///
  /// Возвращает `null`, если не вышло: разрешение не дали, платформа не
  /// поддерживает, что-то ещё. Игра при этом обязана работать — молча, без
  /// напоминаний, но работать.
  static Future<NotificationService?> create() async {
    try {
      tz_data.initializeTimeZones();

      final plugin = FlutterLocalNotificationsPlugin();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings(statusIcon),
        iOS: DarwinInitializationSettings(
          // Разрешение спрашиваем не при запуске, а когда игрок включает
          // напоминания в настройках: просьба в первую секунду знакомства
          // отклоняется чаще, чем принимается, а второго раза система не даёт.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      final ok = await plugin.initialize(settings: settings);
      final service = NotificationService(plugin);
      service._ready = ok ?? false;
      return service;
    } on Object catch (error) {
      debugPrint('[TeddyTales] уведомления недоступны: $error');
      return null;
    }
  }

  /// Спрашивает разрешение. Зовётся из настроек, когда игрок сам включает
  /// напоминания (КП 13.2).
  Future<bool> requestPermission() async {
    try {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      return false;
    } on Object catch (error) {
      debugPrint('[TeddyTales] разрешение не получено: $error');
      return false;
    }
  }

  /// Перестраивает расписание под текущее состояние питомца.
  Future<void> reschedule({
    required BearCareStats stats,
    required BearDecayConfig decay,
    required BearLanguage language,
    DateTime? now,
    DateTime? stageAt,
    bool learningLeft = false,
    String name = '',
    BearTrait trait = BearTrait.active,
    bool giftAvailable = false,
    bool girl = false,
  }) async {
    if (!_ready) return;

    // Только напоминания об уходе: запасной будильник «проснёмся вместе»
    // перепланирование трогать не должно.
    await _cancelCare();
    if (enabled.isEmpty) return;

    final at = now ?? DateTime.now();
    bool on(String kind) => enabled.contains(switchOf(kind));
    final plan = schedule.withQuiet(quietHours).planFrom(
      stats,
      decay,
      at,
      extra: {
        // Сервер прислал, когда мишка подрастёт (КП 5.6, 13.1).
        if (stageAt != null && on('stage')) 'stage': stageAt,
        // Есть непройденные уровни обучения — завтра позовёт учиться.
        if (learningLeft && on('task')) 'task': schedule.nextTaskAt(at),
        // Подарок дня (миграция 0017): не забран — вечером напомнить,
        // забран — утром, когда появится следующий.
        if (on('gift'))
          'gift': giftAvailable
              ? DateTime(at.year, at.month, at.day, 18)
              : DateTime(at.year, at.month, at.day + 1, 10),
        // Нарастание при отсутствии (утверждено 25.09): сутки — скучает,
        // трое — ждёт у бабушки с подарком (как на сервере, миграция
        // 0016), неделя — одно тёплое письмо, дальше тишина.
        if (on('miss')) 'miss': at.add(const Duration(days: 1)),
        if (on('away')) 'away': at.add(const Duration(days: 3)),
        if (on('week')) 'week': at.add(const Duration(days: 7)),
      },
    );
    final seed = at.difference(DateTime(at.year)).inDays;
    for (final entry in plan.entries) {
      final copy = composeNotification(
        entry.key,
        name: name.isEmpty ? notificationName('', language, '') : name,
        lang: language,
        trait: trait,
        seed: seed,
        girl: girl,
      );
      await _schedule(entry.key, entry.value, copy, language);
    }
  }

  Future<void> _schedule(
    String kind,
    DateTime at,
    SmartCopy copy,
    BearLanguage language,
  ) async {
    try {
      await _plugin.zonedSchedule(
        // Общее уведомление — под номером первой причины.
        id: _idOf(kind.split('+').first),
        title: copy.title,
        body: copy.body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: NotificationDetails(
          android: careDetails(language),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } on Object catch (error) {
      debugPrint('[TeddyTales] $kind не запланирован: $error');
    }
  }

  /// Запасной будильник «проснёмся вместе» — там, где системного нет
  /// (iPhone до iOS 26, Android без «Часов»). Спрашивает разрешение на
  /// уведомления: человек сам только что попросил его разбудить.
  /// `true` — поставлено.
  Future<bool> scheduleWake(DateTime at, String title, String body) async {
    if (!_ready) return false;
    if (!await requestPermission()) return false;
    try {
      await _plugin.cancel(id: wakeId);
      await _plugin.zonedSchedule(
        id: wakeId,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: NotificationDetails(
          android: wakeDetails(_language),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.active,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } on Object catch (error) {
      debugPrint('[TeddyTales] запасной будильник не поставлен: $error');
      return false;
    }
  }

  Future<void> cancelWake() async {
    try {
      await _plugin.cancel(id: wakeId);
    } on Object catch (error) {
      debugPrint('[TeddyTales] запасной будильник не снят: $error');
    }
  }

  /// Номер запасного будильника — вне номеров напоминаний об уходе.
  static const int wakeId = 50;

  Future<void> _cancelCare() async {
    for (final id in const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 99]) {
      try {
        await _plugin.cancel(id: id);
      } on Object catch (error) {
        debugPrint('[TeddyTales] не удалось снять уведомление $id: $error');
      }
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on Object catch (error) {
      debugPrint('[TeddyTales] не удалось снять уведомления: $error');
    }
  }

  /// Постоянный номер на тип: перепланирование должно заменять прежнее
  /// уведомление того же типа, а не добавлять второе.
  static int _idOf(String kind) => switch (kind) {
    'hungry' => 1,
    'play' => 2,
    'sleep' => 3,
    'task' => 4,
    'gift' => 5,
    'stage' => 6,
    'event' => 7,
    'shop' => 8,
    'miss' => 9,
    'away' => 10,
    'week' => 11,
    _ => 99,
  };
}
