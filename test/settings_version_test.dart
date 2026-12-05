import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/screens/settings_screen.dart';
import 'package:teddy_tales/widgets/app_version_text.dart';

/// Версия в настройках (КП 14.2) — из сборки, с номером сборки: «0.1.0 (N)».
/// До 05.12 там стояла константа «0.1.0» на любой сборке.
void main() {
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

  test('строка версии: с номером сборки и без', () {
    expect(formatAppVersion('0.1.0', '42'), '0.1.0 (42)');
    expect(formatAppVersion('0.1.0', ''), '0.1.0');
  });

  // Первым: PackageInfo запоминает ответ, после подмены значений
  // платформу уже не спрашивает.
  test('версия не прочиталась — пустая строка, без падения', () async {
    expect(await loadAppVersion(), '');
  });

  testWidgets('настройки показывают версию и номер этой сборки', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Teddy Tales',
      packageName: 'com.teddytales.app',
      version: '0.1.0',
      buildNumber: '57',
      buildSignature: '',
    );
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

    final version = find.byKey(const ValueKey('settings-version'));
    await tester.scrollUntilVisible(version, 200);
    expect(find.text('Версия'), findsOneWidget);
    expect(
      find.descendant(of: version, matching: find.text('0.1.0 (57)')),
      findsOneWidget,
    );
  });
}
