import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/backend/local_cache.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/backend/progress_store.dart';
import 'package:teddy_tales/backend/supabase_store.dart';
import 'package:teddy_tales/bear/bear_phrases.dart' show BearLanguage;
import 'package:teddy_tales/l10n/app_language.dart';

/// Язык игры (U-01, решение заказчика 06.12): новому аккаунту — язык
/// телефона, язык сервера главнее телефона, только если игрок выбрал его
/// сам, выбор в настройках — на сервер.
void main() {
  LanguageChoice start({
    Map<String, dynamic> settings = const {},
    AccountInfo account = const AccountInfo(),
    String? playerId,
    String? phone,
    Future<void> Function(String locale)? saveOnServer,
    void Function()? onStoredChanged,
  }) => LanguageChoice(
    settings: settings,
    account: account,
    playerId: playerId,
    phone: phone,
    saveOnServer: saveOnServer,
    onStoredChanged: onStoredChanged,
  );

  // Выбор на телефоне за учёткой [owner] (так пишет `toSettings`).
  Map<String, dynamic> own(
    String language,
    String owner, {
    bool unsent = false,
  }) => {
    LanguageChoice.settingsKey: language,
    LanguageChoice.ownerSettingsKey: owner,
    if (unsent) LanguageChoice.unsentSettingsKey: true,
  };

  // Дождаться отправок в кабинет (они идут по очереди, в микрозадачах).
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<LocalCache> freshCache() async {
    SharedPreferences.setMockInitialValues({});
    return LocalCache(await SharedPreferences.getInstance());
  }

  group('Язык при запуске', () {
    // Так сервер описывал каждую учётку до 0034: «ru», которого никто не
    // выбирал.
    const serverRu = AccountInfo(locale: 'ru');
    const chosenRu = AccountInfo(locale: 'ru', localeChosen: true);

    test('«ru» сервера, которого игрок не выбирал, не перебивает телефон', () {
      expect(start(account: serverRu, phone: 'zh').current, BearLanguage.zh);
      expect(start(account: serverRu, phone: 'en').current, BearLanguage.en);
      expect(start(account: serverRu, phone: 'ru').current, BearLanguage.ru);
    });

    test('язык, выбранный в кабинете, главнее телефона (новый телефон)', () {
      expect(start(account: chosenRu, phone: 'zh').current, BearLanguage.ru);
      expect(
        start(
          account: const AccountInfo(locale: 'zh', localeChosen: true),
          phone: 'en',
        ).current,
        BearLanguage.zh,
      );
    });

    test('выбор этой учётки на этом телефоне главнее кабинета и телефона', () {
      expect(
        start(
          settings: own('en', 'p1'),
          account: chosenRu,
          playerId: 'p1',
          phone: 'zh',
        ).current,
        BearLanguage.en,
      );
    });

    test('язык телефона не из трёх — английский; коды с регионом читаются', () {
      expect(start(phone: 'de').current, BearLanguage.en);
      expect(start(phone: null).current, BearLanguage.en);
      expect(LanguageChoice.parse('zh-Hans-CN'), BearLanguage.zh);
      expect(LanguageChoice.parse('en_US'), BearLanguage.en);
      expect(LanguageChoice.parse('fr'), isNull);
    });
  });

  group('Снимок сервера: выбран ли язык', () {
    test('старый снимок без locale_chosen — язык сервера не слушаем', () {
      final account = PetSnapshot.fromJson({
        'account': {'locale': 'ru'},
      }).account;
      expect(account.locale, 'ru');
      expect(account.localeChosen, isFalse);
      expect(start(account: account, phone: 'zh').current, BearLanguage.zh);
    });

    test('новая база: выбранный язык и его отметка доходят', () {
      final account = PetSnapshot.fromJson({
        'account': {'locale': 'zh', 'locale_chosen': true},
      }).account;
      expect(account.localeChosen, isTrue);
      expect(start(account: account, phone: 'ru').current, BearLanguage.zh);
    });

    test('новая база, язык не выбран: locale null — язык телефона', () {
      final account = PetSnapshot.fromJson({
        'account': {'locale': null, 'locale_chosen': false},
      }).account;
      expect(account.locale, isNull);
      expect(start(account: account, phone: 'en').current, BearLanguage.en);
    });

    test('отметка переживает кеш на телефоне', () async {
      final cache = await freshCache();
      await cache.save(
        PetSnapshot.fromJson({
          'pet': {'id': 'p1'},
          'account': {'locale': 'zh', 'locale_chosen': true},
        }),
      );
      final account = cache.load()!.account;
      expect(account.locale, 'zh');
      expect(account.localeChosen, isTrue);
    });
  });

  group('Выбор в настройках', () {
    test('уходит в кабинет на сервере и запоминается на телефоне', () async {
      final cache = await freshCache();
      final sent = <String>[];
      var stored = 0;
      final choice = start(
        settings: cache.loadSettings(),
        playerId: 'p1',
        phone: 'ru',
        saveOnServer: (locale) async => sent.add(locale),
        onStoredChanged: () => stored++,
      );
      expect(choice.current, BearLanguage.ru);
      expect(choice.toSettings(), isEmpty);

      choice.choose(BearLanguage.zh);
      expect(choice.current, BearLanguage.zh);
      // До ответа сервера выбор помечен неотправленным.
      expect(choice.toSettings(), own('zh', 'p1', unsent: true));
      await settle();
      expect(sent, ['zh']);
      // Сервер принял — отметка снята, приложение сохраняет настройки.
      expect(stored, 1);
      expect(choice.toSettings(), own('zh', 'p1'));

      // Так сохраняет приложение (main.dart): язык рядом с уведомлениями.
      await cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': true,
      });
      final next = start(
        settings: cache.loadSettings(),
        account: const AccountInfo(locale: 'ru', localeChosen: true),
        playerId: 'p1',
        phone: 'en',
      );
      expect(next.current, BearLanguage.zh);
    });

    test('без выбора язык на телефоне не застывает', () async {
      final cache = await freshCache();
      final choice = start(settings: cache.loadSettings(), phone: 'zh');
      // Игрок переключил уведомление — настройки сохранились без языка.
      await cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': false,
      });
      expect(cache.loadSettings().containsKey('language'), isFalse);
      expect(
        cache.loadSettings().containsKey(LanguageChoice.settingsKey),
        isFalse,
      );
      // На следующем запуске главнее язык, выбранный в кабинете.
      final next = start(
        settings: cache.loadSettings(),
        account: const AccountInfo(locale: 'en', localeChosen: true),
        phone: 'zh',
      );
      expect(next.current, BearLanguage.en);
    });

    test(
      'сервер не ответил — выбор остаётся неотправленным, ошибки наружу нет',
      () async {
        final choice = start(
          playerId: 'p1',
          phone: 'ru',
          saveOnServer: (_) async =>
              throw const ProgressStoreException('нет сети'),
        );
        choice.choose(BearLanguage.en);
        await settle();
        expect(choice.current, BearLanguage.en);
        expect(choice.toSettings(), own('en', 'p1', unsent: true));
      },
    );

    test('без связи (хранилище в памяти) — выбор ждёт сервера', () async {
      // Память не делает вид, что сохранила: иначе выбор без связи
      // считался бы принятым и терялся.
      final store = MemoryStore();
      await expectLater(
        store.setLocale('zh'),
        throwsA(isA<ProgressStoreException>()),
      );
      final choice = start(
        playerId: 'p1',
        phone: 'ru',
        saveOnServer: store.setLocale,
      );
      choice.choose(BearLanguage.zh);
      await settle();
      expect(choice.toSettings(), own('zh', 'p1', unsent: true));
    });

    test(
      'гость без связи (учётки нет) — выбор без id, отправлять некуда',
      () async {
        final sent = <String>[];
        final choice = start(
          phone: 'ru',
          saveOnServer: (locale) async => sent.add(locale),
        );
        choice.choose(BearLanguage.zh);
        await settle();
        expect(sent, isEmpty);
        expect(choice.toSettings(), {LanguageChoice.settingsKey: 'zh'});
      },
    );
  });

  group('Ключ прежних сборок на телефоне', () {
    // Так прежние сборки сохраняли настройки при «Да» в «Напоминать о
    // малыше?», переключателе уведомлений, тихих часах: язык на экране
    // рядом с уведомлениями, выбирал его игрок или нет.
    Map<String, dynamic> legacy(String language) => {
      LanguageChoice.legacySettingsKey: language,
      'notifications': {'hungry': true, 'play': true, 'sleep': true},
      'quiet_hours': true,
    };
    const serverRu = AccountInfo(locale: 'ru');

    test('застывший русский не перебивает язык телефона', () {
      for (final account in [const AccountInfo(), serverRu]) {
        final zh = start(settings: legacy('ru'), account: account, phone: 'zh');
        expect(zh.current, BearLanguage.zh);
        expect(zh.chosen, isNull);
        expect(
          start(settings: legacy('ru'), account: account, phone: 'en').current,
          BearLanguage.en,
        );
        expect(
          start(settings: legacy('ru'), account: account, phone: 'ru').current,
          BearLanguage.ru,
        );
      }
      expect(LanguageChoice.legacyChoice('ru', phone: 'zh'), isNull);
      expect(LanguageChoice.legacyChoice('ru', phone: 'ru'), isNull);
    });

    test('английский и китайский прежней сборки — выбор игрока', () {
      final zh = start(settings: legacy('zh'), account: serverRu, phone: 'en');
      expect(zh.current, BearLanguage.zh);
      expect(zh.chosen, BearLanguage.zh);
      final en = start(settings: legacy('en'), account: serverRu, phone: 'zh');
      expect(en.current, BearLanguage.en);
      expect(en.chosen, BearLanguage.en);
      // Стартовая страница (кабинета ещё нет) — тоже на выбранном.
      expect(
        start(settings: legacy('zh'), phone: 'ru').current,
        BearLanguage.zh,
      );
    });

    test('язык телефона в прежнем ключе — не выбор', () async {
      // С 06.12 прежняя сборка показывает язык телефона и пишет его в ключ
      // при любом изменении настроек.
      final sent = <String>[];
      final choice = start(
        settings: legacy('zh'),
        account: serverRu,
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(choice.current, BearLanguage.zh);
      expect(choice.chosen, isNull);
      await choice.syncWith(serverRu);
      expect(sent, isEmpty);
      // Ключ остаётся как был — новым выбором он не становится.
      expect(choice.toSettings(), {LanguageChoice.legacySettingsKey: 'zh'});
      expect(LanguageChoice.legacyChoice('en', phone: 'en_US'), isNull);
    });

    test('выбор в кабинете (новая сборка) новее прежнего ключа', () {
      final choice = start(
        settings: legacy('en'),
        account: const AccountInfo(locale: 'zh', localeChosen: true),
        phone: 'ru',
      );
      expect(choice.current, BearLanguage.zh);
      expect(choice.chosen, isNull);
    });

    test('новый ключ главнее прежнего', () {
      final choice = start(
        settings: {...legacy('zh'), LanguageChoice.settingsKey: 'ru'},
        account: serverRu,
        phone: 'en',
      );
      expect(choice.current, BearLanguage.ru);
    });

    test('прежний выбор уходит в кабинет, если там выбора нет', () async {
      final sent = <String>[];
      Future<void> save(String locale) async => sent.add(locale);

      final choice = start(
        settings: legacy('zh'),
        account: serverRu,
        playerId: 'p1',
        phone: 'en',
        saveOnServer: save,
      );
      await choice.syncWith(serverRu);
      expect(sent, ['zh']);
      // Закреплён за учёткой: прежний ключ больше не нужен.
      expect(choice.toSettings(), own('zh', 'p1'));

      // В кабинете уже выбран язык — прежний ключ его не перезаписывает.
      sent.clear();
      const chosenRu = AccountInfo(locale: 'ru', localeChosen: true);
      final other = start(
        settings: legacy('zh'),
        account: chosenRu,
        playerId: 'p1',
        phone: 'en',
        saveOnServer: save,
      );
      await other.syncWith(chosenRu);
      expect(sent, isEmpty);
      expect(other.current, BearLanguage.ru);

      // Застывший русский — не выбор: на сервер не уходит.
      final frozen = start(
        settings: legacy('ru'),
        account: serverRu,
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: save,
      );
      await frozen.syncWith(serverRu);
      expect(sent, isEmpty);
    });

    test('цикл через кеш: прежний выбор переезжает в новый ключ', () async {
      final cache = await freshCache();
      await cache.saveSettings(legacy('zh'));
      late final LanguageChoice choice;
      // Так сохраняет приложение (main.dart) при любом изменении настроек.
      Future<void> saveSettings() => cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': true,
      });
      choice = start(
        settings: cache.loadSettings(),
        account: serverRu,
        playerId: 'p1',
        phone: 'en',
        saveOnServer: (_) async {},
        onStoredChanged: () => unawaited(saveSettings()),
      );
      // Без связи прежний ключ лежит как был.
      await saveSettings();
      expect(cache.loadSettings()[LanguageChoice.legacySettingsKey], 'zh');
      // На связи — в кабинет и в новый ключ за этой учёткой.
      await choice.syncWith(serverRu);
      await settle();
      final saved = cache.loadSettings();
      expect(saved[LanguageChoice.settingsKey], 'zh');
      expect(saved[LanguageChoice.ownerSettingsKey], 'p1');
      expect(saved.containsKey(LanguageChoice.unsentSettingsKey), isFalse);
      expect(saved.containsKey(LanguageChoice.legacySettingsKey), isFalse);
      expect(
        start(
          settings: saved,
          account: serverRu,
          playerId: 'p1',
          phone: 'en',
        ).current,
        BearLanguage.zh,
      );
    });

    test('застывший русский хранится как был, пока игрок не выбрал', () async {
      final cache = await freshCache();
      await cache.saveSettings(legacy('ru'));
      final choice = start(
        settings: cache.loadSettings(),
        account: serverRu,
        phone: 'zh',
      );
      expect(choice.toSettings(), {LanguageChoice.legacySettingsKey: 'ru'});
      await cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': false,
      });
      // Следующий запуск — снова язык телефона.
      expect(
        start(
          settings: cache.loadSettings(),
          account: serverRu,
          phone: 'zh',
        ).current,
        BearLanguage.zh,
      );
      // Игрок выбрал сам — остаётся только новый ключ.
      choice.choose(BearLanguage.en);
      expect(choice.toSettings(), {LanguageChoice.settingsKey: 'en'});
      final signedIn = start(
        settings: legacy('ru'),
        account: serverRu,
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (_) async =>
            throw const ProgressStoreException('нет сети'),
      )..choose(BearLanguage.en);
      expect(signedIn.toSettings(), own('en', 'p1', unsent: true));
    });
  });

  group('Выбор доезжает до кабинета', () {
    test('сервер не принял выбор — довозится при следующем входе', () async {
      var online = false;
      final sent = <String>[];
      final choice = start(
        playerId: 'p1',
        phone: 'ru',
        saveOnServer: (locale) async {
          if (!online) throw const ProgressStoreException('нет сети');
          sent.add(locale);
        },
      );
      choice.choose(BearLanguage.zh);
      await settle();
      expect(sent, isEmpty);

      online = true;
      // Кабинет выбора не знает — довозим.
      await choice.syncWith(const AccountInfo(locale: 'ru'));
      expect(sent, ['zh']);
      // Сервер принял — второй раз не шлём.
      await choice.syncWith(
        const AccountInfo(locale: 'zh', localeChosen: true),
      );
      expect(sent, ['zh']);
      expect(choice.toSettings(), own('zh', 'p1'));
    });

    test('без выбора на телефоне в кабинет ничего не уходит', () async {
      final sent = <String>[];
      final choice = start(
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      await choice.syncWith(const AccountInfo(locale: 'ru'));
      expect(sent, isEmpty);
    });

    test(
      'выбор гостем без связи — в первый кабинет после «Пропустить»',
      () async {
        final sent = <String>[];
        // Гость без связи (учётки нет) выбрал английский.
        final settings = {LanguageChoice.settingsKey: 'en'};
        // Стартовая страница — на нём же (и регистрация с неё).
        expect(start(settings: settings, phone: 'zh').current, BearLanguage.en);
        final choice = start(
          settings: settings,
          // Новый кабинет: язык стартовой страницы, не выбранный.
          account: const AccountInfo(),
          playerId: 'new',
          phone: 'zh',
          saveOnServer: (locale) async => sent.add(locale),
        );
        expect(choice.current, BearLanguage.en);
        await choice.syncWith(const AccountInfo());
        expect(sent, ['en']);
        expect(choice.toSettings(), own('en', 'new'));
      },
    );

    test('в кабинете выбран ru, на телефоне en не дошёл — довозится', () async {
      // Проверка 06.12 (r2): выбор без связи терялся, если в кабинете уже
      // был выбор.
      const chosenRu = AccountInfo(locale: 'ru', localeChosen: true);
      final cache = await freshCache();
      final offline = start(
        settings: cache.loadSettings(),
        account: chosenRu,
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (_) async =>
            throw const ProgressStoreException('нет сети'),
      );
      expect(offline.current, BearLanguage.ru);
      offline.choose(BearLanguage.en);
      await settle();
      await cache.saveSettings(offline.toSettings());

      // Следующий запуск со связью: кабинет всё ещё говорит «ru, выбран».
      final sent = <String>[];
      final online = start(
        settings: cache.loadSettings(),
        account: chosenRu,
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(online.current, BearLanguage.en);
      await online.syncWith(chosenRu);
      expect(sent, ['en']);
      expect(online.toSettings(), own('en', 'p1'));
      // Принятый выбор второй раз не шлётся.
      await online.syncWith(
        const AccountInfo(locale: 'en', localeChosen: true),
      );
      expect(sent, ['en']);
    });

    test('выбор с другого телефона не перезаписывается принятым', () async {
      final sent = <String>[];
      final choice = start(
        settings: own('en', 'p1'),
        account: const AccountInfo(locale: 'zh', localeChosen: true),
        playerId: 'p1',
        phone: 'ru',
        saveOnServer: (locale) async => sent.add(locale),
      );
      await choice.syncWith(
        const AccountInfo(locale: 'zh', localeChosen: true),
      );
      expect(sent, isEmpty);
    });

    test('быстрые выборы подряд — по очереди, последний остаётся', () async {
      final sent = <String>[];
      final gates = <Completer<void>>[];
      final choice = start(
        playerId: 'p1',
        phone: 'ru',
        saveOnServer: (locale) {
          sent.add(locale);
          final gate = Completer<void>();
          gates.add(gate);
          return gate.future;
        },
      );
      choice.choose(BearLanguage.en);
      await settle();
      choice.choose(BearLanguage.zh);
      await settle();
      // Второй запрос ждёт ответа на первый.
      expect(sent, ['en']);
      gates.first.complete();
      await settle();
      // Ответ на «en» не снимает отметку с «zh».
      expect(choice.toSettings(), own('zh', 'p1', unsent: true));
      expect(sent, ['en', 'zh']);
      gates.last.complete();
      await settle();
      expect(choice.toSettings(), own('zh', 'p1'));
    });

    test('выбор без учётки — не учётке со своим выбором в кабинете', () async {
      // Кеш без связи говорил «не выбран», а свежий кабинет уже знает выбор.
      final sent = <String>[];
      final choice = start(
        settings: {LanguageChoice.settingsKey: 'en'},
        account: const AccountInfo(),
        playerId: 'p1',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      await choice.syncWith(
        const AccountInfo(locale: 'ru', localeChosen: true),
      );
      expect(sent, isEmpty);
      expect(choice.toSettings(), {LanguageChoice.settingsKey: 'en'});
    });
  });

  group('Один телефон — несколько учёток', () {
    test('выбор другой учётки не берётся и в кабинет не уходит', () async {
      // Проверка 06.12 (r2), сценарий 1: китайский телефон, гость A выбрал
      // English → «Выйти» → вход в B, у которой язык не выбран.
      final sent = <String>[];
      final b = start(
        settings: own('en', 'A'),
        account: const AccountInfo(),
        playerId: 'B',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(b.current, BearLanguage.zh);
      expect(b.chosen, isNull);
      await b.syncWith(const AccountInfo());
      expect(sent, isEmpty);
      // Выбор A хранится как был.
      expect(b.toSettings(), own('en', 'A'));
    });

    test('у другой учётки — её выбор из кабинета', () {
      // Сценарий 2: русский телефон, гость A выбрал 中文 → «Выйти» → вход в
      // B, у которой в кабинете выбран English.
      final b = start(
        settings: own('zh', 'A'),
        account: const AccountInfo(locale: 'en', localeChosen: true),
        playerId: 'B',
        phone: 'ru',
      );
      expect(b.current, BearLanguage.en);
    });

    test('неотправленный выбор другой учётки тоже не уходит', () async {
      final sent = <String>[];
      final b = start(
        settings: own('en', 'A', unsent: true),
        account: const AccountInfo(locale: 'ru', localeChosen: true),
        playerId: 'B',
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(b.current, BearLanguage.ru);
      await b.syncWith(const AccountInfo(locale: 'ru', localeChosen: true));
      expect(sent, isEmpty);
      // B выбрал свой — теперь на телефоне его выбор.
      b.choose(BearLanguage.zh);
      await settle();
      expect(sent, ['zh']);
      expect(b.toSettings(), own('zh', 'B'));
    });

    test(
      '«Выйти»: стартовая — на языке телефона, вернувшемуся — его выбор',
      () async {
        final cache = await freshCache();
        await cache.saveSettings({
          ...own('en', 'A', unsent: true),
          'notifications': {'hungry': false},
          'quiet_hours': true,
        });
        // Так чистит настройки приложение (`AppRoot._signOut`).
        await cache.saveSettings(
          LanguageChoice.afterSignOut(cache.loadSettings()),
        );
        final after = cache.loadSettings();
        expect(after['notifications'], {'hungry': false});
        expect(after[LanguageChoice.ownerSettingsKey], 'A');

        // Стартовая страница (учётки нет): язык телефона, не выбор A.
        final startPage = start(settings: after, phone: 'zh');
        expect(startPage.current, BearLanguage.zh);

        // A вошёл снова: его выбор, и неотправленный — в кабинет.
        final sent = <String>[];
        final a = start(
          settings: after,
          account: const AccountInfo(locale: 'ru', localeChosen: true),
          playerId: 'A',
          phone: 'zh',
          saveOnServer: (locale) async => sent.add(locale),
        );
        expect(a.current, BearLanguage.en);
        await a.syncWith(const AccountInfo(locale: 'ru', localeChosen: true));
        expect(sent, ['en']);
      },
    );

    test('«Выйти» забывает выбор без учётки и прежний ключ', () {
      expect(
        LanguageChoice.afterSignOut({
          LanguageChoice.legacySettingsKey: 'en',
          'notifications': {'hungry': true},
          'quiet_hours': false,
        }),
        {
          'notifications': {'hungry': true},
          'quiet_hours': false,
        },
      );
      expect(
        LanguageChoice.afterSignOut({
          LanguageChoice.settingsKey: 'zh',
          LanguageChoice.unsentSettingsKey: true,
          'quiet_hours': true,
        }),
        {'quiet_hours': true},
      );
      expect(
        LanguageChoice.afterSignOut(own('zh', 'A', unsent: true)),
        own('zh', 'A', unsent: true),
      );
    });

    test('стартовая после «Выйти» и регистрация — один язык', () async {
      // Китайский телефон, A выбрал English и вышел. Стартовая по-китайски
      // (с неё же язык регистрации) — и новый гость тоже по-китайски.
      final settings = LanguageChoice.afterSignOut(own('en', 'A'));
      final startPage = start(settings: settings, phone: 'zh');
      expect(startPage.current, BearLanguage.zh);
      final guest = start(
        settings: settings,
        account: const AccountInfo(),
        playerId: 'C',
        phone: 'zh',
      );
      expect(guest.current, BearLanguage.zh);
    });
  });

  group('Метаданные регистрации', () {
    tearDown(() => SupabaseStore.signUpLocale = null);

    test('язык стартовой страницы уходит в регистрацию', () {
      for (final code in ['ru', 'en', 'zh']) {
        SupabaseStore.signUpLocale = code;
        final data = SupabaseStore.signUpData();
        expect(data['locale'], code);
        // Пояс для знака зодиака — как раньше (миграция 0011).
        expect(data['tz_offset_min'], isA<int>());
      }
    });

    test('язык не из трёх или не задан — поля нет', () {
      SupabaseStore.signUpLocale = 'de';
      expect(SupabaseStore.signUpData().containsKey('locale'), isFalse);
      SupabaseStore.signUpLocale = null;
      expect(SupabaseStore.signUpData().containsKey('locale'), isFalse);
      expect(SupabaseStore.signUpData()['tz_offset_min'], isA<int>());
    });
  });
}
