/// Язык приложения: каким он будет при запуске и куда уходит выбор игрока
/// (U-01, решение заказчика 06.12).
///
/// Порядок при запуске:
/// 1. язык, который игрок сам выбрал в настройках на этом телефоне
///    (ключ [LanguageChoice.settingsKey]);
/// 2. язык кабинета — только если игрок выбрал его сам (`locale_chosen`):
///    так выбор доезжает до нового телефона и переживает переустановку;
/// 3. выбор прежней сборки на этом телефоне — английский или китайский не
///    как у телефона (ключ [LanguageChoice.legacySettingsKey], см.
///    [LanguageChoice.legacyChoice]);
/// 4. язык телефона;
/// 5. английский — язык телефона не из трёх.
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
  }) : _legacy = settings[legacySettingsKey],
       chosen =
           parse(settings[settingsKey]) ??
           // Выбор в кабинете сделан в новой сборке — он новее прежнего
           // ключа на телефоне и главнее его.
           (account.localeChosen
               ? null
               : legacyChoice(settings[legacySettingsKey], phone: phone)) {
    current = startLanguage(chosen: chosen, account: account, phone: phone);
  }

  /// Ключ языка, который игрок выбрал сам, в настройках телефона
  /// (`LocalCache.saveSettings`). Пишется только при выборе в настройках.
  static const String settingsKey = 'language_chosen';

  /// Ключ прежних сборок (до U-01). Они писали в него язык на экране с
  /// каждым изменением настроек: «Да» в «Напоминать о малыше?», любой
  /// переключатель уведомлений, тихие часы, — выбирал его игрок или нет.
  /// Поэтому новый выбор — под своим ключом, а этот читается по
  /// [legacyChoice].
  static const String legacySettingsKey = 'language';

  /// Язык, который игрок выбрал сам на этом телефоне. `null` — не выбирал.
  BearLanguage? chosen;

  /// Язык на экране.
  late BearLanguage current;

  /// Прежний ключ как есть: пока игрок не выбрал язык в новой сборке, он
  /// сохраняется нетронутым — решение по русскому (см. [legacyChoice]) можно
  /// будет поменять и для тех, кто уже обновился.
  final Object? _legacy;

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

  /// Выбор ли игрока прежний ключ [legacySettingsKey]. `null` — не выбор.
  ///
  /// Прежние сборки писали в него язык, который был на экране: выбранный в
  /// настройках; до 06.12 — «ru» сервера у каждой учётки (U-01); с 06.12
  /// (миграция 0034: невыбранный язык сервер больше не отдаёт) — язык
  /// телефона. Поэтому:
  /// - как у телефона — не выбор: на экране тот же язык и без него, а в
  ///   кабинет как выбор он не уходит;
  /// - английский или китайский не как у телефона — выбор: сервер прежним
  ///   сборкам такого не отдавал, на экран он попадал только из настроек;
  /// - русский не как у телефона — не выбор: им застыл язык у китайских и
  ///   английских тестировщиков, которых задел U-01, и отличить его от
  ///   выбранного нельзя.
  ///
  /// ⚠ ждёт согласования: русскоязычный тестировщик с английским или
  /// китайским телефоном, который в прежней сборке сам выбрал русский,
  /// после обновления увидит язык телефона и выберет русский ещё раз (тогда
  /// выбор уйдёт и на сервер). Сделано так, потому что китайский или
  /// английский игрок с застывшим русским не прочитает, где его поменять.
  static BearLanguage? legacyChoice(Object? code, {required String? phone}) {
    final language = parse(code);
    if (language == null || language == BearLanguage.ru) return null;
    return language == parse(phone) ? null : language;
  }

  /// Язык при запуске — порядок в шапке файла (выбор прежней сборки уже
  /// в [chosen], если кабинет не знает выбора).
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
  /// игроку показывать незачем (в кабинет его довезёт [syncWith]).
  void choose(BearLanguage value) {
    chosen = value;
    current = value;
    unawaited(_send(value));
  }

  /// Довезти в кабинет выбор с этого телефона, если в кабинете выбора нет:
  /// выбор прежней сборки (жил только на телефоне), выбор, который сервер
  /// не принял (не было связи), выбор до «Пропустить» или входа в другую
  /// учётку. Выбор, уже сделанный в кабинете (на другом телефоне), сам по
  /// себе не перезаписывается — только новым выбором в настройках.
  ///
  /// Зовёт приложение, когда кабинет на связи: при запуске с сервером и
  /// после выхода на связь.
  Future<void> syncWith(AccountInfo account) async {
    if (chosen case final language? when !account.localeChosen) {
      await _send(language);
    }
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
  /// случайно был на экране, и стал бы главнее кабинета. Прежний ключ
  /// остаётся как был, пока игрок не выбрал язык сам.
  Map<String, dynamic> toSettings() => {
    if (chosen case final language?)
      settingsKey: language.name
    else if (_legacy case final legacy?)
      legacySettingsKey: legacy,
  };
}
