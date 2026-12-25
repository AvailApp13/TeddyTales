import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/birth_intro.dart';

/// «Родился малыш!» при первом запуске (КП 2.1, 2.2; заказчик 26.09):
/// сначала ролик рождения на весь экран (раскадровка 12.12), карточка
/// проявляется на его золоте, золото тает — за ним комната.
void main() {
  late BearController bear;
  late GameState game;

  GameState makeGame(BearSkin skin) {
    bear = BearController();
    game = GameState(
      bear: bear,
      profile: PetProfile(
        name: PetProfile.defaultName,
        birthAt: DateTime(2026, 9, 26),
        skin: skin,
        zodiac: BearZodiac.libra,
        birthHeightCm: 16.6,
        birthWeightG: 186,
      ),
    );
    addTearDown(game.dispose);
    addTearDown(bear.dispose);
    return game;
  }

  Future<void> open(
    WidgetTester tester, {
    bool movie = true,
    VoidCallback? onMovieEnded,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBirthIntro(
                context,
                game: game,
                trait: BearTrait.affectionate,
                movie: movie,
                onMovieEnded: onMovieEnded,
              ),
              child: const Text('комната'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('комната'));
    // Маршрут ролика появляется за 300 мс, список файлов читается сразу.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> wait(WidgetTester tester, Duration d) async {
    final steps = d.inMilliseconds ~/ 100;
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final movieScreen = find.byKey(const ValueKey('birth-movie'));
  final goldMelt = find.byKey(const ValueKey('birth-gold-melt'));
  final title = find.text('Родился малыш!');

  testWidgets('ролик → «Пропустить» → карточка на золоте, без окошка видео', (
    tester,
  ) async {
    makeGame(BearSkin.girl);
    var movieEnded = 0;
    await open(tester, onMovieEnded: () => movieEnded++);

    // Ролик на весь экран; файлов пока нет — заглушка. Карточки ещё нет.
    expect(movieScreen, findsOneWidget);
    expect(find.byKey(const ValueKey('birth-movie-stub')), findsOneWidget);
    expect(title, findsNothing);
    expect(
      tester.getSize(movieScreen),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );

    // «Назад» до 5-й секунды не уводит с ролика.
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    await nav.maybePop();
    await tester.pump();
    expect(movieScreen, findsOneWidget);
    expect(movieEnded, 0);

    await wait(tester, const Duration(seconds: 6));
    expect(find.text('Пропустить'), findsOneWidget);
    await tester.tap(find.text('Пропустить'));
    // Золото набирается 0,3 с (с кадра после нажатия), затем ролик
    // сообщает, что кончился.
    await wait(tester, const Duration(milliseconds: 500));
    expect(movieEnded, 1);

    // Карточка проявляется поверх золота: золото держится полностью.
    await tester.pump(const Duration(milliseconds: 100));
    expect(title, findsOneWidget);
    expect(goldMelt, findsOneWidget);
    expect(tester.widget<ColoredBox>(goldMelt).color.a, 1);

    // Карточка встала (0,4 с) — ролик под золотом убран, золото только
    // начинает таять.
    await wait(tester, const Duration(milliseconds: 400));
    expect(movieScreen, findsNothing);
    expect(goldMelt, findsOneWidget);
    expect(tester.widget<ColoredBox>(goldMelt).color.a, greaterThan(0.9));

    // Золото тает за 0,6 с после 0,4 с проявления — за ним комната.
    await tester.pumpAndSettle();
    expect(goldMelt, findsNothing);
    expect(find.text('комната'), findsOneWidget);

    // Окошка «Видео рождения» в карточке больше нет.
    expect(find.byKey(const ValueKey('birth-video-placeholder')), findsNothing);
    expect(find.text('Видео рождения'), findsNothing);
    expect(find.text('девочка · JOY'), findsOneWidget);
    expect(find.text('16,6 см'), findsOneWidget);
    expect(find.text('186 г'), findsOneWidget);
    expect(find.textContaining('Весы'), findsOneWidget);
    // У девочки черта в женском роде (тест 06.12, U-14).
    expect(find.text('Ласковая'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('birth-intro-name')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('birth-intro-name')));
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    expect(movieEnded, 1);
  });

  testWidgets('ролик доиграл до конца — карточка на золоте', (tester) async {
    makeGame(BearSkin.boy);
    var movieEnded = 0;
    await open(tester, onMovieEnded: () => movieEnded++);
    await wait(tester, const Duration(seconds: 28));
    expect(title, findsNothing);
    expect(find.text('Добро пожаловать домой!'), findsOneWidget);
    await wait(tester, const Duration(milliseconds: 1600));
    expect(movieEnded, 1);
    expect(title, findsOneWidget);
    expect(find.text('мальчик · SLOW'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(movieScreen, findsNothing);
    expect(goldMelt, findsNothing);
  });

  testWidgets('ролик уже видели — сразу карточка, без золота', (tester) async {
    makeGame(BearSkin.boy);
    var movieEnded = 0;
    await open(tester, movie: false, onMovieEnded: () => movieEnded++);
    await tester.pumpAndSettle();
    expect(movieScreen, findsNothing);
    expect(goldMelt, findsNothing);
    expect(title, findsOneWidget);
    expect(movieEnded, 0);
  });
}
