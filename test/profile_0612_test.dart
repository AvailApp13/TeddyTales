import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/email_auth.dart' show SignUpOutcome;
import 'package:teddy_tales/backend/pet_snapshot.dart' show AccountInfo;
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/email_auth_screen.dart';
import 'package:teddy_tales/screens/growth_screen.dart';
import 'package:teddy_tales/screens/legal_screen.dart';
import 'package:teddy_tales/screens/profile_screen.dart';
import 'package:teddy_tales/screens/settings_screen.dart';
import 'package:teddy_tales/theme/app_colors.dart';
import 'package:teddy_tales/widgets/app_version_text.dart';
import 'package:teddy_tales/widgets/glass_cover.dart';
import 'package:teddy_tales/widgets/glass_panel.dart';
import 'package:teddy_tales/widgets/hero_portrait.dart';
import 'package:teddy_tales/widgets/platform_view_blur.dart';
import 'package:teddy_tales/widgets/share_card.dart';

/// Профиль, рост, настройки, «Поделиться» — исправления по пользовательскому
/// тесту 06.12 (`docs/ux-test-2026-12-06.md`, решения заказчика в «Статусе»
/// пунктов U-06, U-17, U-18, U-19, U-29, U-30, U-31, U-32, U-34, U-58,
/// U-59, U-60, U-61, U-64; U-61 — в `progress_sync_test.dart`).
void main() {
  late BearController bear;
  late GameState game;

  PetProfile born({BearSkin skin = BearSkin.boy}) => PetProfile(
    name: 'Тедди',
    birthAt: DateTime(2026, 6, 1),
    skin: skin,
    zodiac: BearZodiac.leo,
    birthHeightCm: 15.3,
    birthWeightG: 184,
  );

  setUp(() {
    bear = BearController();
    game = GameState(bear: bear, profile: born());
  });

  tearDown(() {
    game.dispose();
    bear.dispose();
  });

  Widget wrap(Widget child, {String locale = 'ru'}) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  Widget profile({
    VoidCallback? onOpenDiary,
    Widget Function(BearSkin, BearTrait)? portrait,
  }) => ProfileScreen(
    controller: bear,
    game: game,
    onOpenGrowth: () {},
    onOpenDiary: onOpenDiary,
    onOpenSettings: () {},
    onSignOut: () {},
    portrait: portrait,
  );

  group('U-34: возраст в настоящих сутках', () {
    final birth = DateTime(2026, 12, 6, 10);
    const calendar = GameCalendar();

    test('через 50 минут — 0 дней, а не «1 день»', () {
      expect(
        calendar.ageAt(birth, now: birth.add(const Duration(minutes: 50))),
        const GameAge(months: 0, days: 0),
      );
    });

    test('через 12 часов — всё ещё 0 дней, через сутки — 1 день', () {
      expect(
        calendar.ageAt(birth, now: birth.add(const Duration(hours: 12))),
        const GameAge(months: 0, days: 0),
      );
      expect(
        calendar.ageAt(birth, now: birth.add(const Duration(days: 1))),
        const GameAge(months: 0, days: 1),
      );
    });

    test('14 суток — 14 дней, как «Рост и развитие»', () {
      expect(
        calendar.ageAt(birth, now: birth.add(const Duration(days: 14))),
        const GameAge(months: 0, days: 14),
      );
    });

    test('после 30 суток — месяц и дни', () {
      expect(
        calendar.ageAt(birth, now: birth.add(const Duration(days: 45))),
        const GameAge(months: 1, days: 15),
      );
    });
  });

  group('U-30: версия в веб-сборке из version.json', () {
    test('версия и номер сборки', () {
      expect(
        versionFromJson({'version': '0.1.0', 'build_number': '42'}),
        '0.1.0 (42)',
      );
      expect(versionFromJson({'version': '0.1.0'}), '0.1.0');
      expect(versionFromJson({'build_number': '42'}), '');
      expect(versionFromJson({}), '');
    });
  });

  group('U-31: текст приглашения — «в окне Поделиться»', () {
    for (final locale in const ['ru', 'en', 'zh']) {
      test(locale, () async {
        final l10n = await AppLocalizations.delegate.load(Locale(locale));
        final text = l10n.inviteShareText('ZP65BM', 100, 'https://x.io');
        expect(text, contains(l10n.shareAction));
        expect(text, contains('ZP65BM'));
        expect(text, isNot(contains('профил')));
        expect(text, isNot(contains('profile')));
        expect(text, isNot(contains('个人资料')));
      });
    }
  });

  group('U-60: «Рост и развитие»', () {
    testWidgets('значки стадий — значки меню, без эмодзи; «до 14-го дня»', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(GrowthScreen(controller: bear)));
      await tester.pumpAndSettle();

      for (final stage in BearStage.values) {
        final icon = find.byKey(ValueKey('growth-icon-${stage.name}'));
        expect(icon, findsOneWidget);
        expect(
          find.descendant(of: icon, matching: find.byType(Icon)),
          findsOneWidget,
        );
      }
      for (final emoji in const ['🐣', '🐻', '🚶', '🧸', '🎓']) {
        expect(find.text(emoji), findsNothing);
      }
      // Значки разные — у каждой стадии свой.
      expect(
        BearStage.values.map(GrowthScreen.iconOf).toSet(),
        hasLength(BearStage.values.length),
      );
      expect(find.text('до 14-го дня'), findsOneWidget);
    });
  });

  group('U-06: «Дневник» спрятан', () {
    testWidgets('без обработчика строки «Дневник» нет', (tester) async {
      await tester.pumpWidget(wrap(profile()));
      await tester.pumpAndSettle();
      final daily = find.text('Подарок и задания дня');
      await tester.scrollUntilVisible(daily, 200);
      expect(find.text('Дневник'), findsNothing);
      expect(find.text('Рост и развитие'), findsOneWidget);
    });

    testWidgets('с обработчиком — есть (вернуть можно одной строкой)', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(profile(onOpenDiary: () {})));
      await tester.pumpAndSettle();
      final diary = find.text('Дневник');
      await tester.scrollUntilVisible(diary, 200);
      expect(diary, findsOneWidget);
    });
  });

  group('U-18: портрет своего героя', () {
    testWidgets('портрет — то, что дал главный экран, с героем и характером', (
      tester,
    ) async {
      final calls = <(BearSkin, BearTrait)>[];
      game.dispose();
      game = GameState(
        bear: bear,
        profile: born(skin: BearSkin.girl),
      );
      await tester.pumpWidget(
        wrap(
          profile(
            portrait: (skin, trait) {
              calls.add((skin, trait));
              return const SizedBox(key: ValueKey('fake-portrait'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-portrait')), findsOneWidget);
      expect(find.byIcon(Icons.pets), findsNothing);
      expect(calls.last.$1, BearSkin.girl);
      expect(calls.last.$2, bear.state.trait);
    });

    test('в круге — голова и плечи: центр головы в центре круга', () {
      const d = 96.0;
      final board = HeroPortrait.boardIn(d);
      final k = board.width / 1024;
      final c = board.topLeft + HeroPortrait.center * k;
      expect(c.dx, closeTo(d / 2, 1e-9));
      expect(c.dy, closeTo(d / 2, 1e-9));
      // рот (514; 504) — в нижней половине круга, уши (~200) — в верхней
      expect((board.top + 504 * k), greaterThan(d / 2));
      expect((board.top + 200 * k), lessThan(d / 2));
      expect((board.top + 200 * k), greaterThan(0));
    });
  });

  group('U-29: экраны из профиля — на плотном фоне', () {
    testWidgets('glassRoute(solid): плотный фон вместо размытой комнаты', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const Scaffold()),
      );
      nav.currentState!.push<void>(
        glassRoute(const Text('плотный'), solid: true),
      );
      await tester.pumpAndSettle();
      final box = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('glass-solid')),
      );
      expect(box.color, AppColors.background);
      expect(box.color.a, 1.0);

      nav.currentState!.pop();
      await tester.pumpAndSettle();
      nav.currentState!.push<void>(glassRoute(const Text('стекло')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-solid')), findsNothing);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('«Сегодня» из профиля — на плотной подложке', (tester) async {
      await tester.pumpWidget(wrap(profile()));
      await tester.pumpAndSettle();
      final daily = find.text('Подарок и задания дня');
      await tester.scrollUntilVisible(daily, 200);
      await tester.tap(daily);
      await tester.pumpAndSettle();
      final barriers = tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .where((b) => b.color != null);
      expect(barriers.map((b) => b.color), contains(AppColors.background));
    });
  });

  group('U-17: главный экран под профилем размыт', () {
    // Браузер: Rive рисует мимо Flutter — главный экран размывает себя сам
    // (`GlassCover.selfBlur`; тесты идут не в браузере — задаём явно).
    testWidgets('размытие нарастает при открытии и снимается после', (
      tester,
    ) async {
      late GlassCover cover;
      final views = _FakeViews();
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: _CoverHost(
            onCover: (c) => cover = c,
            views: views,
            selfBlur: true,
          ),
        ),
      );
      ImageFiltered filter() =>
          tester.widget(find.byKey(const ValueKey('glass-cover-blur')));
      expect(filter().enabled, isFalse);

      final opened = cover.over(
        () => nav.currentState!.push<void>(glassRoute(const Text('профиль'))),
      );
      // Холсты Rive запомнены до появления профиля — портрет в нём не
      // размывается.
      expect(views.captured, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 170));
      expect(filter().enabled, isTrue);
      expect(cover.blur, inExclusiveRange(0, GlassCover.sigma));
      // Холсты размываются вместе с остальным (браузер: мишка Rive).
      expect(views.sigmas.last, cover.blur);
      await tester.pumpAndSettle();
      expect(cover.blur, GlassCover.sigma);
      expect(views.sigmas.last, GlassCover.sigma);

      // Из профиля — ещё экран: размытие держится, пока открыт любой.
      final inner = cover.over(
        () => nav.currentState!.push<void>(glassRoute(const Text('рост'))),
      );
      await tester.pumpAndSettle();
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      await inner;
      expect(cover.blur, GlassCover.sigma);
      expect(views.captured, 1);

      nav.currentState!.pop();
      await tester.pumpAndSettle();
      await opened;
      expect(cover.blur, 0);
      expect(filter().enabled, isFalse);
      expect(views.sigmas.last, 0, reason: 'размытие с холстов снято');
    });

    // Телефон (замер 60 к/с, 12.12): мишка — текстура Flutter, его и всю
    // комнату размывает один фон профиля — с силой обоих прежних слоёв;
    // пока профиль открыт до конца, анимации главного экрана стоят.
    testWidgets('на телефоне — одно размытие той же силы, главный экран '
        'стоит, пока профиль открыт', (tester) async {
      late GlassCover cover;
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: _CoverHost(onCover: (c) => cover = c, views: _FakeViews()),
        ),
      );
      ImageFiltered filter() =>
          tester.widget(find.byKey(const ValueKey('glass-cover-blur')));
      bool homeTicks() =>
          TickerMode.valuesOf(tester.element(find.text('комната'))).enabled;
      ui.ImageFilter? routeFilter() =>
          tester.widget<BackdropFilter>(find.byType(BackdropFilter)).filter;

      expect(cover.selfBlur, isFalse);
      // два слоя по 16 — одно размытие √(16² + 16²)
      expect(cover.routeSigma, closeTo(22.627, 0.001));
      expect(homeTicks(), isTrue);

      final opened = cover.over(
        () => nav.currentState!.push<void>(
          glassRoute(const Text('профиль'), blur: cover.routeSigma),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 170));
      // въезжает — главный экран живой, размыт только фоном профиля
      expect(filter().enabled, isFalse);
      expect(homeTicks(), isTrue);
      expect(find.byType(BackdropFilter), findsOneWidget);
      await tester.pumpAndSettle();
      expect(cover.covered.value, isTrue);
      expect(homeTicks(), isFalse, reason: 'под профилем главный экран стоит');
      expect(filter().enabled, isFalse);
      expect(
        routeFilter(),
        ui.ImageFilter.blur(sigmaX: cover.routeSigma, sigmaY: cover.routeSigma),
      );

      // Начал уходить — главный экран сразу живой, размытие гаснет с ним.
      nav.currentState!.pop();
      await tester.pump();
      expect(cover.covered.value, isFalse);
      await tester.pump(const Duration(milliseconds: 16));
      expect(homeTicks(), isTrue);
      await tester.pumpAndSettle();
      await opened;
      expect(cover.blur, 0);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    // Замер кадров «до / после»: прежние два размытия по 16 (главный экран
    // сам + фон профиля) и одно размытие телефона √2 × 16 — одна и та же
    // картинка. Разница — только у самой кромки экрана (≈ 1 размытие): там
    // прежнее размытие главного экрана уходило в прозрачность.
    testWidgets('одно размытие телефона на вид — как два прежних', (
      tester,
    ) async {
      final frame = GlobalKey();
      Future<Uint8List> shot({required bool selfBlur, double? blur}) async {
        late GlassCover cover;
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: MaterialApp(
              navigatorKey: nav,
              home: _CoverHost(
                onCover: (c) => cover = c,
                views: _FakeViews(),
                selfBlur: selfBlur,
                room: const _Patches(),
              ),
            ),
          ),
        );
        final opened = cover.over(
          () => nav.currentState!.push<void>(
            glassRoute(const SizedBox.shrink(), blur: blur ?? cover.routeSigma),
          ),
        );
        await tester.pumpAndSettle();
        final boundary =
            frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData();
          image.dispose();
          return data!.buffer.asUint8List();
        });
        nav.currentState!.pop();
        await tester.pumpAndSettle();
        await opened;
        return bytes!;
      }

      // как было на телефоне: главный экран размыт сам и фоном профиля
      final before = await shot(selfBlur: true);
      final after = await shot(selfBlur: false);
      // одно размытие прежней силы 16 — комната заметно резче
      final weak = await shot(selfBlur: false, blur: GlassCover.sigma);
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final w = size.width.round();
      final h = size.height.round();
      expect(before.length, w * h * 4);

      /// Разница в середине экрана (три сигмы от края): худшая и средняя,
      /// из 255.
      (int, double) diff(Uint8List a, Uint8List b) {
        const edge = 48;
        var worst = 0;
        var sum = 0;
        var n = 0;
        for (var y = edge; y < h - edge; y++) {
          for (var x = edge; x < w - edge; x++) {
            for (var c = 0; c < 4; c++) {
              final i = (y * w + x) * 4 + c;
              final d = (a[i] - b[i]).abs();
              if (d > worst) worst = d;
              sum += d;
              n++;
            }
          }
        }
        return (worst, sum / n);
      }

      final (worst, mean) = diff(before, after);
      // на глаз неотличимо
      expect(worst, lessThanOrEqualTo(8));
      expect(mean, lessThan(1));
      // а без поправки силы было бы видно — замер это различает
      expect(diff(before, weak).$1, greaterThan(16));
    });
  });

  group('U-64: размытие уходит вместе с профилем, без скачка', () {
    // Кадры по 16 мс — 60 к/с, как на телефоне.
    const frame = Duration(milliseconds: 16);

    late GlassCover cover;
    late GlobalKey<NavigatorState> nav;
    late _FakeViews views;
    // Завершится, когда профиль закроют.
    late Future<void> opened;

    /// Главный экран, поверх — профиль; открыт до конца.
    Future<void> openProfile(WidgetTester tester) async {
      nav = GlobalKey<NavigatorState>();
      views = _FakeViews();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: _CoverHost(onCover: (c) => cover = c, views: views),
        ),
      );
      opened = cover.over(
        () => nav.currentState!.push<void>(glassRoute(const Text('профиль'))),
      );
      await tester.pumpAndSettle();
      expect(cover.blur, GlassCover.sigma);
    }

    testWidgets('к последнему кадру размытие сошло на нет, кадр в кадр с '
        'экраном, за 200–350 мс', (tester) async {
      await openProfile(tester);

      // Фон профиля: размытие 16 × t и светлая дымка 0,38 × t — t по дымке.
      double routeBlur() {
        final haze = tester.widget<ColoredBox>(
          find.descendant(
            of: find.byType(BackdropFilter),
            matching: find.byType(ColoredBox),
          ),
        );
        return GlassCover.sigma * haze.color.a / 0.38;
      }

      double panel() => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text('профиль'),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;

      nav.currentState!.pop();
      await tester.pump();
      final frames = <({double cover, double route, double panel})>[];
      var elapsed = Duration.zero;
      while (find.text('профиль').evaluate().isNotEmpty) {
        frames.add((cover: cover.blur, route: routeBlur(), panel: panel()));
        await tester.pump(frame);
        elapsed += frame;
      }
      await opened;

      expect(elapsed.inMilliseconds, inInclusiveRange(200, 350));
      expect(frames.first.cover, GlassCover.sigma);
      for (final f in frames) {
        // Главный экран и фон профиля размыты одинаково, а размытие
        // гаснет ровно так же, как сам профиль.
        expect(f.cover, closeTo(f.route, 0.05));
        expect(f.route / GlassCover.sigma, closeTo(f.panel, 1e-6));
      }
      for (var i = 1; i < frames.length; i++) {
        expect(frames[i].cover, lessThanOrEqualTo(frames[i - 1].cover));
      }
      // Последняя треть ухода: профиль почти прозрачен — размытие гаснет
      // мягко, ни одного шага больше точки (было 1,2–2,8 точки за кадр).
      for (var i = frames.length * 2 ~/ 3; i < frames.length; i++) {
        expect(frames[i - 1].cover - frames[i].cover, lessThan(1));
      }
      // Последний кадр с профилем — размытие уже почти ноль: в резкость
      // комната не «щёлкает» (было ~3 точки на главном экране и ~3 на фоне
      // профиля, снимались одним кадром).
      expect(frames.last.cover, lessThan(0.5));
      expect(frames.last.route, lessThan(0.5));
      expect(cover.blur, 0);
      expect(views.sigmas.last, 0);
    });

    testWidgets('открыли снова, не дождавшись ухода, — размытие не прыгает', (
      tester,
    ) async {
      await openProfile(tester);

      nav.currentState!.pop();
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(frame);
      }
      final blurs = [cover.blur];
      expect(blurs.first, inExclusiveRange(0, GlassCover.sigma));
      await opened;

      final again = cover.over(
        () => nav.currentState!.push<void>(glassRoute(const Text('снова'))),
      );
      await tester.pump();
      for (var i = 0; i < 25; i++) {
        blurs.add(cover.blur);
        await tester.pump(frame);
      }
      // Нарастает с того же места, не круче обычного открытия (≈2 точки
      // за кадр); со сменой кривой по направлению прыгнуло бы на ~10.
      for (var i = 1; i < blurs.length; i++) {
        expect((blurs[i] - blurs[i - 1]).abs(), lessThan(3));
        expect(blurs[i], greaterThanOrEqualTo(blurs[i - 1] - 1e-9));
      }
      await tester.pumpAndSettle();
      expect(cover.blur, GlassCover.sigma);

      nav.currentState!.pop();
      await tester.pumpAndSettle();
      await again;
      expect(cover.blur, 0);
    });
  });

  group('U-19: фото на карточке «Поделиться» — своего героя', () {
    test('мальчик — SLOW, девочка — JOY', () {
      expect(sharePhotoOf(BearSkin.boy), 'assets/images/share_bear.jpg');
      expect(sharePhotoOf(BearSkin.girl), 'assets/images/share_bear_girl.jpg');
    });

    testWidgets('у девочки на карточке — фото девочки', (tester) async {
      game.dispose();
      game = GameState(
        bear: bear,
        profile: born(skin: BearSkin.girl),
      );
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: SingleChildScrollView(
              child: PetShareCard(game: game, stage: BearStage.growing),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName ==
                  'assets/images/share_bear_girl.jpg',
        ),
        findsOneWidget,
      );
    });
  });

  group('U-59: шапка как везде', () {
    testWidgets('привязка почты: «Сохранить мишку», круглая «Назад»', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          EmailAuthScreen(
            auth: null,
            link: (email, password) async => SignUpOutcome.signedIn,
            onSignedIn: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GlassScreenHeader), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(GlassScreenHeader),
          matching: find.text('Сохранить мишку'),
        ),
        findsOneWidget,
      );
      // Форма — сразу под шапкой, а не посередине экрана (было ~170 точек
      // пустоты на телефоне 375 × 667).
      final header = tester.getRect(find.byType(GlassScreenHeader));
      final form = tester.getRect(
        find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Column),
            )
            .first,
      );
      expect(form.top - header.bottom, lessThanOrEqualTo(8));
    });

    testWidgets('правовые тексты: та же шапка', (tester) async {
      await tester.pumpWidget(wrap(const LegalScreen(doc: LegalDoc.terms)));
      await tester.pumpAndSettle();
      expect(find.byType(GlassScreenHeader), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
    });
  });

  group('U-58: в настройках у гостя «Выйти» — ниже сохранения', () {
    testWidgets('«Сохранить мишку через почту» выше «Выйти»', (tester) async {
      game.onLinkEmail = (email, password) async => SignUpOutcome.signedIn;
      game.setAccount(const AccountInfo(isAnonymous: true));
      await tester.pumpWidget(
        wrap(
          SettingsScreen(
            game: game,
            language: BearLanguage.ru,
            onLanguageChanged: (_) {},
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final out = find.widgetWithText(ListTile, 'Выйти');
      await tester.scrollUntilVisible(out, 200);
      final link = find.byKey(const ValueKey('link-email'));
      expect(tester.getTopLeft(link).dy, lessThan(tester.getTopLeft(out).dy));
    });
  });
}

/// Главный экран в миниатюре: размытие под стеклянными экранами.
class _CoverHost extends StatefulWidget {
  const _CoverHost({
    required this.onCover,
    required this.views,
    this.selfBlur = false,
    this.room = const Scaffold(body: Text('комната')),
  });

  final ValueChanged<GlassCover> onCover;
  final _FakeViews views;

  /// Что на главном экране.
  final Widget room;

  /// Браузер: главный экран размывает себя сам (`GlassCover.selfBlur`).
  final bool selfBlur;

  @override
  State<_CoverHost> createState() => _CoverHostState();
}

/// Холсты Rive «на странице»: какое размытие им ставили.
class _FakeViews extends PlatformViewBlur {
  int captured = 0;
  final List<double> sigmas = [];

  @override
  void set(double sigma) => sigmas.add(sigma);
}

class _CoverHostState extends State<_CoverHost> with TickerProviderStateMixin {
  late final GlassCover _cover = GlassCover(
    vsync: this,
    capture: () {
      widget.views.captured++;
      return widget.views;
    },
    selfBlur: widget.selfBlur,
  );

  @override
  void initState() {
    super.initState();
    widget.onCover(_cover);
  }

  @override
  void dispose() {
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      GlassCoverBlur(cover: _cover, child: widget.room);
}

/// Комната для замера размытия: пёстрые пятна на светлом фоне.
class _Patches extends StatelessWidget {
  const _Patches();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF4EAD8),
    child: Stack(
      children: [
        for (var i = 0; i < 16; i++)
          Positioned(
            left: (i * 97) % 700 + 20.0,
            top: (i * 61) % 500 + 20.0,
            width: 40 + (i % 4) * 30.0,
            height: 30 + (i % 3) * 40.0,
            child: ColoredBox(
              color: Color.fromARGB(
                255,
                (i * 70) % 256,
                (i * 130) % 256,
                (i * 200) % 256,
              ),
            ),
          ),
      ],
    ),
  );
}
