import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_phrases.dart' show BearLanguage;
import 'package:teddy_tales/notifications/notification_service.dart';

/// Каналы уведомлений Android на языке приложения (05.12, КП 13.4, 16).
///
/// Название и описание канала Android показывает в настройках телефона, и
/// до 05.12 они были по-русски на любом языке приложения.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const names = {
    BearLanguage.ru: (
      care: 'Напоминания об уходе',
      careHint: 'Малыш проголодался, хочет играть или спать',
      wake: 'Будильник',
      wakeHint: 'Проснёмся вместе с мишкой',
    ),
    BearLanguage.en: (
      care: 'Care reminders',
      careHint: 'Your cub is hungry, wants to play or sleep',
      wake: 'Alarm',
      wakeHint: 'Wake up together with your bear',
    ),
    BearLanguage.zh: (
      care: '照顾提醒',
      careHint: '宝宝饿了、想玩或该睡觉了',
      wake: '闹钟',
      wakeHint: '和小熊一起醒来',
    ),
  };

  group('названия каналов по языку', () {
    for (final language in BearLanguage.values) {
      test(language.name, () {
        final want = names[language]!;
        final care = NotificationService.careChannel(language);
        final wake = NotificationService.wakeChannel(language);
        expect(care.id, 'care');
        expect(care.name, want.care);
        expect(care.description, want.careHint);
        expect(wake.id, 'wake');
        expect(wake.name, want.wake);
        expect(wake.description, want.wakeHint);
      });
    }
  });

  test('настройки уведомлений — тот же канал, что создаётся заранее', () {
    for (final language in BearLanguage.values) {
      final care = NotificationService.careChannel(language);
      final careDetails = NotificationService.careDetails(language);
      expect(careDetails.channelId, care.id);
      expect(careDetails.channelName, care.name);
      expect(careDetails.channelDescription, care.description);
      expect(careDetails.importance, care.importance);
      expect(care.importance, Importance.defaultImportance);

      final wake = NotificationService.wakeChannel(language);
      final wakeDetails = NotificationService.wakeDetails(language);
      expect(wakeDetails.channelId, wake.id);
      expect(wakeDetails.channelName, wake.name);
      expect(wakeDetails.channelDescription, wake.description);
      expect(wakeDetails.importance, Importance.max);
      expect(wake.importance, Importance.max);
      expect(wakeDetails.priority, Priority.high);
      expect(wakeDetails.category, AndroidNotificationCategory.alarm);
      // Звук канала задаётся один раз, при создании: у канала и у
      // уведомления он обязан совпадать.
      expect(wake.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(wakeDetails.audioAttributesUsage, AudioAttributesUsage.alarm);
    }
  });

  group('Android: смена языка переименовывает каналы', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'initialize' => true,
              'requestNotificationsPermission' => true,
              _ => null,
            };
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    List<Map<Object?, Object?>> created() => [
      for (final call in calls)
        if (call.method == 'createNotificationChannel')
          call.arguments as Map<Object?, Object?>,
    ];

    test('при запуске и при смене языка — оба канала на новом языке', () async {
      final service = await NotificationService.create();
      expect(service, isNotNull);

      await service!.setLanguage(BearLanguage.zh);
      var made = created();
      expect(made.map((c) => c['id']), ['care', 'wake']);
      expect(made[0]['name'], '照顾提醒');
      expect(made[0]['description'], '宝宝饿了、想玩或该睡觉了');
      expect(made[0]['importance'], Importance.defaultImportance.value);
      expect(made[1]['name'], '闹钟');
      expect(made[1]['description'], '和小熊一起醒来');
      expect(made[1]['importance'], Importance.max.value);
      expect(made[1]['audioAttributesUsage'], AudioAttributesUsage.alarm.value);

      calls.clear();
      await service.setLanguage(BearLanguage.en);
      made = created();
      expect(made.map((c) => c['name']), ['Care reminders', 'Alarm']);
    });

    test('запасной будильник уходит в канал на языке приложения', () async {
      final service = (await NotificationService.create())!;
      await service.setLanguage(BearLanguage.zh);
      calls.clear();

      final ok = await service.scheduleWake(
        DateTime.now().add(const Duration(hours: 8)),
        '和小熊一起醒来',
        '小熊已经醒了',
      );
      expect(ok, isTrue);
      final scheduled = calls.singleWhere((c) => c.method == 'zonedSchedule');
      final args = scheduled.arguments as Map<Object?, Object?>;
      final android = args['platformSpecifics'] as Map<Object?, Object?>;
      expect(android['channelId'], 'wake');
      expect(android['channelName'], '闹钟');
      expect(android['channelDescription'], '和小熊一起醒来');
    });

    test('не Android — каналов нет, ничего не создаётся', () async {
      final service = (await NotificationService.create())!;
      calls.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await service.setLanguage(BearLanguage.zh);
      expect(created(), isEmpty);
    });
  });
}
