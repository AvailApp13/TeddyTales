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
    String? phone,
    Future<void> Function(String locale)? saveOnServer,
  }) => LanguageChoice(
    settings: settings,
    account: account,
    phone: phone,
    saveOnServer: saveOnServer,
  );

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

    test('выбор на этом телефоне главнее кабинета и телефона', () {
      expect(
        start(
          settings: {LanguageChoice.settingsKey: 'en'},
          account: chosenRu,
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
      final choice = start(
        settings: cache.loadSettings(),
        phone: 'ru',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(choice.current, BearLanguage.ru);
      expect(choice.toSettings(), isEmpty);

      choice.choose(BearLanguage.zh);
      expect(choice.current, BearLanguage.zh);
      expect(sent, ['zh']);

      // Так сохраняет приложение (main.dart): язык рядом с уведомлениями.
      await cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': true,
      });
      final next = start(
        settings: cache.loadSettings(),
        account: const AccountInfo(locale: 'ru', localeChosen: true),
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

    test('сервер не ответил — выбор остаётся, ошибки наружу нет', () async {
      final choice = start(
        phone: 'ru',
        saveOnServer: (_) async =>
            throw const ProgressStoreException('нет сети'),
      );
      choice.choose(BearLanguage.en);
      await Future<void>.delayed(Duration.zero);
      expect(choice.current, BearLanguage.en);
      expect(choice.toSettings(), {LanguageChoice.settingsKey: 'en'});
    });

    test('без сервера (хранилище в памяти) — только телефон', () async {
      final store = MemoryStore();
      final choice = start(phone: 'ru', saveOnServer: store.setLocale);
      choice.choose(BearLanguage.zh);
      await Future<void>.delayed(Duration.zero);
      expect(choice.toSettings(), {LanguageChoice.settingsKey: 'zh'});
    });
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
        phone: 'en',
        saveOnServer: save,
      );
      await choice.syncWith(serverRu);
      expect(sent, ['zh']);

      // В кабинете уже выбран язык — прежний ключ его не перезаписывает.
      sent.clear();
      const chosenRu = AccountInfo(locale: 'ru', localeChosen: true);
      final other = start(
        settings: legacy('zh'),
        account: chosenRu,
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
        phone: 'zh',
        saveOnServer: save,
      );
      await frozen.syncWith(serverRu);
      expect(sent, isEmpty);
    });

    test('цикл через кеш: прежний выбор переезжает в новый ключ', () async {
      final cache = await freshCache();
      await cache.saveSettings(legacy('zh'));
      final choice = start(
        settings: cache.loadSettings(),
        account: serverRu,
        phone: 'en',
      );
      // Так сохраняет приложение (main.dart) при любом изменении настроек.
      await cache.saveSettings({
        ...choice.toSettings(),
        'notifications': {'hungry': false},
        'quiet_hours': true,
      });
      final saved = cache.loadSettings();
      expect(saved[LanguageChoice.settingsKey], 'zh');
      expect(saved.containsKey(LanguageChoice.legacySettingsKey), isFalse);
      expect(
        start(settings: saved, account: serverRu, phone: 'en').current,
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
    });
  });

  group('Выбор доезжает до кабинета', () {
    test('сервер не принял выбор — довозится при следующем входе', () async {
      var online = false;
      final sent = <String>[];
      final choice = start(
        phone: 'ru',
        saveOnServer: (locale) async {
          if (!online) throw const ProgressStoreException('нет сети');
          sent.add(locale);
        },
      );
      choice.choose(BearLanguage.zh);
      await Future<void>.delayed(Duration.zero);
      expect(sent, isEmpty);

      online = true;
      // Кабинет выбора не знает — довозим.
      await choice.syncWith(const AccountInfo(locale: 'ru'));
      expect(sent, ['zh']);
      // Кабинет уже знает выбор — второй раз не шлём.
      await choice.syncWith(
        const AccountInfo(locale: 'zh', localeChosen: true),
      );
      expect(sent, ['zh']);
    });

    test('без выбора на телефоне в кабинет ничего не уходит', () async {
      final sent = <String>[];
      final choice = start(
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      await choice.syncWith(const AccountInfo(locale: 'ru'));
      expect(sent, isEmpty);
    });

    test('после «Пропустить» выбор с телефона — в новый кабинет', () async {
      final sent = <String>[];
      final choice = start(
        settings: {LanguageChoice.settingsKey: 'en'},
        // Новый кабинет: язык стартовой страницы, не выбранный.
        account: const AccountInfo(),
        phone: 'zh',
        saveOnServer: (locale) async => sent.add(locale),
      );
      expect(choice.current, BearLanguage.en);
      await choice.syncWith(const AccountInfo());
      expect(sent, ['en']);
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
