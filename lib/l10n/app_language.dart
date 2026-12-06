/// Язык приложения: каким он будет при запуске и куда уходит выбор игрока
/// (U-01, решение заказчика 06.12).
///
/// Порядок при запуске:
/// 1. язык, который игрок этой учётки сам выбрал в настройках на этом
///    телефоне (ключ [LanguageChoice.settingsKey] с id игрока рядом —
///    [LanguageChoice.ownerSettingsKey]);
/// 2. язык кабинета — только если игрок выбрал его сам (`locale_chosen`):
///    так выбор доезжает до нового телефона и переживает переустановку;
/// 3. выбор на этом телефоне без учётки — гостем без связи, до входа
///    (тот же ключ без id), или выбор прежней сборки — английский или
///    китайский не как у телефона (ключ [LanguageChoice.legacySettingsKey],
///    см. [LanguageChoice.legacyChoice]); учётке со своим выбором в кабинете
///    они не достаются;
/// 4. язык телефона;
/// 5. английский — язык телефона не из трёх.
///
/// Выбор другой учётки на этом же телефоне (вышли из одной, вошли в другую)
/// не берётся и в кабинет не уходит: другой учётке — её выбор из кабинета,
/// без него — язык телефона. Стартовая страница после «Выйти» — тоже на
/// языке телефона: на нём же откроется и игра после «Пропустить».
///
/// ⚠ ждёт согласования (одна строка заказчику): на одном телефоне несколько
/// учёток — у каждой свой язык, выбор под одной не переходит на другую.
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
    required this.playerId,
    required String? phone,
    this.saveOnServer,
    this.onStoredChanged,
  }) : _legacy = settings[legacySettingsKey],
       _stored = parse(settings[settingsKey]),
       _owner = _id(settings[ownerSettingsKey]),
       _unsent = settings[unsentSettingsKey] == true {
    final stored = _stored;
    if (stored != null && _owner == playerId) {
      // Свой выбор: этой учётки — или без учётки, и учётки сейчас нет
      // (стартовая страница, гость без связи).
      chosen = stored;
    } else if (stored != null && _owner == null) {
      // Выбор без учётки — тому, кто вошёл после, если у него в кабинете
      // своего выбора нет. Учётке он достаётся при выходе на связь
      // ([syncWith]).
      if (!account.localeChosen) {
        chosen = stored;
        _adopted = true;
      }
    } else if (stored == null && !account.localeChosen) {
      // Выбор в кабинете сделан в новой сборке — он новее прежнего ключа на
      // телефоне и главнее его.
      chosen = legacyChoice(_legacy, phone: phone);
      _adopted = chosen != null && playerId != null;
    }
    // Иначе на телефоне выбор другой учётки: не наш, хранится как был.
    current = startLanguage(chosen: chosen, account: account, phone: phone);
  }

  /// Ключ языка, который игрок выбрал сам, в настройках телефона
  /// (`LocalCache.saveSettings`). Пишется только при выборе в настройках.
  static const String settingsKey = 'language_chosen';

  /// Чей выбор в [settingsKey]: id игрока (учётки), под которой выбирали.
  /// Нет ключа — выбирали без учётки (гость без связи).
  static const String ownerSettingsKey = 'language_owner';

  /// Выбор в [settingsKey] ещё не принят сервером: не было связи, запрос не
  /// прошёл. Снимается, когда сервер ответил; до тех пор выбор
  /// отправляется при каждом выходе на связь ([syncWith]).
  static const String unsentSettingsKey = 'language_unsent';

  /// Ключ прежних сборок (до U-01). Они писали в него язык на экране с
  /// каждым изменением настроек: «Да» в «Напоминать о малыше?», любой
  /// переключатель уведомлений, тихие часы, — выбирал его игрок или нет.
  /// Поэтому новый выбор — под своим ключом, а этот читается по
  /// [legacyChoice].
  static const String legacySettingsKey = 'language';

  /// Id игрока, чья учётка сейчас открыта. `null` — учётки нет: стартовая
  /// страница или гость без связи.
  final String? playerId;

  /// Язык, который игрок выбрал сам (на этом телефоне или прежней сборкой).
  /// `null` — не выбирал.
  BearLanguage? chosen;

  /// Язык на экране.
  late BearLanguage current;

  /// Выбор в настройках телефона ([settingsKey], [ownerSettingsKey],
  /// [unsentSettingsKey]) — как есть, в том числе чужой: он хранится, пока
  /// игрок этой учётки не выберет свой.
  BearLanguage? _stored;
  String? _owner;
  bool _unsent;

  /// [chosen] сделан без учётки (гостем без связи, прежней сборкой) и ещё не
  /// закреплён за этой учёткой — закрепит [syncWith].
  bool _adopted = false;

  /// Прежний ключ как есть: пока игрок не выбрал язык в новой сборке, он
  /// сохраняется нетронутым — решение по русскому (см. [legacyChoice]) можно
  /// будет поменять и для тех, кто уже обновился.
  final Object? _legacy;

  /// Отправить выбор в кабинет (`ProgressStore.setLocale`). `null` — некуда.
  /// Без связи должен бросать ошибку: тогда выбор остаётся неотправленным.
  final Future<void> Function(String locale)? saveOnServer;

  /// Выбор на телефоне изменился не в [choose]: сервер его принял, выбор без
  /// учётки закреплён за ней. Приложение сохраняет настройки ([toSettings]).
  final VoidCallback? onStoredChanged;

  /// Отправки идут по одной, по порядку: иначе ответ на прежний выбор мог бы
  /// прийти позже нового и оставить в кабинете прежний язык.
  Future<void> _sending = Future<void>.value();

  /// Код языка в [BearLanguage]: `zh`, `zh-Hans-CN`, `en_US` → свой язык.
  static BearLanguage? parse(Object? code) =>
      switch (code?.toString().split(RegExp('[-_]')).first) {
        'ru' => BearLanguage.ru,
        'zh' => BearLanguage.zh,
        'en' => BearLanguage.en,
        _ => null,
      };

  static String? _id(Object? value) => switch (value) {
    final String id when id.isNotEmpty => id,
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

  /// Язык при запуске — порядок в шапке файла (выбор этого телефона, если
  /// он достаётся учётке, уже в [chosen]).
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
  /// телефоне за этой учёткой (через [toSettings]) и уходит в кабинет на
  /// сервере. Сервер не ответил — не страшно: выбор помечен неотправленным,
  /// его довезёт [syncWith] при следующем выходе на связь, а ошибку игроку
  /// показывать незачем.
  void choose(BearLanguage value) {
    chosen = value;
    current = value;
    _adopted = false;
    _stored = value;
    _owner = playerId;
    // Без учётки отправлять некуда: выбор достанется учётке, которая
    // появится на этом телефоне (см. конструктор).
    _unsent = playerId != null;
    if (_unsent) unawaited(_deliver());
  }

  /// Довезти в кабинет выбор с этого телефона:
  /// - выбор этой учётки, который сервер ещё не принял (не было связи,
  ///   запрос не прошёл), — даже если в кабинете уже есть выбор: этот новее;
  /// - выбор без учётки (гостем без связи, прежней сборкой) — только если в
  ///   кабинете выбора нет; тогда он закрепляется за этой учёткой.
  /// Выбор другой учётки не отправляется никогда.
  ///
  /// Зовёт приложение, когда кабинет на связи: при запуске с сервером и
  /// после выхода на связь.
  Future<void> syncWith(AccountInfo account) {
    if (playerId == null) return Future<void>.value();
    if (_adopted) {
      if (account.localeChosen) return Future<void>.value();
      _adopted = false;
      _stored = chosen;
      _owner = playerId;
      _unsent = true;
      onStoredChanged?.call();
    }
    return _deliver();
  }

  Future<void> _deliver() => _sending = _sending.then((_) => _sendStored());

  /// Отправить выбор с телефона, если он этой учётки и сервер его ещё не
  /// принял. Шлётся последний выбор на момент отправки.
  Future<void> _sendStored() async {
    final value = _stored;
    final owner = _owner;
    final save = saveOnServer;
    if (value == null || owner == null || owner != playerId) return;
    if (!_unsent || save == null) return;
    try {
      await save(value.name);
    } on Object catch (error) {
      debugPrint('[TeddyTales] язык на сервере не сохранён: $error');
      return;
    }
    // Пока шёл запрос, игрок мог выбрать другой язык — тот ещё не отправлен.
    if (_stored != value || _owner != owner) return;
    _unsent = false;
    onStoredChanged?.call();
  }

  /// Язык для настроек телефона — только выбранный самим игроком, с id его
  /// учётки и отметкой «не отправлен». Иначе с первым же переключением
  /// уведомлений на телефоне застыл бы язык, который случайно был на
  /// экране, и стал бы главнее кабинета. Выбор другой учётки сохраняется
  /// как был. Прежний ключ остаётся как был, пока выбора нет.
  Map<String, dynamic> toSettings() => {
    if (_stored case final language?) ...{
      settingsKey: language.name,
      if (_owner case final owner?) ownerSettingsKey: owner,
      if (_unsent) unsentSettingsKey: true,
    } else if (_legacy case final legacy?)
      legacySettingsKey: legacy,
  };

  /// Настройки телефона после «Выйти» (и удаления учётки): забыть выбор без
  /// учётки и ключ прежних сборок — они были того, кто вышел, и не должны
  /// достаться следующей учётке. Выбор с id учётки остаётся: следующей он
  /// не достаётся, а вышедшему вернётся при входе (и доедет до сервера,
  /// если ещё не доехал).
  static Map<String, dynamic> afterSignOut(Map<String, dynamic> settings) {
    final owned = _id(settings[ownerSettingsKey]) != null;
    return {
      for (final entry in settings.entries)
        if (entry.key != legacySettingsKey &&
            (owned ||
                (entry.key != settingsKey && entry.key != unsentSettingsKey)))
          entry.key: entry.value,
    };
  }
}
