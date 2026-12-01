import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teddy_tales/alarm/wake_alarm.dart';
import 'package:teddy_tales/backend/email_auth.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/email_auth_screen.dart';
import 'package:teddy_tales/screens/home_screen.dart' show wakeAlarmText;
import 'package:teddy_tales/screens/settings_screen.dart';
import 'package:teddy_tales/widgets/notify_prompt.dart';
import 'package:teddy_tales/widgets/tablet_scale.dart';
import 'package:teddy_tales/widgets/top_toast.dart';

/// Подсказки со словом «телефон» (заказчик 01.12: «Да, на планшете
/// «планшета»»): на планшете — «планшета», на телефоне — как было.
void main() {
  const tablet = Size(820, 1180);
  const phone = Size(390, 844);
  final born = DateTime(2026, 9, 20);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  GameState game0() {
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: born),
    );
    addTearDown(game.dispose);
    addTearDown(bear.dispose);
    return game;
  }

  /// Приложение на экране [screen] — так же, как в `main.dart`: всё внутри
  /// [TabletScale].
  Future<void> pumpOn(WidgetTester tester, Size screen, Widget home) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
        builder: (context, child) => TabletScale(child: child!),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Что стоит в «телефоне» на этом экране: (телефона, Телефон, телефоне).
  (String, String, String) wordsOn(Size screen) => screen == tablet
      ? ('планшета', 'Планшет', 'планшете')
      : ('телефона', 'Телефон', 'телефоне');

  testWidgets('будильник: «Часы» и настройки планшета / телефона', (
    tester,
  ) async {
    for (final screen in [tablet, phone]) {
      late BuildContext ctx;
      await pumpOn(
        tester,
        screen,
        Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: SizedBox.expand());
          },
        ),
      );
      final (gen, _, loc) = wordsOn(screen);
      const at = TimeOfDay(hour: 7, minute: 30);
      expect(
        wakeAlarmText(ctx, WakeAlarmOutcome.clock, at, null),
        'Будильник на 7:30 стоит в «Часах» $gen',
      );
      expect(
        wakeAlarmText(
          ctx,
          WakeAlarmOutcome.clock,
          at,
          const TimeOfDay(hour: 8, minute: 0),
        ),
        'Будильник на 7:30 стоит в «Часах» $gen. '
        'Прежний, на 8:00, остался в «Часах» — выключите его там',
      );
      expect(
        wakeAlarmText(ctx, WakeAlarmOutcome.denied, at, null),
        endsWith('в настройках $gen'),
      );
      expect(
        wakeAlarmText(ctx, WakeAlarmOutcome.preview, at, null),
        startsWith('На $loc будильник на 7:30'),
      );
      // где слова «телефон» не было — одинаково
      expect(
        wakeAlarmText(ctx, WakeAlarmOutcome.failed, at, null),
        'Будильник поставить не удалось. Попробуйте ещё раз',
      );
    }
  });

  testWidgets('уведомления не разрешены: «Планшет» / «Телефон»', (
    tester,
  ) async {
    for (final screen in [tablet, phone]) {
      SharedPreferences.setMockInitialValues({});
      final game = game0()..onAskNotifications = () async => false;
      await pumpOn(
        tester,
        screen,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => maybeAskNotifications(
                context,
                game,
                now: born.add(const Duration(days: 2)),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notify-yes')));
      await tester.pumpAndSettle();
      final (gen, nom, _) = wordsOn(screen);
      expect(
        find.text(
          '$nom не разрешил уведомления. '
          'Включите их в настройках $gen → TeddyTales.',
        ),
        findsOneWidget,
        reason: '$screen',
      );
      await tester.pump(TopToasts.defaultDuration);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('настройки: войти «с другого планшета» / «телефона»', (
    tester,
  ) async {
    for (final screen in [tablet, phone]) {
      final game = game0()
        ..onLinkEmail = ((email, password) async => SignUpOutcome.signedIn)
        ..onLinkApple = (() async => true);
      await pumpOn(
        tester,
        screen,
        SettingsScreen(
          key: ValueKey('settings-$screen'),
          game: game,
          language: BearLanguage.ru,
          onLanguageChanged: (_) {},
          // раздел «Аккаунт» виден вместе с выходом — как в приложении
          onSignOut: () {},
        ),
      );
      final (gen, _, _) = wordsOn(screen);
      expect(
        find.text(
          'Мишка, монеты и вещи останутся, а войти можно будет и с '
          'другого $gen',
        ),
        findsOneWidget,
        reason: '$screen',
      );
      expect(
        find.text(
          screen == tablet
              ? 'Вход с любого iPad, мишка не потеряется'
              : 'Вход с любого iPhone, мишка не потеряется',
        ),
        findsOneWidget,
        reason: '$screen',
      );
    }
  });

  testWidgets('почта: «на любом планшете» / «телефоне»', (tester) async {
    for (final screen in [tablet, phone]) {
      final (gen, _, loc) = wordsOn(screen);
      await pumpOn(
        tester,
        screen,
        EmailAuthScreen(
          key: ValueKey('sign-in-$screen'),
          auth: null,
          startWithSignIn: true,
          onSignedIn: () async {},
        ),
      );
      expect(
        find.text('Войдите — мишка, кошелёк и покупки вернутся на любом $loc.'),
        findsOneWidget,
        reason: '$screen',
      );
      await pumpOn(
        tester,
        screen,
        EmailAuthScreen(
          key: ValueKey('link-$screen'),
          auth: null,
          link: (email, password) async => SignUpOutcome.signedIn,
          onSignedIn: () async {},
        ),
      );
      expect(
        find.textContaining('можно войти и с другого $gen.'),
        findsOneWidget,
        reason: '$screen',
      );
    }
  });
}
