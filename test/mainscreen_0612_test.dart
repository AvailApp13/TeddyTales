import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_phrases.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/game/app_section.dart';
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/learning_content.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/l10n/sections_l10n.dart';
import 'package:teddy_tales/notifications/smart_texts.dart';
import 'package:teddy_tales/theme/app_colors.dart';
import 'package:teddy_tales/theme/app_theme.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/fade_swap.dart';
import 'package:teddy_tales/widgets/kitchen_hint.dart';
import 'package:teddy_tales/widgets/paw_menu.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/pet_speech_bubble.dart';
import 'package:teddy_tales/widgets/scene_label.dart';
import 'package:teddy_tales/widgets/sleeping_elsewhere.dart';
import 'package:teddy_tales/widgets/top_toast.dart';

/// Исправления главного экрана по пользовательскому тесту 06.12
/// (`docs/ux-test-2026-12-06.md`): U-13, U-14, U-36, U-39, U-40, U-43,
/// U-44, U-45, U-46, U-47, U-52, U-53 — каждое по решению заказчика.
void main() {
  Widget app(Widget child, {Locale locale = const Locale('ru'), Size? size}) =>
      MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      );

  Future<void> phone(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  group('U-13: меню лапы выше ленты эмоций', () {
    // Лента на телефоне: низ — 102 от низа экрана, высота — 86.
    const stripTop = 102.0 + 86;
    const titles = ['Обставить', 'Магазин', 'Обучение', 'Мишки'];

    Future<void> open(WidgetTester tester, {required double clearance}) async {
      await phone(tester, const Size(375, 667));
      await tester.pumpWidget(
        app(
          PawMenu(
            stage: BearStage.adult,
            onSelected: (_) {},
            clearance: clearance,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.pets_rounded));
      await tester.pumpAndSettle();
    }

    testWidgets('все кружки с подписями — над лентой', (tester) async {
      await open(tester, clearance: stripTop);
      for (final title in titles) {
        final box = tester.getRect(find.text(title));
        expect(
          box.bottom,
          lessThanOrEqualTo(667 - stripTop - PawMenu.clearanceGap),
          reason: title,
        );
        // И не уезжает за верх экрана.
        expect(box.top, greaterThan(100), reason: title);
      }
    });

    testWidgets('без ленты дуга на прежнем месте — «Мишки» у лапы', (
      tester,
    ) async {
      await open(tester, clearance: 0);
      // Прежняя дуга: «Мишки» стояли на плитках ленты.
      expect(
        tester.getRect(find.text('Мишки')).bottom,
        greaterThan(667 - stripTop),
      );
    });

    testWidgets('кружки по-прежнему нажимаются', (tester) async {
      final opened = <AppSection>[];
      await phone(tester, const Size(375, 667));
      await tester.pumpWidget(
        app(
          PawMenu(
            stage: BearStage.adult,
            onSelected: opened.add,
            clearance: stripTop,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.pets_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Мишки'));
      await tester.pumpAndSettle();
      expect(opened, [AppSection.catalog]);
    });
  });

  group('U-43: раскрытие 0,3–0,35 с, пружинка осталась', () {
    test('длительности', () {
      for (final d in [PawMenu.openDuration, CareStatsPanel.openDuration]) {
        expect(d.inMilliseconds, inInclusiveRange(300, 350));
      }
      expect(PawMenu.closeDuration.inMilliseconds, lessThanOrEqualTo(350));
      expect(
        CareStatsPanel.closeDuration.inMilliseconds,
        lessThanOrEqualTo(350),
      );
    });

    testWidgets('меню лапы на месте через 0,33 с после тапа', (tester) async {
      await phone(tester, const Size(375, 667));
      await tester.pumpWidget(
        app(PawMenu(stage: BearStage.adult, onSelected: (_) {})),
      );
      await tester.tap(find.byIcon(Icons.pets_rounded));
      await tester.pump();
      await tester.pump(PawMenu.openDuration);
      final early = tester.getRect(find.text('Мишки'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Мишки')), early);
    });
  });

  group('U-14: женский род девочке', () {
    late AppLocalizations l10n;

    Future<void> load(WidgetTester tester) async {
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              l10n = context.l10n;
              return const SizedBox();
            },
          ),
        ),
      );
    }

    testWidgets('стадии и черты', (tester) async {
      await load(tester);
      expect(stageTitle(l10n, BearStage.newborn, girl: true), 'Новорождённая');
      expect(stageTitle(l10n, BearStage.growing, girl: true), 'Подрастающая');
      expect(stageTitle(l10n, BearStage.adult, girl: true), 'Взрослая');
      expect(stageTitle(l10n, BearStage.newborn), 'Новорождённый');
      expect(traitTitle(l10n, BearTrait.affectionate, girl: true), 'Ласковая');
      expect(
        l10n.stageUpCelebrateGirl('Тедди', 'Подрастающая'),
        startsWith('Я подросла!'),
      );
      expect(l10n.shareGrownGirl('Тедди'), 'Тедди подросла!');
      expect(l10n.sleepAwayTiredGirl(40), contains('не выспалась'));
    });

    test('глагол — по имени: «Мой малыш подрос!» и у девочки', () {
      expect(girlVerb(BearSkin.girl, 'Тедди'), isTrue);
      expect(girlVerb(BearSkin.girl, PetProfile.defaultName), isFalse);
      expect(girlVerb(BearSkin.boy, 'Тедди'), isFalse);
    });

    testWidgets('в английском и китайском рода нет — слова те же', (
      tester,
    ) async {
      for (final code in ['en', 'zh']) {
        final l = lookupAppLocalizations(Locale(code));
        for (final stage in BearStage.values) {
          expect(
            stageTitle(l, stage, girl: true),
            stageTitle(l, stage),
            reason: '$code $stage',
          );
        }
      }
    });

    testWidgets('окно «Мишка спит»: «Ещё не выспалась»', (tester) async {
      await tester.pumpWidget(
        app(
          Center(
            child: SleepingElsewhere(
              room: RoomKind.kitchen,
              sleep: 40,
              onWake: () {},
              onLetSleep: () {},
              now: DateTime(2026, 12, 6, 13),
              girl: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('не выспалась'), findsOneWidget);
    });
  });

  group('U-14, U-44: шапка девочки', () {
    Widget header(BearSkin hero) => app(
      Center(
        child: SizedBox(
          width: 393,
          child: PetHeader(
            profile: PetProfile(
              name: 'Тедди',
              birthAt: DateTime(2026, 11, 29),
              coins: 5000,
              skin: hero,
            ),
            age: const GameAge(months: 0, days: 0),
            stage: BearStage.newborn,
          ),
        ),
      ),
    );

    Color paw(WidgetTester tester) =>
        tester.widget<Icon>(find.byKey(const ValueKey('profile-paw'))).color!;

    testWidgets('девочка: «Новорождённая», тёмная лапка профиля', (
      tester,
    ) async {
      await tester.pumpWidget(header(BearSkin.girl));
      expect(find.text('Новорождённая'), findsOneWidget);
      expect(paw(tester), AppColors.textPrimary);
    });

    testWidgets('мальчик: как было', (tester) async {
      await tester.pumpWidget(header(BearSkin.boy));
      expect(find.text('Новорождённый'), findsOneWidget);
      expect(paw(tester), Colors.white);
    });
  });

  group('U-36: подсказка на кухне — до трёх строк', () {
    testWidgets('длинная английская подсказка видна целиком', (tester) async {
      await phone(tester, const Size(375, 667));
      // В шрифте тестов каждая буква — квадрат кегля: эта фраза — ровно
      // три строки, при прежних двух она обрезалась бы.
      const text = 'I want a big plate of pasta today!';
      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              // как на кухне: слева 16, справа место под лапу 112
              width: 375 - 16 - 112,
              child: const KitchenHint(text: text),
            ),
          ),
          locale: const Locale('en'),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
      expect(KitchenHint.maxLines, 3);
      expect(paragraph.maxLines, 3);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(
        tester.getSize(find.text(text)).height,
        greaterThan(2.5 * 12),
        reason: 'три строки',
      );
    });
  });

  // П. 25 (заказчик 16.12): надписи игровой — от лица мишки, на «ты»;
  // остальные экраны — на «вы» (U-39). Таблица — docs/plan-2026-12-12/
  // 25-texts-ty.md.
  const nurseryTy = {
      'buyConfirmBalance',
      'buyConfirmTitle',
      'buyNotEnough',
      'buyNotEnoughOk',
      'buyNotEnoughTitle',
      'dailyGiftClaimed',
      'dailyGiftFailed',
      'dailyStreakBroken',
      'dailyTaskBedtime',
      'dailyTaskCook',
      'dailyTaskFeed',
      'dailyTaskLearn',
      'dailyTaskMealOnTime',
      'dailyTaskPet',
      'dailyTaskPlay',
      'dailyTaskWash',
      'furnishNoSlot',
      'furnishPickFloor',
      'furnishPickItem',
      'furnishPickSlot',
      'furnishPickWall',
      'furnishPlaced',
      'furnishRemoved',
      'furnishSoonToast',
      'giftBoxTap',
      'giftEnvelopeTap',
      'notifyAskLead',
      'notifyAskTitle',
      'notifyDenied',
      'notifyDeniedTablet',
      'photoFrameCamera',
      'photoFrameError',
      'photoFrameGallery',
      'photoFrameHint',
      'photoFrameReset',
      'photoFrameResetDone',
      'photoFrameSaved',
      'photoFrameTitle',
      'rewardInviter',
      'roomItemBought',
      'roomItemPlaced',
      'roomItemRemoved',
      'roomSheetOwned',
      'roomSheetRemove',
      'roomSheetReplace',
      'roomSlotEmpty',
      'roomSlotPut',
      'shopBoughtInRoom',
      'shopGroupLater',
      'shopGroupNow',
      'stageUpCelebrate',
      'stageUpCelebrateGirl',
      'welcomeBackGrandma',
      'welcomeBackGrandmaGirl',
  };
  // Обращение на «вы»: местоимения и повелительное наклонение.
  final vy = RegExp(
    r'(?<![а-яё])(вы|вас|вам|вами|ваш[а-яё]*|[а-яё]+(?:йте|ите))(?![а-яё])',
    caseSensitive: false,
  );

  group('П. 25: игровая — от лица мишки, на «ты»', () {
    test('надписи игровой — без «вы»', () {
      final ru =
          jsonDecode(File('lib/l10n/app_ru.arb').readAsStringSync())
              as Map<String, dynamic>;
      final bad = <String>[
        for (final key in nurseryTy)
          if (vy.hasMatch(ru[key] as String)) '$key: ${ru[key]}',
      ];
      expect(bad, isEmpty);
    });

    test('реплики мишки — на «ты», без «вы» (и у девочки)', () {
      final bad = <String>[
        for (final phrase in BearPhrases.all)
          for (final girl in [false, true])
            if (vy.hasMatch(phrase.text(BearLanguage.ru, girl: girl)))
              '${phrase.id}: ${phrase.text(BearLanguage.ru, girl: girl)}',
      ];
      expect(bad, isEmpty);
      final stageUp = BearPhrases.all.firstWhere((p) => p.id == 'stage_up_1');
      expect(stageUp.text(BearLanguage.ru, girl: true), 'Смотри, я подросла!');
    });

    test('прежний текст панели на «вы» заменяется текстом из кода', () {
      addTearDown(BearPhrases.resetServer);
      BearPhrases.applyServer([
        {
          'id': 'stage_up_1',
          'context': 'stageUp',
          'ru': 'Смотрите, я подрос!',
          'en': "Look, I've grown up!",
          'zh': '你看，我长大了！',
          'enabled': true,
        },
        {
          'id': 'happy_2',
          'context': 'happy',
          'ru': 'С вами весело!',
          'en': "It's fun with you!",
          'zh': '和你在一起真开心！',
          'enabled': true,
        },
        {
          'id': 'greeting_1',
          'context': 'greetingAfterBreak',
          'ru': 'Ура, вы здесь! Я скучал.',
          'en': "You're back! I missed you.",
          'zh': '你回来啦！我好想你。',
          'enabled': true,
        },
      ]);
      String ru(String id, {bool girl = false}) => BearPhrases.current
          .firstWhere((p) => p.id == id)
          .text(BearLanguage.ru, girl: girl);
      expect(ru('stage_up_1'), 'Смотри, я подрос!');
      expect(ru('stage_up_1', girl: true), 'Смотри, я подросла!');
      expect(ru('happy_2'), 'С тобой весело!');
      expect(ru('greeting_1', girl: true), 'Ура, ты здесь! Я скучала.');
    });
  });

  group('U-39: по-русски — на «вы» (кроме игровой, п. 25)', () {
    // Обращение на «ты»: местоимения и повелительное наклонение.
    final ty = RegExp(
      r'(?<![а-яё])(ты|тебя|тебе|тобой|твой|твоя|твоё|твои|твоего|твоему|'
      r'твоим|давай|нажми|введи|проверь|попробуй|выбери|добавляй|погладь|'
      r'поиграй|искупай|накорми|приготовь|пройди|покорми|уложи|заведи|'
      r'загляни|заходи|открой|посмотри|смотри|побудь|научишь|посидишь|'
      r'уложишь|возвращайся|ошибёшься)(?![а-яё])',
      caseSensitive: false,
    );
    // К малышу, а не к игроку: «Здравствуй, малыш», «Спокойной ночи, малыш».
    const toBaby = {
      'birthCueFinale',
      'birthCueFinaleGirl',
      'careSleepSubtitle',
    };

    test('русские строки интерфейса', () {
      final ru =
          jsonDecode(File('lib/l10n/app_ru.arb').readAsStringSync())
              as Map<String, dynamic>;
      final bad = <String>[
        for (final MapEntry(:key, :value) in ru.entries)
          if (!key.startsWith('@') &&
              !toBaby.contains(key) &&
              !nurseryTy.contains(key) &&
              value is String &&
              ty.hasMatch(value))
            '$key: $value',
      ];
      expect(bad, isEmpty);
    });

    test('уведомления: живые тексты и прежний стартовый текст панели', () {
      addTearDown(NotificationTexts.reset);
      for (final kinds in [
        'hungry',
        'play',
        'sleep',
        'task',
        'gift',
        'stage',
        'miss',
        'away',
        'week',
        'event',
        'hungry+sleep',
      ]) {
        for (var seed = 0; seed < 3; seed++) {
          for (final trait in BearTrait.values) {
            final copy = composeNotification(
              kinds,
              name: 'Тедди',
              lang: BearLanguage.ru,
              trait: trait,
              seed: seed,
            );
            expect(
              ty.hasMatch('${copy.title} ${copy.body}'),
              isFalse,
              reason: '$kinds: ${copy.title} / ${copy.body}',
            );
          }
        }
      }
      // Прежний стартовый текст с сервера — не правка панели: звучат живые.
      NotificationTexts.applyServer([
        {
          'kind': 'task',
          'title_ru': 'Новое задание',
          'body_ru': 'Загляни в раздел обучения.',
        },
      ]);
      expect(NotificationTexts.edited('task', BearLanguage.ru), isNull);
    });

    test('задания обучения', () {
      final bad = [
        for (final category in eduContent.values)
          for (final level in category)
            for (final task in level)
              if (ty.hasMatch(task.question(BearLanguage.ru)))
                task.question(BearLanguage.ru),
      ];
      expect(bad, isEmpty);
    });
  });

  group('U-40: жирные иероглифы', () {
    test('жирные надписи берут жирный китайский шрифт первым', () {
      expect(cjkFallbackFor(700)?.first, 'CJKBold');
      expect(cjkFallbackFor(900)?.first, 'CJKBold');
      expect(cjkFallbackFor(650), isNull);
      expect(sceneText(weight: 800).fontFamilyFallback?.first, 'CJKBold');
    });

    test('жирный шрифт есть и в pubspec', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: CJKBold'));
      expect(pubspec, contains('assets/fonts/CJK-Bold-Subset.otf'));
      final font = File('assets/fonts/CJK-Bold-Subset.otf');
      expect(font.existsSync(), isTrue);
      // Небольшой: подмножество знаков игры, не весь шрифт.
      expect(font.lengthSync(), lessThan(400 * 1024));
    });
  });

  group('U-45: облачко сразу под всю фразу', () {
    const text = 'Шоколадное печенье в форме мишек, одно мне, одно вам';
    final style = const TextStyle(fontSize: 12.5);

    testWidgets('печать не меняет ни размер, ни переносы', (tester) async {
      Future<Size> sizeAt(int shown) async {
        await tester.pumpWidget(
          app(
            Center(
              child: SizedBox(
                width: 180,
                child: Align(
                  alignment: Alignment.topRight,
                  child: TypedText(
                    text: text,
                    shown: shown,
                    caret: shown < text.length,
                    style: style,
                  ),
                ),
              ),
            ),
          ),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.byType(RichText),
        );
        // Раскладывается всегда вся фраза — напечатанное и прозрачный хвост.
        expect(paragraph.text.toPlainText(), contains(text));
        return tester.getSize(find.byType(TypedText));
      }

      final full = await sizeAt(text.length);
      for (final shown in [1, 10, 20, 30, 40, text.length - 3]) {
        expect(await sizeAt(shown), full, reason: 'shown $shown');
      }
    });
  });

  group('U-46: смена комнаты — гаснет и проявляется', () {
    testWidgets('0,25 с, в тёмной точке одна смена, двух комнат нет', (
      tester,
    ) async {
      var room = RoomKind.nursery;
      final swaps = <RoomKind>[];
      final seen = <double>[];
      late FadeSwap<RoomKind> fade;
      await tester.pumpWidget(
        _Vsync(
          onInit: (vsync) => fade = FadeSwap(
            vsync: vsync,
            current: () => room,
            onSwap: (next) {
              // видимость в миг смены
              seen.add(fade.opacity.value);
              swaps.add(next);
              room = next;
            },
          ),
        ),
      );
      expect(FadeSwap.defaultHalf * 2, const Duration(milliseconds: 250));

      fade.go(RoomKind.kitchen);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(room, RoomKind.nursery);
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      // Передумали посреди угасания — смена одна, сразу в ванную.
      fade.go(RoomKind.bath);
      await tester.pump(const Duration(milliseconds: 70));
      expect(swaps, [RoomKind.bath]);
      // меняется, только когда комната погасла
      expect(seen, [0.0]);
      await tester.pump(const Duration(milliseconds: 150));
      expect(fade.opacity.value, 1);
      expect(room, RoomKind.bath);

      // Та же комната — ничего.
      fade.go(RoomKind.bath);
      await tester.pump(const Duration(milliseconds: 300));
      expect(swaps, [RoomKind.bath]);

      // «Уменьшить движение» — сразу.
      fade.go(RoomKind.bedroom, instant: true);
      expect(room, RoomKind.bedroom);
      expect(fade.opacity.value, 1);
      fade.dispose();
    });
  });

  group('U-47: везде «Обучение»', () {
    testWidgets('в меню и в заголовке одно слово', (tester) async {
      for (final code in ['ru', 'en', 'zh']) {
        final l = lookupAppLocalizations(Locale(code));
        expect(l.learnTitle, l.navSectionLearning, reason: code);
      }
      final ru =
          jsonDecode(File('lib/l10n/app_ru.arb').readAsStringSync())
              as Map<String, dynamic>;
      expect(ru.containsKey('learnGamesTitle'), isFalse);
    });
  });

  group('U-52: один кегль всем четырём подписям колец', () {
    for (final (code, width) in [('en', 375.0), ('ru', 375.0), ('en', 430.0)]) {
      testWidgets('$code, $width', (tester) async {
        await phone(tester, Size(width, 700));
        await tester.pumpWidget(
          app(
            CareStatsPanel(
              stats: const BearCareStats(
                food: 100,
                hygiene: 100,
                sleep: 100,
                play: 100,
              ),
              stage: BearStage.adult,
              onAction: (BearAction _) {},
              edgePadding: AppDimens.pagePadding,
            ),
            locale: Locale(code),
          ),
        );
        await tester.pump();
        final labels = tester
            .widgetList<SceneLabel>(find.byType(SceneLabel))
            .where((l) => l.trailing != null)
            .toList();
        expect(labels, hasLength(4));
        final sizes = {for (final l in labels) l.size};
        expect(sizes, hasLength(1), reason: '$sizes');
        // И ни одна не обрезана многоточием.
        for (final l in labels) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byWidget(l),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: l.text);
        }
      });
    }
  });

  group('U-53: тот же текст на экране не повторяется', () {
    late BuildContext ctx;

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      );
    }

    testWidgets('двойное нажатие — одна плашка', (tester) async {
      await pump(tester);
      showTopToast(ctx, 'Тюль — в следующем обновлении');
      await tester.pump(const Duration(milliseconds: 100));
      showTopToast(ctx, 'Тюль — в следующем обновлении');
      showTopToast(ctx, 'Тюль — в следующем обновлении');
      await tester.pumpAndSettle();
      expect(find.text('Тюль — в следующем обновлении'), findsOneWidget);

      // Ушла — и больше не выходит.
      await tester.pump(TopToasts.defaultDuration);
      await tester.pumpAndSettle();
      expect(find.text('Тюль — в следующем обновлении'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Тюль — в следующем обновлении'), findsNothing);
    });

    testWidgets('после ухода новое нажатие снова показывает', (tester) async {
      await pump(tester);
      showTopToast(ctx, 'Тюль');
      await tester.pumpAndSettle();
      await tester.pump(TopToasts.defaultDuration);
      await tester.pumpAndSettle();
      expect(find.text('Тюль'), findsNothing);
      showTopToast(ctx, 'Тюль');
      await tester.pumpAndSettle();
      expect(find.text('Тюль'), findsOneWidget);
      await tester.pump(TopToasts.defaultDuration);
      await tester.pumpAndSettle();
    });
  });
}

/// Даёт тесту [TickerProvider] настоящего виджета.
class _Vsync extends StatefulWidget {
  const _Vsync({required this.onInit});

  final void Function(TickerProvider vsync) onInit;

  @override
  State<_Vsync> createState() => _VsyncState();
}

class _VsyncState extends State<_Vsync> with TickerProviderStateMixin {
  @override
  void initState() {
    super.initState();
    widget.onInit(this);
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
