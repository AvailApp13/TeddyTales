import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/email_auth.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart' show AccountInfo;
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/email_auth_screen.dart';
import 'package:teddy_tales/screens/settings_screen.dart';

/// Гость привязывает почту к своему кабинету (КП 1.3): мишка остаётся.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    locale: const Locale('ru'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.byKey(const ValueKey('email')), email);
    await tester.enterText(find.byKey(const ValueKey('password')), password);
    await tester.pump();
  }

  group('Экран почты в режиме привязки', () {
    testWidgets('без вкладки «Войти», почта и пароль уходят на привязку', (
      tester,
    ) async {
      final linked = <String>[];
      final entered = <int>[];
      await tester.pumpWidget(
        wrap(
          EmailAuthScreen(
            auth: null,
            link: (email, password) async {
              linked.add('$email:$password');
              return SignUpOutcome.signedIn;
            },
            onSignedIn: () async => entered.add(1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(find.textContaining('Мишка останется тем же'), findsOneWidget);

      await fill(tester, ' mama@example.com ', 'secret1');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Сохранить мишку через почту'),
      );
      await tester.pump();
      await tester.pump();

      expect(linked, ['mama@example.com:secret1']);
      expect(entered, [1]);
    });

    testWidgets('занятая почта — просьба указать другую, без «Войти»', (
      tester,
    ) async {
      final entered = <int>[];
      await tester.pumpWidget(
        wrap(
          EmailAuthScreen(
            auth: null,
            link: (_, _) async => throw const EmailAuthException(
              EmailAuthError.alreadyRegistered,
            ),
            onSignedIn: () async => entered.add(1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await fill(tester, 'taken@example.com', 'secret1');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Сохранить мишку через почту'),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('уже занята другим аккаунтом'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Войти'), findsNothing);
      expect(entered, isEmpty);
    });

    testWidgets('сервер ждёт подтверждения — подсказка про письмо', (
      tester,
    ) async {
      final entered = <int>[];
      await tester.pumpWidget(
        wrap(
          EmailAuthScreen(
            auth: null,
            link: (_, _) async => SignUpOutcome.confirmEmail,
            onSignedIn: () async => entered.add(1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await fill(tester, 'mama@example.com', 'secret1');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Сохранить мишку через почту'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('link-pending')), findsOneWidget);
      expect(find.textContaining('mama@example.com'), findsWidgets);
      expect(entered, isEmpty);
    });
  });

  group('Пункт в настройках', () {
    late BearController bear;
    late GameState game;

    setUp(() {
      bear = BearController();
      game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
      );
    });

    tearDown(() {
      game.dispose();
      bear.dispose();
    });

    Widget settings() => wrap(
      SettingsScreen(
        game: game,
        language: BearLanguage.ru,
        onLanguageChanged: (_) {},
        // Раздел «Аккаунт» виден вместе с выходом — как в приложении.
        onSignOut: () {},
      ),
    );

    testWidgets('не гостю пункта нет', (tester) async {
      await tester.pumpWidget(settings());
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('link-email'), skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets(
      'гость привязывает почту: экран закрывается, «мишка сохранён»',
      (tester) async {
        final linked = <String>[];
        game.onLinkEmail = (email, password) async {
          linked.add(email);
          // Как в main.dart: пункт убирается, кабинет больше не гостевой.
          game
            ..onLinkEmail = null
            ..setAccount(AccountInfo(isAnonymous: false, email: email));
          return SignUpOutcome.signedIn;
        };
        await tester.pumpWidget(settings());
        await tester.pumpAndSettle();

        final tile = find.byKey(const ValueKey('link-email'));
        await tester.scrollUntilVisible(tile, 200);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(EmailAuthScreen), findsOneWidget);

        await fill(tester, 'mama@example.com', 'secret1');
        await tester.tap(
          find.widgetWithText(FilledButton, 'Сохранить мишку через почту'),
        );
        await tester.pumpAndSettle();

        expect(linked, ['mama@example.com']);
        expect(find.byType(EmailAuthScreen), findsNothing);
        expect(
          find.text('Готово: почта привязана, мишка сохранён.'),
          findsOneWidget,
        );
        // Почта встала — пункт пропал.
        expect(find.byKey(const ValueKey('link-email')), findsNothing);
        // Плашка уведомления сама уходит — досчитать её таймер.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );
  });
}
