import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/backend/local_cache.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/backend/web_host.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/first_run.dart';
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/loading_screen.dart';
import 'package:teddy_tales/theme/app_colors.dart';
import 'package:teddy_tales/widgets/care_stats_panel.dart';
import 'package:teddy_tales/widgets/daily_sheet.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/glass_panel.dart';
import 'package:teddy_tales/widgets/home_zones.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/rename_pet_dialog.dart';
import 'package:teddy_tales/widgets/scene_label.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';

/// Первые 10 минут — исправления по пользовательскому тесту 06.12
/// (`docs/ux-test-2026-12-06.md`, решения заказчика в поле «Статус»).
void main() {
  Widget app(Widget home, {Locale locale = const Locale('ru')}) => MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => TabletScale(child: child!),
    home: home,
  );

  void screen(WidgetTester tester, Size size) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Окна первого запуска (U-08, решение 3)', () {
    test('новичку — ролик, рождение и имя, без «Тебя пригласил друг?»', () {
      expect(firstRunSteps(online: true, named: false, birthSeen: false), [
        FirstRunStep.movie,
        FirstRunStep.birth,
        FirstRunStep.name,
      ]);
    });

    // Раскадровка 12.12: ролик — один раз при рождении. Видели ролик, а
    // карточку не закрыли (приложение закрылось) — только карточка и имя.
    test('ролик видели — на повторный запуск не возвращается', () {
      expect(
        firstRunSteps(
          online: true,
          named: false,
          birthSeen: false,
          movieSeen: true,
        ),
        [FirstRunStep.birth, FirstRunStep.name],
      );
    });

    test('после «Позже» — только имя, карточка рождения один раз', () {
      expect(firstRunSteps(online: true, named: false, birthSeen: true), [
        FirstRunStep.name,
      ]);
    });

    test('имя дано или нет сервера — окон нет', () {
      expect(firstRunSteps(online: true, named: true, birthSeen: false), []);
      expect(firstRunSteps(online: false, named: false, birthSeen: false), []);
    });

    test('телефон помнит карточку рождения по мишке', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = (await LocalCache.open())!;
      expect(cache.birthSeen('pet-1'), isFalse);
      await cache.markBirthSeen('pet-1');
      expect(cache.birthSeen('pet-1'), isTrue);
      // Другой мишка на том же телефоне — снова родился.
      expect(cache.birthSeen('pet-2'), isFalse);
      // Перезапуск: то же хранилище.
      final again = (await LocalCache.open())!;
      expect(again.birthSeen('pet-1'), isTrue);
    });

    test('телефон помнит ролик рождения по мишке', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = (await LocalCache.open())!;
      expect(cache.birthMovieSeen('pet-1'), isFalse);
      await cache.markBirthMovieSeen('pet-1');
      expect(cache.birthMovieSeen('pet-1'), isTrue);
      // Ролик и карточка помнятся отдельно.
      expect(cache.birthSeen('pet-1'), isFalse);
      expect(cache.birthMovieSeen('pet-2'), isFalse);
      final again = (await LocalCache.open())!;
      expect(again.birthMovieSeen('pet-1'), isTrue);
    });

    test('время последнего визита — для приветствия (U-42)', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = (await LocalCache.open())!;
      expect(cache.lastSeen(), isNull);
      final at = DateTime.utc(2026, 12, 6, 9, 30);
      await cache.markSeen(at);
      expect(cache.lastSeen(), at);
    });

    test('первый вход: «Сегодня» ждёт следующего входа', () {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 6)),
      );
      addTearDown(game.dispose);
      addTearDown(bear.dispose);
      expect(game.firstEntry, isFalse, reason: 'по умолчанию — обычный вход');
    });
  });

  group('Без интернета при первом запуске (U-16)', () {
    test('экран «нужен интернет» — когда своего мишки нет', () {
      expect(
        needsInternetForBirth(
          hasRealSnapshot: false,
          artifact: false,
          demo: false,
        ),
        isTrue,
      );
      // Свой мишка в кеше — играет офлайн, как раньше.
      expect(
        needsInternetForBirth(
          hasRealSnapshot: true,
          artifact: false,
          demo: false,
        ),
        isFalse,
      );
      // Вход есть, а мишки нет (план 12.12: вход гостем успел, мишка —
      // нет) — тоже «нужен интернет», не показной «подросший» мишка.
      // Входил ли человек, функция больше не спрашивает: до 12.12 вход
      // спасал от этого экрана — `test/fast_start_test.dart`.
      // Живое приложение заказчика и демо-съёмки — показ остаётся.
      expect(
        needsInternetForBirth(
          hasRealSnapshot: false,
          artifact: true,
          demo: false,
        ),
        isFalse,
      );
      expect(
        needsInternetForBirth(
          hasRealSnapshot: false,
          artifact: false,
          demo: true,
        ),
        isFalse,
      );
    });

    test('артефакт узнаётся по относительному <base href>', () {
      expect(isArtifactBaseHref('./'), isTrue);
      expect(isArtifactBaseHref('/TeddyTales/'), isFalse);
      expect(isArtifactBaseHref('/'), isFalse);
      expect(isArtifactBaseHref(null), isFalse);
      // В тестах (не веб) артефакта нет.
      expect(isArtifactPreview, isFalse);
    });

    for (final (locale, message, retry) in [
      (const Locale('ru'), 'Для рождения малыша нужен интернет', 'Повторить'),
      (
        const Locale('en'),
        'Your little one needs the internet to be born',
        'Try again',
      ),
      (const Locale('zh'), '小宝宝出生需要连接网络', '重试'),
    ]) {
      testWidgets('сообщение и «Повторить» — ${locale.languageCode}', (
        tester,
      ) async {
        screen(tester, const Size(375, 667));
        var tries = 0;
        await tester.pumpWidget(
          app(
            LoadingScreen(
              onRetry: () async {
                tries++;
                await Future<void>.delayed(const Duration(seconds: 1));
              },
            ),
            locale: locale,
          ),
        );
        await tester.pump();
        expect(find.text(message), findsOneWidget);
        expect(find.text(retry), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('birth-retry')));
        await tester.pump();
        expect(tries, 1);
        // Пока идёт повтор — колесо, кнопки нет.
        expect(find.byKey(const ValueKey('loading')), findsOneWidget);
        expect(find.byKey(const ValueKey('birth-retry')), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        // Не вышло — снова сообщение и кнопка.
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('без повтора — прежний экран загрузки', (tester) async {
      screen(tester, const Size(375, 667));
      await tester.pumpWidget(app(const LoadingScreen()));
      await tester.pump();
      expect(find.text('Загружаем мишку…'), findsOneWidget);
      expect(find.byKey(const ValueKey('birth-retry')), findsNothing);
    });
  });

  group('Шапка: день — второй строкой, к стадии (U-10)', () {
    Future<void> header(
      WidgetTester tester, {
      required String name,
      required BearStage stage,
      required GameAge age,
      double width = 343,
    }) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: PetHeader(
                  profile: PetProfile(
                    name: name,
                    birthAt: DateTime(2026, 12, 6),
                    coins: 5000,
                  ),
                  age: age,
                  stage: stage,
                  onShare: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    String firstLine(WidgetTester tester) => tester
        .widget<RichText>(
          find
              .descendant(
                of: find.byType(SceneLabel),
                matching: find.byType(RichText),
              )
              .first,
        )
        .text
        .toPlainText();

    testWidgets('первая строка — имя, вторая — стадия и день', (tester) async {
      await header(
        tester,
        name: 'Мой малыш',
        stage: BearStage.newborn,
        age: const GameAge(months: 0, days: 0),
        width: 600,
      );
      expect(firstLine(tester), 'Мой малыш');
      expect(find.text('Новорождённый'), findsOneWidget);
      expect(find.text(' · 0 дней'), findsOneWidget);
    });

    testWidgets('имя из 15 знаков — день виден целиком', (tester) async {
      screen(tester, const Size(375, 667));
      await header(
        tester,
        name: 'Ваня-Медвежонок',
        stage: BearStage.crawling,
        age: const GameAge(months: 3, days: 12),
      );
      expect(firstLine(tester), 'Ваня-Медвежонок');
      // Возраст никогда не уходит под многоточие.
      // Не помещается — сокращённо, «3 мес. 12 дн.» (заказчик 07.12).
      final age = find.textContaining(
        RegExp(r'3 (месяца|мес\.) 12 (дней|дн\.)'),
      );
      expect(age, findsOneWidget);
      final text = tester.widget<Text>(age);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(
        tester.getSize(find.byType(SceneLabel)).height,
        lessThanOrEqualTo(PetHeader.height),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Кольца ухода при запуске (U-12)', () {
    // U-12 (06.12): новичок попадал в комнату, где ряд уже свернулся под
    // окнами запуска. С 12.12 (список по TestFlight, п. 9) ряд сам не
    // сворачивается вовсе — ни под окнами, ни после них; прятать его может
    // только сам человек нажатием на кнопку.
    final food = find.byIcon(Icons.restaurant);

    Future<void> panel(WidgetTester tester) => tester.pumpWidget(
      app(
        const Scaffold(
          body: CareStatsPanel(stats: BearCareStats(), stage: BearStage.adult),
        ),
      ),
    );

    testWidgets('пока окна открыты и после них — ряд открыт', (tester) async {
      await panel(tester);
      // окна запуска (рождение, имя, «Сегодня») — сколько угодно
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
      // закрыли последнее окно — ряд по-прежнему открыт
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(food, findsOneWidget);
    });

    testWidgets('свернуть — только кнопкой', (tester) async {
      await panel(tester);
      await tester.tap(find.byKey(const ValueKey('care.toggle')));
      await tester.pumpAndSettle();
      expect(food, findsNothing);
    });
  });

  group('Окно имени (U-09)', () {
    testWidgets('правило и счётчик тёмные, стекло плотное', (tester) async {
      screen(tester, const Size(375, 667));
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showRenamePetDialog(
                  context: context,
                  current: '',
                  onSubmit: (_) async => null,
                  firstRun: true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final note = tester.widget<Text>(find.byKey(const ValueKey('name-note')));
      final color = note.style!.color!;
      // Цвет основного текста, а не светло-серый второстепенный.
      expect(
        color.toARGB32() & 0xFFFFFF,
        AppColors.textPrimary.toARGB32() & 0xFFFFFF,
      );
      expect(color.a, greaterThanOrEqualTo(0.8));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration!.counterStyle!.color, color);
      expect(tester.widget<GlassPanel>(find.byType(GlassPanel)).dense, isTrue);
    });
  });

  group('Окна над лапой и лентой (U-11) и крупнее на планшете (U-41)', () {
    const dailyJson = {
      'gift': {
        'available': true,
        'next_day': 3,
        'claimed_day': 2,
        'rewards': [20, 20, 20, 20, 20, 20, 70],
        'can_restore': true,
        'restore_price': 30,
      },
      'tasks': [
        {'id': 'cook', 'target': 1, 'progress': 1, 'done': true, 'reward': 15},
        {'id': 'pet', 'target': 3, 'progress': 1, 'done': false, 'reward': 10},
        {
          'id': 'meal_on_time',
          'target': 2,
          'progress': 0,
          'done': false,
          'reward': 15,
        },
      ],
      'weekly': {'days_done': 2, 'target': 5, 'reward': 50, 'claimed': false},
    };

    Future<double> openDaily(WidgetTester tester, Size size) async {
      screen(tester, size);
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 1)),
      )..setDaily(DailyInfo.fromJson(dailyJson));
      addTearDown(game.dispose);
      addTearDown(bear.dispose);
      late double reserve;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              reserve = HomeZones.bottomReserve(context);
              return Scaffold(
                body: TextButton(
                  onPressed: () => showDailySheet(context, game),
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return reserve * TabletScale.scaleFor(size);
    }

    testWidgets('телефон 375×667: «Сегодня» не ложится на ленту', (
      tester,
    ) async {
      const size = Size(375, 667);
      final reserve = await openDaily(tester, size);
      // Лента над лапой: 102 + её высота — и зазор.
      expect(
        reserve,
        HomeZones.stripBottomPhone + EmotionTestStrip.height + HomeZones.gap,
      );
      final rect = tester.getRect(find.byType(GlassPanel));
      expect(rect.bottom, lessThanOrEqualTo(size.height - reserve + 0.5));
      // Длинное окно листается: строка задания недели достижима.
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('daily-weekly')),
        find.byType(SingleChildScrollView).last,
        const Offset(0, -40),
      );
      expect(find.byKey(const ValueKey('daily-weekly')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('планшет 820×1180: окно крупнее и над лапой', (tester) async {
      const size = Size(820, 1180);
      final reserve = await openDaily(tester, size);
      final rect = tester.getRect(find.byType(GlassPanel));
      final k = TabletScale.scaleFor(size);
      // 360 точек окна × общее увеличение × увеличение окон.
      expect(rect.width, closeTo(360 * k * kTabletWindowBoost, 1));
      expect(rect.bottom, lessThanOrEqualTo(size.height - reserve + 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('телефон: увеличение окон не действует', (tester) async {
      const size = Size(430, 932);
      await openDaily(tester, size);
      final rect = tester.getRect(find.byType(GlassPanel));
      expect(rect.width, closeTo(360, 0.5));
    });
  });
}
