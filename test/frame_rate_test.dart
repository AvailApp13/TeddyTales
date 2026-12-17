// Грузит главный экран с Rive-мишкой (rive_native) — метка «rive», см.
// dart_test.yaml: на Mac-машине Codemagic движок Rive без графики роняет
// процесс тестов, там эти тесты не идут; здесь, на Linux, — перед отправкой.
@Tags(['rive'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/screens/profile_screen.dart';
import 'package:teddy_tales/theme/app_theme.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/day_window.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/pet_speech_bubble.dart';
import 'package:teddy_tales/widgets/sleep_zzz.dart';
import 'package:teddy_tales/widgets/sleeping_elsewhere.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';

/// Плавность 60 к/с — автотест (`docs/readiness.md`, «К выпуску —
/// невидимое»; заказчик 06.12: без проверочной плитки «Кадры»).
///
/// Главный экран целиком, как в приложении (`HomeScreen`, телефон 390 × 844),
/// прогоняется кадр за кадром по 16,7 мс — в покое каждой комнаты и в сценах
/// «Поиграть», купание, пробуждение, рост. За каждый кадр считается:
/// - сколько виджетов перестроено и не перестроена ли вся комната
///   (`_RoomScene`, с ней — шапка, кольца, лапа, лента): «буря перестроек»;
/// - сколько объектов перерисовано и перерисована ли комната;
/// - какие покадровые анимации (тикеры) идут в покое и не остаются ли после
///   сцен; нет ли таймеров чаще 4 раз в секунду;
/// - сколько слоёв размытия (стекло) одновременно;
/// - работа кадра в тестовой среде (время процессора).
///
/// Чего тест не видит — и не притворяется, что видит:
/// - растр и GPU: кадр здесь строится, но не рисуется на экране, картинки
///   комнат в тестовой среде почти не раскодируются;
/// - самого Rive-мишка: нативной библиотеки Rive в тестах нет, файл рига не
///   загружается, `RiveBearTrial` пуст — его покадровая работа (кости, рот,
///   глаза) не меряется. «Доиграл» за мишку говорит сам тест
///   ([_Home.bearDone]), вдох для одеяла и кофты подаёт тоже тест;
/// - время на телефоне: здесь отладочная сборка на общей машине тестов.
///   Бюджет ([_expectTime]) — работа кадра (время процессора) в среднем не
///   больше кадра 60 к/с; выпускная сборка в разы быстрее отладочной, так
///   что это запас, а не замер телефона.
///
/// Цифры каждого замера печатаются, если проверка упала; все сразу —
/// `flutter test --dart-define=FRAMES_VERBOSE=true test/frame_rate_test.dart`.
///
/// Это страховка от ошибок устройства экрана, которые роняют кадры на любом
/// телефоне. Сами 60 к/с на iPhone 11 и Android 2020 — профилем
/// (Flutter DevTools, «Performance») на устройстве.
///
/// Что нашёл этот тест 12.12 (5 находок, `docs/readiness.md`), исправлено
/// по команде заказчика 12.12 («Исправить все 5», ветка `ux/perf`); здесь —
/// строгие проверки каждой: «находка 1» … «находка 5».
void main() {
  group('Покой — комната стоит, мишка дышит', () {
    testWidgets(
      'игровая, кухня, ванная, спальня, сон: экран не перестраивается '
      'целиком, вечных анимаций — только свои, таймеры не чаще 4 раз в '
      'секунду',
      (tester) async {
        final timers = <Duration>[];
        await _logPeriodicTimers(timers, () async {
          final home = await _Home.open(tester);

          Future<void> idle(String room, Set<String> tickers) async {
            final f = await _record(tester, 'покой: $room', frames: 180);
            _expectCalm(f);
            // Комната с её картинками — отдельным слоем (затухание смены
            // комнат); в покое она не перерисовывается. Что движется — за
            // своими границами перерисовки: окно игровой, окно спальни со
            // звёздами, кровать с одеялом и ночником, буквы z (находка 4).
            expect(f.roomRepaintFrames, 0, reason: f.summary);
            expect(
              _tickers(tester),
              everyElement(isIn(tickers)),
              reason: '${f.summary}\nв покое «$room» идёт новая анимация',
            );
          }

          await idle('игровая', _idleTickers['игровая']!);
          home.go(BearAction.feed);
          await home.settle();
          await idle('кухня', _idleTickers['кухня']!);
          home.go(BearAction.wash);
          await home.settle();
          await idle('ванная', _idleTickers['ванная']!);
          home.go(BearAction.sleep);
          await home.settle();
          await idle('спальня', _idleTickers['спальня']!);
          await tester.tap(find.text('Уложить спать'));
          await home.settle(const Duration(seconds: 10));
          await idle('сон', _idleTickers['сон']!);
          await tester.tap(find.text('Разбудить'));
          await home.settle(const Duration(seconds: 10));
          await home.close();
        });
        // Анимация — тикером по кадрам экрана; таймер — для редкого: раз в
        // секунду «живой мишка», раз в 30 с голод блюд.
        expect(timers, isNotEmpty, reason: 'таймеры главного экрана не видны');
        expect(
          timers,
          everyElement(greaterThanOrEqualTo(const Duration(milliseconds: 250))),
        );
      },
    );

    testWidgets('показатели убывают раз в секунду — экран не перестраивается, '
        'кольца следуют за ними сами', (tester) async {
      // Как в приложении (`main.dart`): показатели убывают по таймеру раз в
      // секунду, «Еда» живая.
      final home = await _Home.open(tester, decay: true);
      home.go(BearAction.feed);
      await home.settle();
      final f = await _record(tester, 'кухня, показатели убывают', frames: 300);
      // Находка 1: `BearController` сообщает о новом состоянии каждую
      // секунду (−0,007 «Еды» и т. п.), а главный экран перестраивался
      // целиком — комната, шапка, кольца, лапа, лента (150–400 виджетов).
      // Теперь экран слушает только то, что показывает целиком
      // (`_BearScreen`), а числа — кольца сами.
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(f.heavy, 0, reason: f.summary);
      expect(
        f.medianBuilds,
        lessThanOrEqualTo(_calmMedianBuilds),
        reason: f.summary,
      );
      // кольца перестраивались — раз в секунду, вслед за показателями
      expect(
        f.builtBy['CareStatsPanel'] ?? 0,
        greaterThanOrEqualTo(f.frames ~/ 60),
        reason: f.summary,
      );
      expect(
        f.builtBy.keys,
        everyElement(
          isIn(const {'CareStatsPanel', 'HomeScreen', 'ShareButton'}),
        ),
        reason: '${f.summary}\nвслед за показателями перестроилось лишнее',
      );
      expect(
        tester.widget<CareStatsPanel>(find.byType(CareStatsPanel)).stats,
        home.bear.stats,
        reason: 'кольца показывают не то, что у мишка',
      );
      home.bear.stopDecay();
      await home.close();
    });

    testWidgets('всё, что показывает показатели, следует за ними без '
        'перестройки экрана: кольца, облачко, «Мишка спит»', (tester) async {
      final home = await _Home.open(tester);
      BearCareStats shown() =>
          tester.widget<CareStatsPanel>(find.byType(CareStatsPanel)).stats;

      // Игровая: сдвиг показателя — кольца и облачко (оно, как раньше
      // каждую секунду, сверяет настроение и просьбу), но не экран.
      home.bear.setStats(home.bear.stats.copyWith(food: 55.4));
      var f = await _record(tester, 'показатель сдвинулся', frames: 2);
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(shown(), home.bear.stats);
      expect(f.builtBy['PetSpeechBubble'] ?? 0, greaterThan(0));

      // Показатель упал ниже порога просьбы (40) — облачко зовёт поесть
      // (КП 3.4); настроение ещё прежнее (голоден — ниже 30). Просьба
      // сменилась — это экран перестраивает: она редкая.
      home.bear.setStats(home.bear.stats.copyWith(food: 35));
      await tester.pump();
      expect(shown().food, 35);
      expect(
        tester.widget<PetSpeechBubble>(find.byType(PetSpeechBubble)).initiative,
        const BearInitiative(BearAction.feed, BearInitiativeReason.need),
      );
      home.bear.setStats(home.bear.stats.copyWith(food: 55.4));

      // Мишка спит, а мы на кухне — в карточке «Мишка спит» его «Сон».
      home.go(BearAction.sleep);
      await home.settle();
      await tester.tap(find.text('Уложить спать'));
      await home.settle(const Duration(seconds: 10));
      home.go(BearAction.feed);
      await home.settle();
      home.bear.setStats(home.bear.stats.copyWith(sleep: 41.6));
      f = await _record(tester, '«Мишка спит», сон сдвинулся', frames: 2);
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(
        tester.widget<SleepingElsewhere>(find.byType(SleepingElsewhere)).sleep,
        41.6,
      );
      expect(shown().sleep, 41.6);
      await home.close();
    });

    testWidgets('новый день возраста — шапка показывает его в ту же секунду', (
      tester,
    ) async {
      // Раньше шапку обновляло убывание показателей (оно перестраивало весь
      // экран каждую секунду); теперь — таймер экрана, раз в секунду.
      final home = await _Home.open(
        tester,
        birthAt: clock.now().subtract(
          const Duration(days: 1) - const Duration(seconds: 13),
        ),
      );
      GameAge age() => tester.widget<PetHeader>(find.byType(PetHeader)).age;
      expect(age(), const GameAge(months: 0, days: 0));
      await home.settle(const Duration(seconds: 5));
      expect(age(), const GameAge(months: 0, days: 1));
      await home.close();
    });
  });

  group('Мишка и облачко не тянут за собой экран', () {
    testWidgets('кнопка «Поделиться»: 3 с из 5 стоит, двигаясь — '
        'перерисовывает только значок', (tester) async {
      final home = await _Home.open(tester);
      // Ровно один цикл кнопки — 5 с: 3 с стрелка стоит, 2 с подарок.
      var active = 0;
      final f = await _record(
        tester,
        'кнопка «Поделиться», 5 с',
        frames: 300,
        every: (_) {
          if (_tickers(tester).contains(_shareTicker)) active++;
        },
      );
      // Находка 2: цикл шёл без остановки и без своей границы
      // перерисовки — каждый кадр перерисовывались шапка, кольца, лапа.
      expect(active, inInclusiveRange(110, 130), reason: f.summary);
      expect(
        f.builtBy['ShareButton'] ?? 0,
        inInclusiveRange(110, 130),
        reason: f.summary,
      );
      expect(f.paintedBy['ShareButton'] ?? 0, greaterThan(0));
      for (final around in ['PetHeader', 'CareStatsPanel', 'PawMenu']) {
        expect(
          f.paintedBy[around] ?? 0,
          0,
          reason: '${f.summary}\nвместе со значком перерисовался $around',
        );
      }
      await home.close();
    });

    testWidgets('облачко печатается по буквам — перестраивается только оно', (
      tester,
    ) async {
      final home = await _Home.open(tester);
      // Повод для реплики приходит через контроллер — экран узнаёт о нём
      // одной перестройкой (новое облачко), дальше печатает само облачко.
      home.bear.say(BearPhraseContext.happy);
      await _record(tester, 'облачко: повод', frames: 2);
      final f = await _record(tester, 'облачко печатается', frames: 240);
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(f.heavy, 0, reason: f.summary);
      expect(
        f.builtBy['PetSpeechBubble'] ?? 0,
        greaterThan(0),
        reason: '${f.summary}\nоблачко не печаталось — проверять нечего',
      );
      expect(
        f.builtBy.keys,
        everyElement(isIn(const {'PetSpeechBubble', 'ShareButton'})),
        reason: f.summary,
      );
      await home.close();
    });

    testWidgets('эмоция мишка не перестраивает комнату', (tester) async {
      final home = await _Home.open(tester);
      // Как плитка ленты эмоций или сигнал «обрадуйся» (КП 4.8).
      home.cue.show(BearFace.surprised);
      final f = await _record(tester, 'эмоция «Удивление»', frames: 180);
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(
        f.medianBuilds,
        lessThanOrEqualTo(_calmMedianBuilds),
        reason: f.summary,
      );
      // Кроме мишка, на эмоцию отзывается только проверочная лента (плитка
      // подсвечивается — один кадр, вся лента; уберут перед выпуском).
      expect(f.heavy, lessThanOrEqualTo(1), reason: f.summary);
      expect(
        f.builtBy.keys,
        everyElement(
          isIn(const {'RiveBearTrial', 'EmotionTestStrip', 'ShareButton'}),
        ),
        reason: f.summary,
      );
      await home.close();
    });

    testWidgets(
      'вдох мишка на кухне и в кровати двигает только кофту и одеяло',
      (tester) async {
        final home = await _Home.open(tester);
        for (final (room, action, owner) in [
          ('кухня', BearAction.feed, 'KitchenBear'),
          ('спальня', BearAction.sleep, 'BedroomScene'),
        ]) {
          home.go(action);
          await home.settle();
          // Вдох пишет риг каждый кадр (`RiveBearTrial.breath`); здесь рига
          // нет — вдох подаёт тест: 6 с на вдох-выдох, как `idle_calm`.
          final breath = tester
              .widget<RiveBearTrial>(find.byType(RiveBearTrial))
              .breath!;
          final f = await _record(
            tester,
            'вдох: $room',
            frames: 180,
            every: (i) =>
                breath.value = math.sin(i * _frameSeconds * math.pi / 3),
          );
          expect(f.roomBuilds, 0, reason: f.summary);
          expect(f.heavy, 0, reason: f.summary);
          expect(f.builtBy[owner] ?? 0, greaterThan(0), reason: f.summary);
          // Кофта и одеяло дышат за своей границей перерисовки — комната
          // вокруг не перерисовывается (находка 4).
          expect(f.roomRepaintFrames, 0, reason: f.summary);
          expect(
            f.builtBy.keys,
            everyElement(isIn({owner, 'ShareButton'})),
            reason: f.summary,
          );
          // кофта, рукава и лапы на кухне — 13 виджетов за кадр
          expect(
            f.medianBuilds,
            lessThanOrEqualTo(_sceneMedianBuilds),
            reason: f.summary,
          );
        }
        await tester.tap(find.text('Уложить спать'));
        await home.settle(const Duration(seconds: 10));
        await tester.tap(find.text('Разбудить'));
        await home.settle(const Duration(seconds: 10));
        await home.close();
      },
    );
  });

  group('Сцены', () {
    testWidgets('«Поиграть»', (tester) async {
      final home = await _Home.open(tester);
      final before = _steadyTickers(tester);
      await tester.tap(find.text('Поиграть'));
      final f = await _record(tester, '«Поиграть»', frames: 1);
      expect(home.holdStill, isTrue, reason: 'игра не началась');
      await _scene(tester, home, '«Поиграть»', into: f);
      _expectScene(f, roomBuilds: 4);
      await home.settle();
      expect(
        _steadyTickers(tester),
        unorderedEquals(before),
        reason: f.summary,
      );
      await home.close();
    });

    testWidgets('рост (сервер вырастил мишка)', (tester) async {
      final home = await _Home.open(tester);
      final before = _steadyTickers(tester);
      // Как `ProgressSync`, когда сервер прислал новую стадию.
      home.bear.growUp();
      home.game.celebrateStage(BearStage.adult, from: BearStage.growing);
      final hooray = find.text('Ура!');
      final f = await _record(
        tester,
        'рост',
        frames: 900,
        every: (i) {
          if (i % 150 == 149) home.bearDone();
        },
        until: () => hooray.evaluate().isNotEmpty,
      );
      expect(hooray, findsOneWidget, reason: '${f.summary}\nкарточки нет');
      // Карточка ждёт касания — закрыть, как игрок.
      await tester.tap(hooray);
      await _scene(tester, home, 'рост', into: f);
      _expectScene(f, roomBuilds: 8);
      await home.settle();
      expect(
        _steadyTickers(tester),
        unorderedEquals(before),
        reason: f.summary,
      );
      await home.close();
    });

    testWidgets('купание', (tester) async {
      final home = await _Home.open(tester);
      home.go(BearAction.wash);
      await home.settle();
      final before = _steadyTickers(tester);
      await tester.tap(find.text('Искупаться'));
      // Купание идёт ≈ 10 с: пар, ванна, «Смех», «Любовь», «Смех», коврик.
      final f = await _record(
        tester,
        'купание',
        frames: 900,
        every: (i) {
          if (i % 150 == 149) home.bearDone();
        },
      );
      _expectScene(f, roomBuilds: 4);
      await home.settle();
      expect(
        _steadyTickers(tester),
        unorderedEquals(before),
        reason: f.summary,
      );
      await home.close();
    });

    testWidgets('пробуждение', (tester) async {
      final home = await _Home.open(tester);
      home.go(BearAction.sleep);
      await home.settle();
      await tester.tap(find.text('Уложить спать'));
      await home.settle(const Duration(seconds: 10));
      await tester.tap(find.text('Разбудить'));
      // Проснулся → «Потянулся» → «Смех», ≈ 8 с.
      final f = await _record(
        tester,
        'пробуждение',
        frames: 540,
        every: (i) {
          if (i % 150 == 149) home.bearDone();
        },
      );
      _expectScene(f, roomBuilds: 3);
      await home.settle();
      expect(
        _tickers(tester),
        everyElement(isIn(_idleTickers['спальня']!)),
        reason: '${f.summary}\nпосле пробуждения осталась анимация',
      );
      await home.close();
    });
  });

  group('Разборка экрана', () {
    // Находка 5: тикеры пузыря сытости и букв z создавались впервые при
    // закрытии — ошибка отладочной сборки обрывала разборку дерева. Пузыря
    // не было, в спальне не укладывали — экран закрывается без ошибки.
    testWidgets('закрыть сразу — из игровой, пузыря сытости не было', (
      tester,
    ) async {
      final home = await _Home.open(tester);
      await home.close();
      expect(tester.takeException(), isNull);
    });

    testWidgets('закрыть из спальни, где мишка не укладывали', (tester) async {
      final home = await _Home.open(tester);
      home.go(BearAction.sleep);
      await home.settle();
      expect(find.byType(SleepZzz), findsOneWidget);
      await home.close();
      expect(tester.takeException(), isNull);
    });
  });

  group('Стекло', () {
    testWidgets('размытие не множится: на главном экране — ни одного слоя, '
        'под профилем и «Ростом» — один; под профилем главный экран стоит', (
      tester,
    ) async {
      final home = await _Home.open(tester);
      expect(_blurLayers(tester), 0);
      final idle = _steadyTickers(tester);

      await tester.tap(find.byKey(const ValueKey('profile-paw')));
      await home.settle(const Duration(seconds: 2));
      expect(find.byType(ProfileScreen), findsOneWidget);
      // Находка 3: под профилем было два размытия на весь экран — главный
      // экран размыт сам (`GlassCoverBlur`, нужно вебу: Rive там рисует
      // мимо Flutter) и ещё раз фоном профиля (`glassRoute`). На телефоне
      // теперь одно — фон профиля той же силы, что оба прежних
      // (`GlassCover.routeSigma`).
      final underProfile = _blurLayers(tester);
      expect(underProfile, 1);
      // И главный экран под ним стоит: кнопка «Поделиться», окно, мишка не
      // двигаются — размытие не пересчитывается каждый кадр.
      expect(_tickers(tester), isEmpty, reason: 'под профилем идёт анимация');
      final f = await _record(tester, 'профиль открыт', frames: 120);
      expect(f.roomBuilds, 0, reason: f.summary);
      expect(f.heavy, 0, reason: f.summary);
      expect(f.maxBuilds, 0, reason: f.summary);
      expect(f.maxPaints, 0, reason: f.summary);

      final growth = find.text('Рост и развитие');
      await tester.scrollUntilVisible(
        growth,
        200,
        scrollable: find
            .descendant(
              of: find.byType(ProfileScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(growth);
      await home.settle(const Duration(seconds: 2));
      // Экран из профиля — на плотном фоне (U-29): нового размытия нет.
      expect(_blurLayers(tester), underProfile);

      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.pop();
      await home.settle(const Duration(seconds: 1));
      navigator.pop();
      await home.settle(const Duration(seconds: 1));
      expect(_blurLayers(tester), 0);
      // Профиль закрыли — главный экран снова живой: окно игровой идёт.
      expect(
        TickerMode.valuesOf(tester.element(find.byType(DayWindow))).enabled,
        isTrue,
      );
      expect(_tickers(tester), hasLength(greaterThanOrEqualTo(idle.length)));
      await home.close();
    });
  });
}

// --- Бюджеты ---------------------------------------------------------------

/// Печатать цифры всех замеров (`--dart-define=FRAMES_VERBOSE=true`).
const bool _verbose = bool.fromEnvironment('FRAMES_VERBOSE');

/// Кадр при 60 к/с.
const Duration _frame = Duration(microseconds: 16667);
const double _frameSeconds = 16667 / 1e6;

/// «Тяжёлый» кадр — перестроено больше стольких виджетов. Вся комната с
/// шапкой, кольцами, лапой и лентой — 150–450 (замер 12.12); покадровая
/// анимация одного слоя — 1–12.
const int _heavyFrame = 100;

/// В покое за обычный кадр перестраивается не больше стольких виджетов
/// (замер 12.12: 1–2, во сне — 10: буквы z).
const int _calmMedianBuilds = 12;

/// В сцене за обычный кадр (замер 12.12: игра и купание — 1–2, рост — до
/// 12: свет, частицы, карточка).
const int _sceneMedianBuilds = 20;

/// Перерисовано объектов за кадр, не больше (замер 12.12: в покое 106–212,
/// в сценах до 280). Больше — перерисовывается почти весь экран.
const int _maxPaints = 400;

/// Покадровые анимации, которые в покое комнаты идут всегда (замер 12.12).
/// Новая вечная анимация — работа в каждом кадре; добавлять сюда только
/// осознанно.
///
/// Кнопка «Поделиться» ([_shareTicker]) — не вечная: 2 с из каждых 5
/// (находка 2, своя проверка), поэтому в покое её может и не быть.
const Map<String, Set<String>> _idleTickers = {
  'игровая': {'widgets/day_window.dart', _shareTicker},
  'кухня': {_shareTicker},
  'ванная': {_shareTicker},
  'спальня': {
    'widgets/night_window.dart',
    'widgets/bedroom_scene.dart',
    _shareTicker,
  },
  'сон': {
    'widgets/night_window.dart',
    'widgets/bedroom_scene.dart',
    _shareTicker,
    'widgets/sleep_zzz.dart',
  },
};

/// Анимация кнопки «Поделиться»: идёт 2 с из каждых 5, сама по себе.
const String _shareTicker = 'widgets/share_button.dart';

void _expectCalm(_Frames f) {
  expect(f.roomBuilds, 0, reason: f.summary);
  expect(f.heavy, 0, reason: f.summary);
  expect(
    f.medianBuilds,
    lessThanOrEqualTo(_calmMedianBuilds),
    reason: f.summary,
  );
  expect(f.maxPaints, lessThanOrEqualTo(_maxPaints), reason: f.summary);
  _expectTime(f);
}

/// Работа кадра в тестовой среде — время процессора на кадр в среднем
/// ([_Frames.cpuPerFrame]): не больше кадра 60 к/с (замер 12.12: 1,8–7 мс,
/// больше всего — купание). Это отладочная сборка, она в разы медленнее
/// выпускной, — запас, а не замер телефона. По часам не проверяется: машина
/// тестов общая, тесты идут параллельно, и очередь за процессором удлиняет
/// кадр в разы (кадр спальни во сне: работа ≈ 7 мс, по часам — от 6 до
/// 21 мс, смотря по соседям).
void _expectTime(_Frames f) {
  final cpu = f.cpuPerFrame;
  if (cpu == null) return; // не Linux — счётчика нет, см. [_threadCpu]
  expect(cpu, lessThanOrEqualTo(_frame.inMicroseconds), reason: f.summary);
}

/// Сцена: комната перестраивается только в узловые моменты (начало, смена
/// вида, карточка, конец) — не больше [roomBuilds] раз, тяжёлых кадров — не
/// больше пары на каждый такой момент.
void _expectScene(_Frames f, {required int roomBuilds}) {
  expect(f.roomBuilds, lessThanOrEqualTo(roomBuilds), reason: f.summary);
  expect(f.heavy, lessThanOrEqualTo(2 * roomBuilds + 2), reason: f.summary);
  expect(
    f.medianBuilds,
    lessThanOrEqualTo(_sceneMedianBuilds),
    reason: f.summary,
  );
  expect(f.maxPaints, lessThanOrEqualTo(_maxPaints), reason: f.summary);
  _expectTime(f);
}

// --- Главный экран ---------------------------------------------------------

class _Home {
  _Home._(this.tester, this.bear, this.game);

  final WidgetTester tester;
  final BearController bear;
  final GameState game;

  /// Главный экран на телефоне 390 × 844 (×3, вырез и полоса «домой»),
  /// мишка — «ребёнок» в игровой; окна запуска закрыты, кольца свернулись.
  /// [decay] — показатели убывают по таймеру, как в приложении; [birthAt]
  /// — когда родился (возраст в шапке).
  static Future<_Home> open(
    WidgetTester tester, {
    bool decay = false,
    DateTime? birthAt,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3
      ..padding = const FakeViewPadding(top: 141, bottom: 102);
    addTearDown(tester.view.reset);
    final bear = BearController(
      initialState: const BearState(
        stage: BearStage.growing,
        // как у нового игрока до ответа сервера (`main.dart`)
        stats: BearCareStats(
          food: 60,
          hygiene: 80,
          sleep: 70,
          play: 90,
          love: 100,
        ),
      ),
    );
    if (decay) bear.startDecay();
    final game = GameState(
      bear: bear,
      profile: PetProfile(
        name: 'Тедди',
        birthAt: birthAt ?? DateTime(2026, 6, 1),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => TabletScale(child: child!),
        home: HomeScreen(
          controller: bear,
          game: game,
          language: BearLanguage.ru,
          onLanguageChanged: (_) {},
        ),
      ),
    );
    final home = _Home._(tester, bear, game);
    // Окна запуска ждут сервер не дольше 3 с, кольца сворачиваются через 3 с
    // после них; пузырь досчитал.
    await home.settle(const Duration(seconds: 10));
    expect(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == _roomScene),
      findsOneWidget,
      reason: 'комната главного экрана называется иначе — поправьте _roomScene',
    );
    return home;
  }

  /// Перейти в комнату — как кольцо ухода наверху.
  void go(BearAction action) => tester
      .widget<CareStatsPanel>(find.byType(CareStatsPanel))
      .onAction!(action);

  BearFaceCue get cue =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial).first).cue;

  /// Мишка занят сценой (игра, рост, урок) — своих движений не начинает.
  bool get holdStill =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial).first).holdStill;

  /// Мишки на экране доиграли свои клипы. Рига в тестах нет — «доиграл» за
  /// него говорит тест (как `kitchen_bear_chain_test.dart`).
  void bearDone() {
    for (final rig in tester.widgetList<RiveBearTrial>(
      find.byType(RiveBearTrial),
    )) {
      rig.onDone?.call();
    }
  }

  Future<void> settle([Duration time = const Duration(seconds: 6)]) async {
    for (
      var t = Duration.zero;
      t < time;
      t += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Закрыть главный экран — как выход из аккаунта.
  ///
  /// Находка 5: `FeedBurstLayer` и `SleepZzz` создавали тикер лениво и,
  /// если он ни разу не понадобился (пузыря сытости не было, в спальне не
  /// укладывали), впервые — в `dispose`, на уже снятом виджете: ошибка
  /// отладочной сборки обрывала разборку дерева. Теперь тикеры — в
  /// `initState`, и закрыть экран можно из любого состояния: ошибка здесь
  /// роняет тест (своя проверка — «закрыть сразу»).
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    game.dispose();
    bear.dispose();
  }
}

/// Комната главного экрана (`home_screen.dart`, класс закрытый): её
/// перестройка — перестройка всего экрана.
const String _roomScene = '_RoomScene';

/// Прогнать сцену до конца: мишка «доигрывает» каждые 2,5 с, пока сцена
/// держит его ([_Home.holdStill]); не дольше 20 с.
Future<_Frames> _scene(
  WidgetTester tester,
  _Home home,
  String label, {
  _Frames? into,
}) {
  var quiet = 0;
  return _record(
    tester,
    label,
    frames: 1200,
    into: into,
    every: (i) {
      if (i % 150 == 149) home.bearDone();
    },
    // конец сцены и ещё секунда — сцена гаснет
    until: () => (home.holdStill ? quiet = 0 : ++quiet) > 60,
  );
}

// --- Замер -----------------------------------------------------------------

/// Кадры замера: что происходило в каждом.
class _Frames {
  _Frames(this.label);

  final String label;

  /// Перестроено виджетов (элементов) за кадр.
  final List<int> builds = [];

  /// Перерисовано объектов за кадр.
  final List<int> paints = [];

  /// Из них — общий слой комнаты: фон, вещи, кнопки ([_roomLayerOf]). То,
  /// что движется за своей границей перерисовки (окна, кровать, кофта,
  /// буквы z), сюда не входит.
  final List<int> roomPaints = [];

  /// Время кадра в тестовой среде, мкс: построение, раскладка, запись
  /// рисования — без растра.
  final List<int> micros = [];

  /// Время процессора потока, который строит кадры, мкс, — за [cpuFrames]
  /// кадров ([_threadCpu]).
  int cpuMicros = 0;
  int cpuFrames = 0;

  /// Работа кадра в среднем, мкс: время процессора, без ожидания очереди
  /// за соседями по машине. `null` — счётчика нет (не Linux).
  int? get cpuPerFrame => cpuFrames == 0 ? null : cpuMicros ~/ cpuFrames;

  /// Сколько раз перестроена вся комната ([_roomScene]).
  int roomBuilds = 0;

  /// Кто перестраивался: ближайший ориентир ([_landmarks]) над виджетом.
  final Map<String, int> builtBy = {};

  /// Кто перерисовывался: так же — по ближайшему ориентиру.
  final Map<String, int> paintedBy = {};

  int get frames => builds.length;
  int get heavy => builds.where((n) => n > _heavyFrame).length;
  int get maxBuilds => builds.fold(0, math.max);
  int get medianBuilds => _median(builds);
  int get maxPaints => paints.fold(0, math.max);
  int get roomRepaintFrames => roomPaints.where((n) => n > 0).length;
  int get medianMicros => _median(micros);

  /// Время тяжёлых кадров ([_heavyFrame]), медиана.
  int get heavyMicros => _median([
    for (var i = 0; i < frames; i++)
      if (builds[i] > _heavyFrame) micros[i],
  ]);
  int get p95Micros => _percentile(micros, 0.95);

  String get summary {
    String ms(int us) => (us / 1000).toStringAsFixed(1);
    final cpu = cpuPerFrame;
    final who =
        (builtBy.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .map((e) => '${e.key} ${e.value}')
            .join(', ');
    return '$label: $frames кадров; перестроено за кадр — медиана '
        '$medianBuilds, больше всего $maxBuilds, тяжёлых кадров $heavy; вся '
        'комната — $roomBuilds раз; перерисовано за кадр до $maxPaints, '
        'комната — в $roomRepaintFrames кадрах; работа кадра в тестовой среде '
        '(процессор) — в среднем ${cpu == null ? '—' : '${ms(cpu)} мс'}; '
        'по часам — медиана ${ms(medianMicros)} мс, 95 % — '
        '${ms(p95Micros)} мс, тяжёлый — ${ms(heavyMicros)} мс; кто '
        'перестраивался: $who';
  }
}

/// Ориентиры для [_Frames.builtBy]: перестройку приписываем ближайшему из
/// них вверх по дереву.
const Set<String> _landmarks = {
  'ShareButton',
  'PetSpeechBubble',
  'RiveBearTrial',
  'KitchenBear',
  'BedroomScene',
  'BathScene',
  'NightWindow',
  'DayWindow',
  'SleepZzz',
  'SleepThought',
  'SleepCountdown',
  'GrowthOverlay',
  'GrowthBearMotion',
  'GrowthGlowLayer',
  'PlayBearMotion',
  'RoomSlotLayer',
  'EmotionTestStrip',
  'PetHeader',
  'CareStatsPanel',
  'PawMenu',
  'FeedBurstLayer',
  _roomScene,
  'HomeScreen',
};

String _ownerOf(Element e) {
  final own = e.widget.runtimeType.toString();
  if (_landmarks.contains(own)) return own;
  var owner = 'другое';
  e.visitAncestorElements((a) {
    final type = a.widget.runtimeType.toString();
    if (!_landmarks.contains(type)) return true;
    owner = type;
    return false;
  });
  return owner;
}

bool _inRoom(Element e) {
  var inside = false;
  e.visitAncestorElements((a) {
    inside = a.widget.runtimeType.toString() == _roomScene;
    return !inside;
  });
  return inside;
}

/// Слой, на котором рисуется объект: ближайшая граница перерисовки — он
/// сам или выше.
RenderObject? _layerOf(RenderObject object) {
  RenderObject? o = object;
  while (o != null && !o.isRepaintBoundary) {
    o = o.parent;
  }
  return o;
}

/// Общий слой комнаты ([_roomScene]): на нём фон, вещи и кнопки. Комната
/// не перерисована, если на нём ничего не рисовалось.
RenderObject? _roomLayerOf(WidgetTester tester) {
  final room = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == _roomScene,
  );
  if (room.evaluate().isEmpty) return null;
  final object = tester.element(room.first).findRenderObject();
  return object == null ? null : _layerOf(object);
}

/// [frames] кадров по 16,7 мс. [every] — перед каждым кадром («доиграл»,
/// вдох), [until] — закончить раньше, [into] — дописать к прежнему замеру.
Future<_Frames> _record(
  WidgetTester tester,
  String label, {
  required int frames,
  void Function(int frame)? every,
  bool Function()? until,
  _Frames? into,
}) async {
  final out = into ?? _Frames(label);
  var builds = 0;
  var paints = 0;
  var roomPaints = 0;
  RenderObject? roomLayer;
  debugOnRebuildDirtyWidget = (element, _) {
    builds++;
    final owner = _ownerOf(element);
    out.builtBy[owner] = (out.builtBy[owner] ?? 0) + 1;
    if (element.widget.runtimeType.toString() == _roomScene) out.roomBuilds++;
  };
  debugOnProfilePaint = (object) {
    paints++;
    final creator = object.debugCreator;
    if (creator is! DebugCreator) return;
    final owner = _ownerOf(creator.element);
    out.paintedBy[owner] = (out.paintedBy[owner] ?? 0) + 1;
    if (roomLayer != null &&
        _layerOf(object) == roomLayer &&
        _inRoom(creator.element)) {
      roomPaints++;
    }
  };
  final clock = Stopwatch();
  final cpuFrom = _threadCpu();
  final framesFrom = out.frames;
  try {
    for (var i = 0; i < frames; i++) {
      every?.call(i);
      builds = 0;
      paints = 0;
      roomPaints = 0;
      if (!(roomLayer?.attached ?? false)) roomLayer = _roomLayerOf(tester);
      clock
        ..reset()
        ..start();
      await tester.pump(_frame);
      clock.stop();
      out.builds.add(builds);
      out.paints.add(paints);
      out.roomPaints.add(roomPaints);
      out.micros.add(clock.elapsedMicroseconds);
      if (until?.call() ?? false) break;
    }
  } finally {
    debugOnRebuildDirtyWidget = null;
    debugOnProfilePaint = null;
  }
  final cpuTo = _threadCpu();
  if (cpuFrom != null && cpuTo != null && cpuFrom.thread == cpuTo.thread) {
    out
      ..cpuMicros += cpuTo.micros - cpuFrom.micros
      ..cpuFrames += out.frames - framesFrom;
  }
  if (_verbose) {
    // ignore: avoid_print
    print(out.summary);
  } else {
    printOnFailure(out.summary);
  }
  return out;
}

/// Время процессора потока, где идёт тест и строятся кадры, мкс — из
/// `/proc/thread-self/stat` (Linux; такты по 10 мс, за 3 с замера —
/// точность ±1 %). Считается только то время, когда поток работал: очередь
/// за процессором (тесты идут параллельно, машина общая) сюда не входит.
/// `null` — счётчика нет.
({String thread, int micros})? _threadCpu() {
  try {
    final thread = Link('/proc/thread-self').targetSync();
    final stat = File('/proc/thread-self/stat').readAsStringSync();
    // после «(имя)»: состояние — 3-е поле, utime и stime — 14-е и 15-е
    final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
    final ticks = int.parse(fields[11]) + int.parse(fields[12]);
    return (thread: thread, micros: ticks * 10000);
  } on Object {
    return null;
  }
}

int _median(List<int> values) => _percentile(values, 0.5);

int _percentile(List<int> values, double p) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * p).round()];
}

/// Чьи покадровые анимации (тикеры) сейчас идут: файл `lib/` того, кто их
/// запустил, — по стеку запуска, который отладочный планировщик хранит у
/// каждого покадрового вызова. `flutter` — запущенные самим Flutter
/// (неявные анимации виджетов).
List<String> _tickers(WidgetTester tester) {
  FlutterErrorDetails? report;
  final previous = FlutterError.onError;
  FlutterError.onError = (details) => report = details;
  try {
    tester.binding.debugAssertNoTransientCallbacks('замер тикеров');
  } finally {
    FlutterError.onError = previous;
  }
  final out = <String>[];
  for (final node in report?.informationCollector?.call() ?? const []) {
    if (node is! DiagnosticsStackTrace) continue;
    final ours = RegExp(r'package:teddy_tales/(\S+?\.dart)');
    out.add(ours.firstMatch('${node.value}')?.group(1) ?? 'flutter');
  }
  return out..sort();
}

/// Покадровые анимации без кнопки «Поделиться» — она идёт 2 с из 5 сама
/// по себе ([_shareTicker]) и в сравнениях «до и после» мешала бы.
List<String> _steadyTickers(WidgetTester tester) =>
    _tickers(tester).where((t) => t != _shareTicker).toList();

/// Слоёв размытия на экране: стекло (BackdropFilter) и размытый главный
/// экран под профилем (включённый ImageFiltered).
int _blurLayers(WidgetTester tester) =>
    find.byType(BackdropFilter).evaluate().length +
    tester
        .widgetList<ImageFiltered>(find.byType(ImageFiltered))
        .where((w) => w.enabled)
        .length;

/// Выполнить [body], записывая периоды всех заведённых в нём повторяющихся
/// таймеров.
Future<void> _logPeriodicTimers(
  List<Duration> periods,
  Future<void> Function() body,
) => runZoned(
  body,
  zoneSpecification: ZoneSpecification(
    createPeriodicTimer: (self, parent, zone, period, callback) {
      periods.add(period);
      return parent.createPeriodicTimer(zone, period, callback);
    },
  ),
);
