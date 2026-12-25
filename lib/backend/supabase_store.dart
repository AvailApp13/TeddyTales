import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'apple_sign_in.dart';
import 'store_purchases.dart';

import '../bear/bear_action.dart';
import 'email_auth.dart';
import '../game/referral_info.dart';
import 'pet_snapshot.dart';
import 'progress_store.dart';
import 'telemetry.dart';

/// Настройки подключения к бэкенду.
///
/// Публичный ключ лежит в коде намеренно — он для того и предназначен.
/// Секретом является не он, а построчная защита в базе: с этим ключом
/// клиент видит ровно свои строки и ничего сверх. Прятать его в переменную
/// окружения бессмысленно: он всё равно уедет в собранное приложение,
/// откуда его достаёт любой желающий за минуту.
///
/// Меняются оба значения через `--dart-define`, чтобы тестовый стенд можно
/// было собрать без правки кода.
abstract final class BackendConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://biqjakknougolmnaqyae.supabase.co',
  );

  /// Публикуемый ключ. Именно `sb_publishable_...`, а не старый `anon`:
  /// прежний был подписанным токеном с зашитым сроком жизни и менялся
  /// только вместе со всеми остальными ключами проекта, новый отзывается
  /// поодиночке.
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_UVdA-oyQugyYYxj5a3jBQw_R--Ruj65',
  );

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
}

/// Что запуску нужно от сервера: вход, загрузка мишки, учётная запись. В
/// приложении — [SupabaseStore]; в тестах запуска — подмена с задержками
/// вместо настоящей сети (`test/fast_start_test.dart`).
abstract interface class BootBackend implements ProgressStore, AccountAuth {
  /// Id игрока, если на телефоне есть его вход (и без связи тоже).
  String? get playerId;
}

/// Прогресс на сервере (КП 1.4).
///
/// Класс намеренно тонкий: он переводит вызовы в запросы и обратно, но сам
/// ничего не считает. Вся игровая арифметика — начисление монет, падение
/// показателей, цена предмета — живёт в функциях базы, потому что считать
/// это на клиенте значит позволить клиенту считать это как ему выгодно.
class SupabaseStore implements BootBackend {
  SupabaseStore(this._client);

  /// Поднимает Supabase и отдаёт хранилище. Вызывается один раз при старте.
  static Future<SupabaseStore> connect() async {
    await Supabase.initialize(
      url: BackendConfig.url,
      publishableKey: BackendConfig.publishableKey,
    );
    return SupabaseStore(Supabase.instance.client);
  }

  final SupabaseClient _client;

  String? _petId;

  @override
  bool get isSignedIn => _client.auth.currentSession != null;

  /// Id игрока, под которым вошли на этом телефоне (сохранённый вход есть и
  /// без связи). `null` — не входили.
  @override
  String? get playerId => _client.auth.currentUser?.id;

  @override
  Future<void> signIn() async {
    if (isSignedIn) return;
    try {
      await _client.auth.signInAnonymously(data: signUpData());
    } on Object catch (error) {
      throw ProgressStoreException('Не удалось войти', cause: error);
    }
  }

  // --- Почта (КП 1.3) ------------------------------------------------------

  /// Язык, на котором человек сейчас видит приложение (стартовую страницу):
  /// язык телефона или выбранный на этом телефоне без учётки (гостем без
  /// связи; выбор другой учётки стартовой странице не достаётся —
  /// `LanguageChoice`). Ставит приложение при запуске (`main.dart`). Полем
  /// класса, а не экземпляра: «Пропустить» перезапускает приложение с новым
  /// хранилищем (`Bootstrap.start(guest: true)`), а язык должен дойти до
  /// регистрации.
  static String? signUpLocale;

  /// Метаданные регистрации (гость и почта). Пояс нужен серверу, чтобы знак
  /// зодиака считался по дате у человека, а не по Гринвичу (миграция 0011).
  /// Язык — чтобы новый аккаунт записал язык телефона, а не «ru» (U-01,
  /// миграция 0034); только один из трёх, иначе сервер оставит прежний.
  @visibleForTesting
  static Map<String, dynamic> signUpData() => {
    'tz_offset_min': DateTime.now().timeZoneOffset.inMinutes,
    if (signUpLocale case 'ru' || 'en' || 'zh') 'locale': signUpLocale,
  };

  @override
  Future<SignUpOutcome> signUpWithEmail(String email, String password) async {
    final AuthResponse response;
    try {
      response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: signUpData(),
      );
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
    // При включённом подтверждении Supabase на занятую почту не говорит
    // «занято» — чтобы по форме нельзя было перебирать чужие адреса, — а
    // отдаёт пользователя без способов входа. Так и узнаём.
    final identities = response.user?.identities;
    if (response.session == null && identities != null && identities.isEmpty) {
      throw const EmailAuthException(EmailAuthError.alreadyRegistered);
    }
    _petId = null;
    return response.session != null
        ? SignUpOutcome.signedIn
        : SignUpOutcome.confirmEmail;
  }

  /// Что продаётся за деньги (КП 11.3, миграция 0026). Пусто — ничего.
  Future<Map<String, StoreProduct>> storeProducts() async {
    final raw = await _client.rpc<dynamic>('store_products');
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          '${e.key}': StoreProduct.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          ),
    };
  }

  /// Чек магазина → функция verify-purchase → выданная покупка.
  Future<StoreGrant> verifyStorePurchase(StoreReceipt receipt) async {
    final response = await _client.functions.invoke(
      'verify-purchase',
      body: receipt.toJson(),
    );
    final data = response.data;
    if (response.status != 200 || data is! Map) {
      throw ProgressStoreException('Чек не проверен: ${response.status}');
    }
    return StoreGrant.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<bool> signInWithApple() async {
    final AppleCredential? credential;
    try {
      credential = await requestAppleCredential();
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
    if (credential == null) return false;
    try {
      final user = _client.auth.currentUser;
      if (user != null && user.isAnonymous) {
        // Гость привязывает Apple к своему же кабинету: тот же id — тот
        // же мишка, монеты и вещи.
        await _client.auth.linkIdentityWithIdToken(
          provider: OAuthProvider.apple,
          idToken: credential.idToken,
          nonce: credential.rawNonce,
        );
      } else {
        await _client.auth.signInWithIdToken(
          provider: OAuthProvider.apple,
          idToken: credential.idToken,
          nonce: credential.rawNonce,
        );
        _petId = null;
      }
      return true;
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
  }

  @override
  bool get hasApple =>
      _client.auth.currentUser?.identities?.any((i) => i.provider == 'apple') ??
      false;

  @override
  Future<SignUpOutcome> linkEmail(String email, String password) async {
    final address = email.trim();
    final UserResponse response;
    try {
      // Один запрос: гость получает почту и пароль и перестаёт быть
      // гостем, id прежний (проверено на сервере 29.11: после входа по
      // почте — тот же кабинет и тот же мишка).
      response = await _client.auth.updateUser(
        UserAttributes(email: address, password: password),
      );
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
    final user = response.user;
    // Включат подтверждение почты — адрес встанет только по письму, а
    // пока лежит в «новой почте».
    return user != null && !user.isAnonymous && user.email == address
        ? SignUpOutcome.signedIn
        : SignUpOutcome.confirmEmail;
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      _petId = null;
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
  }

  @override
  Future<void> verifySignUpCode(String email, String code) async {
    try {
      await _client.auth.verifyOTP(
        type: OtpType.signup,
        email: email.trim(),
        token: code.trim(),
      );
      _petId = null;
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
  }

  @override
  Future<void> resendConfirmation(String email) async {
    try {
      await _client.auth.resend(type: OtpType.signup, email: email.trim());
    } on AuthException catch (error) {
      throw EmailAuthException(
        emailErrorFromCode(error.code, statusCode: error.statusCode),
        cause: error,
      );
    } on Object catch (error) {
      throw EmailAuthException(EmailAuthError.network, cause: error);
    }
  }

  @override
  Future<void> signOut() async {
    _petId = null;
    try {
      await _client.auth.signOut();
    } on Object catch (error) {
      // Без сети сервер о выходе не узнает, но на устройстве сессию снять
      // надо в любом случае — человек нажал «Выйти».
      debugPrint('[TeddyTales] выход без сервера: $error');
      await _client.auth.signOut(scope: SignOutScope.local);
    }
  }

  @override
  Future<PetSnapshot> load() async {
    // Вход в личный кабинет. Сервер сам находит мишку того, кто вошёл
    // (кабинет создаётся вместе с учётной записью, КП 2.4), отмечает визит
    // и отдаёт снимок. Отсюда же берётся id мишки для всех действий.
    // Пояс — для распорядка дня: завтрак, обед, ужин и «пора спать» по
    // местному времени (миграция 0016).
    final snapshot = await loadTogether(
      account: () => _snapshot('open_account', {
        'p_tz_offset_min': DateTime.now().timeZoneOffset.inMinutes,
      }),
      slots: _roomSlots,
    );
    _petId = snapshot.petId;
    return snapshot;
  }

  /// Мишка и места вещей — двумя запросами одновременно, а не по очереди
  /// (план 12.12, быстрый запуск): из Китая до Сингапура запрос идёт
  /// 3–6 с, и по очереди загрузка не укладывалась в 8 с запуска. Места
  /// вещей мишки не ждут: им нужен только вход (`room_layout` по id
  /// игрока), а стартовую комнату сервер ставит ещё при регистрации.
  @visibleForTesting
  static Future<PetSnapshot> loadTogether({
    required Future<PetSnapshot> Function() account,
    required Future<Map<String, String>> Function() slots,
  }) async {
    // Места ошибок не бросают (`_roomSlots` ловит их сам): если мишка не
    // пришёл, брошенный запрос мест никого не роняет.
    final places = slots();
    final snapshot = await account();
    if (snapshot.petId.isEmpty) {
      throw const ProgressStoreException(
        'open_account вернула снимок без мишки',
      );
    }
    return snapshot.copyWith(slots: await places);
  }

  /// Где что стоит в игровой (`room_layout.slot`, миграция 0032): снимок
  /// функций места не несёт, дочитывается здесь. Без колонки или без сети
  /// — пусто: вещи, как раньше, ждут в ленте, вход не ломается.
  Future<Map<String, String>> _roomSlots() async {
    final player = _client.auth.currentUser?.id;
    if (player == null) return const {};
    try {
      final rows = await _client
          .from('room_layout')
          .select('item_id, slot')
          .eq('player_id', player)
          .not('slot', 'is', null);
      return {
        for (final row in rows)
          if (row['slot'] case final String slot)
            slot: row['item_id'].toString(),
      };
    } on Object catch (error) {
      debugPrint('[TeddyTales] места вещей не прочитаны: $error');
      return const {};
    }
  }

  Future<String> _pet() async => _petId ?? (await load()).petId;

  @override
  Future<PetSnapshot> recordCare(BearAction action) async {
    final id = await _pet();
    return _snapshot('record_care', {
      'p_pet_id': id,
      'p_action': _actionName(action),
    });
  }

  @override
  Future<PetSnapshot> buyItem(String itemId) async {
    final id = await _pet();
    return _snapshot('buy_item', {'p_pet_id': id, 'p_item_id': itemId});
  }

  @override
  Future<PetSnapshot> feedDish(String dishId) async {
    final id = await _pet();
    return _snapshot('feed_dish', {'p_pet_id': id, 'p_dish_id': dishId});
  }

  @override
  Future<PetSnapshot> completeRecipe(String recipeId) async {
    final id = await _pet();
    return _snapshot('complete_recipe', {
      'p_pet_id': id,
      'p_recipe_id': recipeId,
    });
  }

  @override
  Future<PetSnapshot> claimDailyGift() async {
    final id = await _pet();
    return _snapshot('claim_daily_gift', {'p_pet_id': id});
  }

  @override
  Future<PetSnapshot> restoreGiftStreak() async {
    final id = await _pet();
    return _snapshot('restore_gift_streak', {'p_pet_id': id});
  }

  @override
  Future<ReferralInfo> referral() async {
    try {
      final result = await _client.rpc<dynamic>('my_referral');
      if (result is! Map) {
        throw ProgressStoreException('my_referral вернула не объект: $result');
      }
      return ReferralInfo.fromJson(Map<String, dynamic>.from(result));
    } on ProgressStoreException {
      rethrow;
    } on PostgrestException catch (error) {
      throw ProgressStoreException(
        'Ошибка вызова my_referral',
        cause: error,
        code: error.code,
      );
    } on Object catch (error) {
      throw ProgressStoreException('Ошибка вызова my_referral', cause: error);
    }
  }

  @override
  Future<PetSnapshot> redeemReferral(String code) =>
      _snapshot('redeem_referral', {'p_code': code});

  @override
  Future<PetSnapshot> completeLevel(String categoryId, int level) async {
    final id = await _pet();
    return _snapshot('complete_level', {
      'p_pet_id': id,
      'p_category': categoryId,
      'p_level': level,
    });
  }

  @override
  Future<PetSnapshot> renamePet(String name, {String locale = 'ru'}) async {
    final id = await _pet();
    return _snapshot('rename_pet', {
      'p_pet_id': id,
      'p_name': name,
      'p_locale': locale,
    });
  }

  @override
  Future<void> setPlaced(
    String itemId, {
    required bool placed,
    String? slot,
  }) async {
    final player = _client.auth.currentUser?.id;
    if (player == null) {
      throw const ProgressStoreException('setPlaced без входа');
    }
    try {
      if (placed) {
        final row = {'player_id': player, 'item_id': itemId};
        try {
          // Место в игровой (миграция 0032). Стены и пол — без места.
          await _client.from('room_layout').upsert({...row, 'slot': ?slot});
        } on PostgrestException catch (error) {
          // Сервер без колонки `slot` (0032 ещё не применена): вещь
          // сохраняется как раньше, без места, — выставление не теряется.
          if (slot == null) rethrow;
          debugPrint('[TeddyTales] место вещи не сохранено: ${error.message}');
          await _client.from('room_layout').upsert(row);
        }
      } else {
        await _client
            .from('room_layout')
            .delete()
            .eq('player_id', player)
            .eq('item_id', itemId);
      }
    } on PostgrestException catch (error) {
      // Сервер ответил отказом (42501 — вещи нет в инвентаре): по коду
      // отложенное отличает отказ от обрыва связи (`Outbox.refused`).
      throw ProgressStoreException(
        'Не удалось изменить обстановку',
        cause: error,
        code: error.code,
      );
    } on Object catch (error) {
      throw ProgressStoreException(
        'Не удалось изменить обстановку',
        cause: error,
      );
    }
  }

  @override
  Future<Map<String, dynamic>> config() async {
    // Четыре таблицы — одновременно, а не по очереди (план 12.12): при
    // медленной связи цены и тексты приходят за время одного запроса.
    // Тексты ошибок не бросают (`_content` ловит их сам).
    final phrases = _content('phrases');
    final notificationTexts = _content('notification_texts');
    final eduTasks = _content('edu_tasks');
    try {
      final rows = await _client.from('game_config').select('key, value');
      return {
        for (final row in rows) row['key'].toString(): row['value'],
        // Реплики и тексты уведомлений из панели (КП 15.3) — рядом с
        // настройками, под своими ключами. Не прочитались — приложение
        // говорит текстами из кода, настройки от этого не страдают.
        kPhrasesKey: await phrases,
        kNotificationTextsKey: await notificationTexts,
        kEduTasksKey: await eduTasks,
      };
    } on Object catch (error) {
      throw ProgressStoreException(
        'Не удалось прочитать настройки',
        cause: error,
      );
    }
  }

  Future<List<dynamic>?> _content(String table) async {
    try {
      return await _client.from(table).select();
    } on Object catch (error) {
      debugPrint('Таблица $table не прочиталась: $error');
      return null;
    }
  }

  @override
  Future<void> registerPushToken({
    required String token,
    required String platform,
    required String locale,
    required List<String> kinds,
    int? utcOffsetMinutes,
    bool quietHours = true,
  }) async {
    try {
      await _client.rpc<dynamic>(
        'register_push_token',
        params: {
          'p_token': token,
          'p_platform': platform,
          'p_locale': locale,
          'p_kinds': kinds,
        },
      );
      // Отдельным вызовом: функция появилась в миграции 0032, и сервер без
      // неё не должен ломать саму регистрацию адреса.
      try {
        await _client.rpc<dynamic>(
          'set_push_quiet',
          params: {
            'p_token': token,
            'p_utc_offset': utcOffsetMinutes,
            'p_quiet': quietHours,
          },
        );
      } on PostgrestException catch (error) {
        debugPrint('Тихие часы для push не сохранены: $error');
      }
    } on Object catch (error) {
      throw ProgressStoreException(
        'Не удалось сохранить адрес для уведомлений',
        cause: error,
      );
    }
  }

  @override
  Future<void> setLocale(String locale) async {
    try {
      await _client.rpc<dynamic>('set_locale', params: {'p_locale': locale});
    } on Object catch (error) {
      throw ProgressStoreException('Не удалось сохранить язык', cause: error);
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await _client.rpc<dynamic>('delete_my_account');
    } on PostgrestException catch (error) {
      throw ProgressStoreException(
        'Не удалось удалить аккаунт',
        cause: error,
        code: error.code,
      );
    } on Object catch (error) {
      throw ProgressStoreException('Не удалось удалить аккаунт', cause: error);
    }
    _petId = null;
    // Учётной записи больше нет, её сессия недействительна. Выходим только
    // здесь, на устройстве: на сервере выходить уже некому.
    await _client.auth.signOut(scope: SignOutScope.local);
  }

  Future<PetSnapshot> _snapshot(
    String function,
    Map<String, dynamic> params,
  ) async {
    try {
      final result = await _client.rpc<dynamic>(function, params: params);
      if (result is! Map) {
        throw ProgressStoreException('$function вернула не объект: $result');
      }
      return PetSnapshot.fromJson(Map<String, dynamic>.from(result));
    } on ProgressStoreException {
      rethrow;
    } on PostgrestException catch (error) {
      // Сервер ответил отказом: код TT402 «не хватает монет» и прочие —
      // по ним приложение отличает отказ от обрыва связи. Отказы игры (TT…)
      // — не ошибки; остальное уходит в админку (0046).
      if (!(error.code ?? '').startsWith('TT')) {
        Telemetry.report('server', '$function: ${error.code} ${error.message}');
      }
      throw ProgressStoreException(
        'Ошибка вызова $function',
        cause: error,
        code: error.code,
      );
    } on Object catch (error, stack) {
      Telemetry.report(
        Telemetry.classify(error.toString(), stack),
        '$function: $error',
        stack,
      );
      throw ProgressStoreException('Ошибка вызова $function', cause: error);
    }
  }

  /// Имя действия в базе. Совпадает с именем варианта в Dart, но проверено
  /// явно: перечисление в базе не примет незнакомое слово, и лучше увидеть
  /// это здесь, чем поймать ошибку транзакции.
  static String _actionName(BearAction action) => switch (action) {
    BearAction.feed => 'feed',
    BearAction.wash => 'wash',
    BearAction.sleep => 'sleep',
    BearAction.wake => 'wake',
    BearAction.play => 'play',
    BearAction.pet => 'pet',
    BearAction.learn => 'learn',
    BearAction.dressUp => 'dress',
    BearAction.decorate => 'decorate',
  };
}
