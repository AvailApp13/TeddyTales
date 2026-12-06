/// Язык приложения: каким он будет при запуске и куда уходит выбор игрока
/// (U-01, решение заказчика 06.12).
///
/// Порядок при запуске:
/// 1. язык, который игрок сам выбрал в настройках на этом телефоне;
/// 2. язык кабинета — только если игрок выбрал его сам (`locale_chosen`):
///    так выбор доезжает до нового телефона и переживает переустановку;
/// 3. язык телефона;
/// 4. английский — язык телефона не из трёх.
///
/// Раньше вторым шёл язык кабинета всегда, а сервер ставил каждой новой
/// учётке «ru»: после «Пропустить» или регистрации игра у китайского и
/// английского игрока становилась русской.
///
/// Порядок применяется при каждом входе: «Пропустить», регистрация, вход по
/// почте и выход перезапускают приложение от нового снимка (`AppRoot` в
/// `main.dart`), и язык считается заново по свежему кабинету.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/pet_snapshot.dart' show AccountInfo;
import '../bear/bear_phrases.dart' show BearLanguage;

class LanguageChoice {
  LanguageChoice({
    required Map<String, dynamic> settings,
    required AccountInfo account,
    required String? phone,
    this.saveOnServer,
  }) : chosen = parse(settings[settingsKey]) {
    current = startLanguage(chosen: chosen, account: account, phone: phone);
  }

  /// Ключ языка в настройках телефона (`LocalCache.saveSettings`). Тот же,
  /// что у прежних сборок: они писали его с каждым изменением уведомлений,
  /// и отличить выбор от случайно застывшего языка нельзя — читаем как
  /// выбор: это язык, который игрок и так видел.
  static const String settingsKey = 'language';

  /// Язык, который игрок выбрал сам на этом телефоне. `null` — не выбирал.
  BearLanguage? chosen;

  /// Язык на экране.
  late BearLanguage current;

  /// Отправить выбор в кабинет (`ProgressStore.setLocale`). `null` — некуда.
  final Future<void> Function(String locale)? saveOnServer;

  /// Код языка в [BearLanguage]: `zh`, `zh-Hans-CN`, `en_US` → свой язык.
  static BearLanguage? parse(Object? code) =>
      switch (code?.toString().split(RegExp('[-_]')).first) {
        'ru' => BearLanguage.ru,
        'zh' => BearLanguage.zh,
        'en' => BearLanguage.en,
        _ => null,
      };

  /// Язык при запуске — порядок в шапке файла.
  static BearLanguage startLanguage({
    required BearLanguage? chosen,
    required AccountInfo account,
    required String? phone,
  }) =>
      chosen ??
      (account.localeChosen ? parse(account.locale) : null) ??
      parse(phone) ??
      BearLanguage.en;

  /// Игрок выбрал язык в настройках: он сразу на экране, запоминается на
  /// телефоне (через [toSettings]) и уходит в кабинет на сервере. Сервер не
  /// ответил — не страшно: на этом телефоне выбор уже сохранён, а ошибку
  /// игроку показывать незачем.
  void choose(BearLanguage value) {
    chosen = value;
    current = value;
    unawaited(_send(value));
  }

  Future<void> _send(BearLanguage value) async {
    final save = saveOnServer;
    if (save == null) return;
    try {
      await save(value.name);
    } on Object catch (error) {
      debugPrint('[TeddyTales] язык на сервере не сохранён: $error');
    }
  }

  /// Язык для настроек телефона — только выбранный самим игроком. Иначе с
  /// первым же переключением уведомлений на телефоне застыл бы язык, который
  /// случайно был на экране, и стал бы главнее кабинета.
  Map<String, dynamic> toSettings() => {
    if (chosen case final language?) settingsKey: language.name,
  };
}
