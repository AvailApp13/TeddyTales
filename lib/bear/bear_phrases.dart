import 'dart:math';

import 'bear_action.dart';
import 'bear_rig_spec.dart';

/// Языки интерфейса (КП 16.1).
enum BearLanguage { ru, en, zh }

/// Когда реплика уместна.
enum BearPhraseContext {
  /// Вход в игру.
  greeting,

  /// Вход после долгого перерыва (`kLongBreak`): «Я скучал», «Я вас ждал».
  /// Тест 06.12, U-42: новичку через 4 с после рождения мишка говорил «Ты
  /// пришёл! Я скучала» — «скучала» теперь только после долгого перерыва.
  greetingAfterBreak,

  /// Спокойное состояние, мишка просто живёт.
  idle,

  happy,
  sad,
  hungry,
  sleepy,
  dirty,

  afterFeed,
  afterWash,
  afterPlay,
  afterPet,
  afterWake,

  /// Пузырь инициативы (КП 3.4).
  invitePlay,
  inviteLearn,

  /// Взросление (КП 5.6).
  stageUp,

  /// Нужда ниже 15 — про мишку забыли (заказчик 27.09, живой мишка).
  forgotten,
}

/// Повод для реплики, который дало событие: покормили, помыли, поиграли,
/// погладили, проснулся, вырос (КП 13.3). До 17.11 пузырь знал только
/// настроение и просьбу, и 13 из 32 реплик не показывались никогда.
class BearPhraseCue {
  const BearPhraseCue(this.context, this.serial, this.at);

  final BearPhraseContext context;

  /// Номер события — два одинаковых повода подряд различимы.
  final int serial;

  /// Когда случилось: старый повод пузырь уже не вспоминает.
  final DateTime at;

  /// Сколько повод живёт. Покормили на кухне — «Вкусно!» ещё уместно,
  /// когда через полминуты вернулись в игровую, а через пять минут — нет.
  static const Duration fresh = Duration(seconds: 90);

  /// Что сказать после действия ухода, или `null`.
  static BearPhraseContext? afterAction(BearAction action) => switch (action) {
    BearAction.feed => BearPhraseContext.afterFeed,
    BearAction.wash => BearPhraseContext.afterWash,
    BearAction.play => BearPhraseContext.afterPlay,
    BearAction.pet => BearPhraseContext.afterPet,
    BearAction.wake => BearPhraseContext.afterWake,
    _ => null,
  };
}

/// Реплика питомца на трёх языках (КП 13.3, 13.4).
class BearPhrase {
  const BearPhrase(this.id, this.context, this.ru, this.en, this.zh);

  final String id;
  final BearPhraseContext context;
  final String ru;
  final String en;
  final String zh;

  /// [girl] — героиня JOY: по-русски о себе в женском роде. В английском
  /// и китайском рода у глагола и прилагательного нет.
  String text(BearLanguage language, {bool girl = false}) => switch (language) {
    // Реплику переписали в панели — женский вариант из кода к ней уже не
    // подходит, остаётся текст панели.
    BearLanguage.ru =>
      girl && BearPhrases._codeRu[id] == ru ? BearPhrases._girlRu[id] ?? ru : ru,
    BearLanguage.en => en,
    BearLanguage.zh => zh,
  };

  @override
  String toString() => 'BearPhrase($id)';
}

/// Каталог реплик питомца.
///
/// КП 13.3: «Реплики питомца — 30 на старте — пишет Исполнитель, стиль
/// согласуется с Заказчиком». Ниже — **черновик на согласование**: ровно 30
/// реплик, каждая на русском, английском и китайском (КП 13.4).
///
/// Тон выбран под аудиторию тамагочи: короткие фразы от первого лица, без
/// сложных конструкций, чтобы их можно было читать ребёнку вслух и чтобы они
/// влезали в пузырь на главном экране. Ни одна реплика не давит на пользователя
/// чувством вины — по КП 6.2 в игре нет болезней и смерти, мишка только грустит
/// и просит.
///
/// Когда стиль утвердят, тексты должны переехать в панель управления
/// (КП 15.5: загрузка реплик и текстов уведомлений) — здесь они лежат как
/// стартовый набор и как фолбэк на случай, если сервер недоступен (КП 1.1,
/// офлайн-режим).
abstract final class BearPhrases {
  /// Реплики девочки (героиня JOY с 14.10), где род меняется: «скучала»,
  /// «голодна», «подросла». Пол игрока приложение не знает (проверка
  /// 17.11), поэтому к игроку — без рода (тест 06.12, U-42: вместо «Ты
  /// пришёл!» — «Ура, ты здесь!»). Обращение — на «ты», мишка говорит сам
  /// (заказчик 16.12, п. 25 `docs/plan-2026-12-12.md`; до того с 06.12 по
  /// U-39 было «вы»).
  static const Map<String, String> _girlRu = {
    'greeting_1': 'Ура, ты здесь! Я скучала.',
    'greeting_3': 'Я тебя ждала.',
    'hungry_1': 'Я немного голодна…',
    'dirty_1': 'Кажется, я испачкалась.',
    'after_feed_2': 'Теперь я сытая и довольная.',
    'after_wash_1': 'Я чистенькая!',
    'after_wake_1': 'Доброе утро! Я выспалась.',
    'invite_play_2': 'Я нашла новую игру!',
    'stage_up_1': 'Смотри, я подросла!',
  };

  /// Прежние тексты реплик с обращением к игроку. Если панель отдаёт такой
  /// текст, его там не переписывали — он просто прежний, и звучит текст из
  /// кода (с 16.12 — на «ты», п. 25). Прежние — и на «ты» до 06.12, и на
  /// «вы» 06.12–16.12 (U-39; на сервере — миграции 0035, 0036). Строки
  /// сервера заменить на новые, когда заказчик установит сборку с ними
  /// (миграция 0045): сборка до 16.12 сверяет девочку с текстом панели и
  /// при новом тексте сказала бы «я скучал».
  static const Map<String, Set<String>> _legacyRu = {
    'greeting_1': {'Ура, вы здесь! Я скучал.'},
    'greeting_3': {'Я вас ждал.'},
    'happy_2': {'С вами весело!'},
    'sad_2': {'Побудьте со мной, пожалуйста.'},
    'after_pet_2': {'Я вас люблю.'},
    'invite_learn_1': {'Научите меня чему-нибудь?'},
    'stage_up_1': {'Смотрите, я подрос!'},
    'forgotten_1': {'Ты про меня забыл?', 'Вы про меня забыли?'},
  };

  static const List<BearPhrase> all = <BearPhrase>[
    // --- Приветствие ------------------------------------------------------
    // «Скучал» и «ждал» — только после долгого перерыва (тест 06.12, U-42;
    // на сервере — миграция 0035, контекст `greetingAfterBreak`).
    BearPhrase(
      'greeting_1',
      BearPhraseContext.greetingAfterBreak,
      'Ура, ты здесь! Я скучал.',
      "You're back! I missed you.",
      '你回来啦！我好想你。',
    ),
    BearPhrase(
      'greeting_2',
      BearPhraseContext.greeting,
      'Привет! Что будем делать?',
      'Hi! What shall we do?',
      '你好！我们做点什么呢？',
    ),
    BearPhrase(
      'greeting_3',
      BearPhraseContext.greetingAfterBreak,
      'Я тебя ждал.',
      'I was waiting for you.',
      '我一直在等你。',
    ),

    // --- Спокойное состояние ---------------------------------------------
    BearPhrase(
      'idle_1',
      BearPhraseContext.idle,
      'Тут так уютно.',
      "It's so cosy here.",
      '这里好舒服。',
    ),
    BearPhrase(
      'idle_2',
      BearPhraseContext.idle,
      'Посидим вместе?',
      'Shall we sit together?',
      '我们一起坐会儿好吗？',
    ),
    BearPhrase(
      'idle_3',
      BearPhraseContext.idle,
      'Я немного мечтаю.',
      "I'm daydreaming a little.",
      '我在发呆呢。',
    ),

    // --- Радость и грусть -------------------------------------------------
    BearPhrase(
      'happy_1',
      BearPhraseContext.happy,
      'Мне сегодня так хорошо!',
      'I feel so good today!',
      '我今天好开心！',
    ),
    BearPhrase(
      'happy_2',
      BearPhraseContext.happy,
      'С тобой весело!',
      "It's fun with you!",
      '和你在一起真开心！',
    ),
    BearPhrase(
      'sad_1',
      BearPhraseContext.sad,
      'Мне немножко грустно…',
      "I'm a little sad…",
      '我有点难过……',
    ),
    BearPhrase(
      'sad_2',
      BearPhraseContext.sad,
      'Побудь со мной, пожалуйста.',
      'Please stay with me.',
      '请陪陪我。',
    ),

    // --- Нужды ------------------------------------------------------------
    BearPhrase(
      'hungry_1',
      BearPhraseContext.hungry,
      'Я немного голоден…',
      "I'm a little hungry…",
      '我有点饿了……',
    ),
    BearPhrase(
      'hungry_2',
      BearPhraseContext.hungry,
      'В животике урчит.',
      'My tummy is rumbling.',
      '我的肚子咕咕叫。',
    ),
    BearPhrase(
      'hungry_3',
      BearPhraseContext.hungry,
      'А что у нас вкусненького?',
      'Is there something tasty?',
      '有什么好吃的吗？',
    ),
    BearPhrase(
      'sleepy_1',
      BearPhraseContext.sleepy,
      'Глазки закрываются…',
      'My eyes are closing…',
      '我的眼睛快睁不开了……',
    ),
    BearPhrase(
      'sleepy_2',
      BearPhraseContext.sleepy,
      'Пора в кроватку?',
      'Is it time for bed?',
      '该睡觉了吗？',
    ),
    BearPhrase(
      'dirty_1',
      BearPhraseContext.dirty,
      'Кажется, я испачкался.',
      'I think I got dirty.',
      '我好像弄脏了。',
    ),
    BearPhrase(
      'dirty_2',
      BearPhraseContext.dirty,
      'Хочу побрызгаться водичкой!',
      'I want to splash in the water!',
      '我想玩水！',
    ),

    // --- Реакции на действия ----------------------------------------------
    BearPhrase(
      'after_feed_1',
      BearPhraseContext.afterFeed,
      'Ммм, вкусно! Спасибо.',
      'Mmm, yummy! Thank you.',
      '嗯，真好吃！谢谢你。',
    ),
    BearPhrase(
      'after_feed_2',
      BearPhraseContext.afterFeed,
      'Теперь я сытый и довольный.',
      "Now I'm full and happy.",
      '我吃饱啦，好满足。',
    ),
    BearPhrase(
      'after_wash_1',
      BearPhraseContext.afterWash,
      'Я чистенький!',
      "I'm all clean!",
      '我干干净净啦！',
    ),
    BearPhrase(
      'after_wash_2',
      BearPhraseContext.afterWash,
      'Пахну свежестью.',
      'I smell so fresh.',
      '我身上香香的。',
    ),
    BearPhrase(
      'after_play_1',
      BearPhraseContext.afterPlay,
      'Ещё разок, ещё!',
      'Again, one more time!',
      '再来一次，再来！',
    ),
    BearPhrase(
      'after_play_2',
      BearPhraseContext.afterPlay,
      'Это было весело!',
      'That was fun!',
      '太好玩了！',
    ),
    BearPhrase(
      'after_pet_1',
      BearPhraseContext.afterPet,
      'Мне так приятно…',
      'That feels so nice…',
      '好舒服呀……',
    ),
    BearPhrase(
      'after_pet_2',
      BearPhraseContext.afterPet,
      'Я тебя люблю.',
      'I love you.',
      '我爱你。',
    ),
    BearPhrase(
      'after_wake_1',
      BearPhraseContext.afterWake,
      'Доброе утро! Я выспался.',
      'Good morning! I slept well.',
      '早上好！我睡得好香。',
    ),

    // --- Инициатива -------------------------------------------------------
    BearPhrase(
      'invite_play_1',
      BearPhraseContext.invitePlay,
      'Поиграем вместе?',
      'Shall we play together?',
      '我们一起玩好吗？',
    ),
    BearPhrase(
      'invite_play_2',
      BearPhraseContext.invitePlay,
      'Я нашёл новую игру!',
      'I found a new game!',
      '我发现了一个新游戏！',
    ),
    BearPhrase(
      'invite_learn_1',
      BearPhraseContext.inviteLearn,
      'Научишь меня чему-нибудь?',
      'Will you teach me something?',
      '你能教我点什么吗？',
    ),

    // --- Взросление -------------------------------------------------------
    BearPhrase(
      'stage_up_1',
      BearPhraseContext.stageUp,
      'Смотри, я подрос!',
      "Look, I've grown up!",
      '你看，我长大了！',
    ),

    // --- Про мишку забыли (нужда ниже 15) ---------------------------------
    BearPhrase(
      'forgotten_1',
      BearPhraseContext.forgotten,
      'Ты про меня помнишь?',
      'Do you still remember me?',
      '你还记得我吗？',
    ),
    BearPhrase(
      'forgotten_2',
      BearPhraseContext.forgotten,
      'Мне совсем плохо…',
      'I feel really bad…',
      '我很难受……',
    ),
  ];

  /// Реплики, которые сейчас в ходу: из панели управления, если она
  /// ответила (КП 15.3, таблица `phrases`), иначе — из кода.
  static List<BearPhrase> get current => _server ?? all;
  static List<BearPhrase>? _server;

  static final Map<String, String> _codeRu = {for (final p in all) p.id: p.ru};

  /// Взять реплики из панели: строки `{id, context, ru, en, zh, enabled}`.
  /// Выключенная в панели реплика не звучит; строка с незнакомым контекстом
  /// или пустым текстом пропускается. Реплики, которых в панели нет, — из
  /// кода. Если после этого у какого-то контекста не осталось ни одной
  /// реплики, для него берутся реплики из кода: мишка не должен замолчать
  /// из-за того, что в панели выключили всё.
  static void applyServer(Object? rows) {
    if (rows is! List) return;
    final byId = {for (final p in all) p.id: p};
    final off = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['id']?.toString();
      if (id == null) continue;
      if (row['enabled'] == false) {
        off.add(id);
        continue;
      }
      final context = BearPhraseContext.values
          .where((c) => c.name == row['context'])
          .firstOrNull;
      final en = row['en'], zh = row['zh'];
      var ru = row['ru'];
      if (context == null || ru is! String || en is! String || zh is! String) {
        continue;
      }
      // Прежний текст — не правка панели: звучит текст из кода.
      if (_legacyRu[id]?.contains(ru) ?? false) ru = _codeRu[id] ?? ru;
      if (ru.trim().isEmpty || en.trim().isEmpty || zh.trim().isEmpty) continue;
      byId[id] = BearPhrase(id, context, ru, en, zh);
    }
    off.forEach(byId.remove);
    final list = byId.values.toList();
    for (final c in BearPhraseContext.values) {
      if (list.any((p) => p.context == c)) continue;
      list.addAll(all.where((p) => p.context == c));
    }
    _server = list;
  }

  /// Забыть реплики панели — для тестов.
  static void resetServer() => _server = null;

  /// Реплики для контекста.
  static List<BearPhrase> forContext(BearPhraseContext context) =>
      current.where((phrase) => phrase.context == context).toList();

  /// Случайная реплика для контекста или `null`, если реплик нет.
  static BearPhrase? random(BearPhraseContext context, {Random? random}) {
    final candidates = forContext(context);
    if (candidates.isEmpty) return null;
    return candidates[(random ?? Random()).nextInt(candidates.length)];
  }

  /// Контекст, соответствующий состоянию покоя.
  static BearPhraseContext contextForMood(BearMood mood) => switch (mood) {
    BearMood.normal => BearPhraseContext.idle,
    BearMood.happy => BearPhraseContext.happy,
    BearMood.sad => BearPhraseContext.sad,
    BearMood.hungry => BearPhraseContext.hungry,
    BearMood.sleepy => BearPhraseContext.sleepy,
    BearMood.dirty => BearPhraseContext.dirty,
  };
}
