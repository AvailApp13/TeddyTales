import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/game_calendar.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/l10n/sections_l10n.dart';
import 'package:teddy_tales/theme/app_theme.dart';
import 'package:teddy_tales/widgets/pet_header.dart';
import 'package:teddy_tales/widgets/scene_label.dart';
import 'package:teddy_tales/widgets/share_button.dart';

/// Шапка с настоящими шрифтами (Nunito, CJK): что помещается во вторую
/// строку «стадия · день» на ходовых iPhone (тест 06.12, U-10, и его
/// проверка). Обычные тесты рисуют буквы квадратами — ширину строки по
/// ним не узнать.
void main() {
  setUpAll(() async {
    for (final (family, file) in [
      ('Nunito', 'assets/fonts/Nunito.ttf'),
      ('CJK', 'assets/fonts/CJK-Subset.ttf'),
      ('Roboto', 'assets/fonts/Roboto-Regular.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    }
  });

  /// Шапка на экране шириной [screen] точек, как на главном экране: поля
  /// по 16 слева и справа, 5000 монет, имя из 15 знаков.
  Future<List<RenderParagraph>> header(
    WidgetTester tester, {
    required double screen,
    required String lang,
    required BearStage stage,
    required GameAge age,
  }) async {
    tester.view
      ..physicalSize = Size(screen, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        locale: Locale(lang),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PetHeader(
              profile: PetProfile(
                name: 'Ваня-Медвежонок',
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
    );
    await tester.pump();
    return tester
        .renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(SceneLabel),
            matching: find.byType(RichText),
          ),
        )
        .toList();
  }

  /// Имя, стадия, « · день»: ни одна строка не ушла под многоточие.
  void expectWhole(List<RenderParagraph> lines, String what) {
    expect(lines, hasLength(3), reason: what);
    for (final line in lines) {
      expect(
        line.didExceedMaxLines,
        isFalse,
        reason: '$what: «${line.text.toPlainText()}» обрезано',
      );
    }
    // Мельче 0,8 от 11,5 пт строка не становится.
    expect(
      lines[1].text.style!.fontSize,
      greaterThanOrEqualTo(11.5 * SceneLabel.minSubtitleScale - 0.01),
      reason: what,
    );
  }

  const month3 = GameAge(months: 3, days: 12);

  testWidgets('iPhone 390, ru: «Подрастающий · 3 месяца 12 дней» целиком', (
    tester,
  ) async {
    final lines = await header(
      tester,
      screen: 390,
      lang: 'ru',
      stage: BearStage.growing,
      age: month3,
    );
    expectWhole(lines, 'ru 390');
    expect(lines[1].text.toPlainText(), 'Подрастающий');
  });

  testWidgets('iPhone 375 и 390, en: «Growing up · 3 months 12 days»', (
    tester,
  ) async {
    for (final screen in [375.0, 390.0]) {
      final lines = await header(
        tester,
        screen: screen,
        lang: 'en',
        stage: BearStage.growing,
        age: month3,
      );
      expectWhole(lines, 'en $screen');
    }
  });

  testWidgets('iPhone 390, en: все стадии и самый длинный возраст', (
    tester,
  ) async {
    for (final (stage, age) in [
      (BearStage.crawling, const GameAge(months: 2, days: 28)),
      (BearStage.firstSteps, const GameAge(months: 4, days: 28)),
      (BearStage.growing, const GameAge(months: 11, days: 28)),
      (BearStage.adult, const GameAge(months: 25, days: 28)),
    ]) {
      final lines = await header(
        tester,
        screen: 390,
        lang: 'en',
        stage: stage,
        age: age,
      );
      expectWhole(lines, 'en 390 ${stage.name}');
    }
  });

  testWidgets('китайский — целиком и без уменьшения уже на 375', (
    tester,
  ) async {
    for (final (stage, age) in [
      (BearStage.newborn, const GameAge(months: 0, days: 0)),
      (BearStage.crawling, const GameAge(months: 2, days: 28)),
      (BearStage.growing, const GameAge(months: 11, days: 28)),
      (BearStage.adult, const GameAge(months: 25, days: 28)),
    ]) {
      final lines = await header(
        tester,
        screen: 375,
        lang: 'zh',
        stage: stage,
        age: age,
      );
      expectWhole(lines, 'zh 375 ${stage.name}');
      expect(lines[1].text.style!.fontSize, 11.5);
    }
  });

  testWidgets('новорождённый на 375: «Новорождённый · 0 дней» почти в полный '
      'рост', (tester) async {
    final lines = await header(
      tester,
      screen: 375,
      lang: 'ru',
      stage: BearStage.newborn,
      age: const GameAge(months: 0, days: 0),
    );
    expectWhole(lines, 'ru 375 newborn');
    // До проверки было 10,5 пт (поля 10 и зазор 8), теперь 11,46.
    expect(lines[1].text.style!.fontSize, closeTo(11.5, 0.1));
  });

  testWidgets('большой iPhone 430, ru: все стадии целиком', (tester) async {
    for (final (stage, age) in [
      (BearStage.crawling, const GameAge(months: 2, days: 28)),
      (BearStage.growing, const GameAge(months: 11, days: 28)),
      (BearStage.adult, const GameAge(months: 25, days: 28)),
    ]) {
      final lines = await header(
        tester,
        screen: 430,
        lang: 'ru',
        stage: stage,
        age: age,
      );
      expectWhole(lines, 'ru 430 ${stage.name}');
    }
  });

  test('сокращённый возраст (заказчик 07.12, U-10)', () {
    final ru = lookupAppLocalizations(const Locale('ru'));
    final en = lookupAppLocalizations(const Locale('en'));
    final zh = lookupAppLocalizations(const Locale('zh'));
    for (final (l10n, months, days, want) in [
      (ru, 3, 12, '3 мес. 12 дн.'),
      (ru, 1, 0, '1 мес.'),
      (ru, 0, 2, '2 дн.'),
      (ru, 0, 0, '0 дн.'),
      (ru, 11, 21, '11 мес. 21 дн.'),
      (en, 3, 12, '3 mo 12 d'),
      (en, 1, 0, '1 mo'),
      (en, 0, 1, '1 d'),
      (zh, 3, 12, '3个月12天'),
    ]) {
      expect(formatAgeShort(l10n, GameAge(months: months, days: days)), want);
    }
  });

  testWidgets('iPhone 375, ru: не помещается — сокращается возраст, а не '
      'стадия: «Подрастающий · 3 мес. 12 дн.»', (tester) async {
    for (final (stage, age, title, tail) in [
      (BearStage.growing, month3, 'Подрастающий', ' · 3 мес. 12 дн.'),
      (
        BearStage.growing,
        const GameAge(months: 11, days: 28),
        'Подрастающий',
        ' · 11 мес. 28 дн.',
      ),
      (BearStage.firstSteps, month3, 'Первые шаги', ' · 3 мес. 12 дн.'),
      (BearStage.newborn, month3, 'Новорождённый', ' · 3 мес. 12 дн.'),
    ]) {
      final lines = await header(
        tester,
        screen: 375,
        lang: 'ru',
        stage: stage,
        age: age,
      );
      expectWhole(lines, 'ru 375 ${stage.name}');
      expect(lines[1].text.toPlainText(), title);
      expect(lines[2].text.toPlainText(), tail);
    }
  });

  testWidgets('помещается — полные слова: ru 390 и 430, «0 дней» на 375', (
    tester,
  ) async {
    for (final (screen, stage, age, tail) in [
      (390.0, BearStage.growing, month3, ' · 3 месяца 12 дней'),
      (430.0, BearStage.growing, month3, ' · 3 месяца 12 дней'),
      (
        430.0,
        BearStage.growing,
        const GameAge(months: 11, days: 28),
        ' · 11 месяцев 28 дней',
      ),
      (375.0, BearStage.adult, month3, ' · 3 месяца 12 дней'),
      (
        375.0,
        BearStage.newborn,
        const GameAge(months: 0, days: 0),
        ' · 0 дней',
      ),
      (
        375.0,
        BearStage.crawling,
        const GameAge(months: 0, days: 28),
        ' · 28 дней',
      ),
    ]) {
      final lines = await header(
        tester,
        screen: screen,
        lang: 'ru',
        stage: stage,
        age: age,
      );
      expectWhole(lines, 'ru $screen ${stage.name}');
      expect(lines[2].text.toPlainText(), tail, reason: 'ru $screen');
    }
  });

  testWidgets('iPhone 375, en: «Crawling baby · 3 mo 12 d», шире — полностью', (
    tester,
  ) async {
    for (final (screen, tail) in [
      (375.0, ' · 3 mo 12 d'),
      (390.0, ' · 3 months 12 days'),
    ]) {
      final lines = await header(
        tester,
        screen: screen,
        lang: 'en',
        stage: BearStage.crawling,
        age: month3,
      );
      expectWhole(lines, 'en $screen');
      expect(lines[1].text.toPlainText(), 'Crawling baby');
      expect(lines[2].text.toPlainText(), tail);
    }
  });

  testWidgets('возраст не обрезается нигде; капсула не наезжает на кнопки', (
    tester,
  ) async {
    for (final lang in ['ru', 'en']) {
      for (final screen in [375.0, 390.0]) {
        final lines = await header(
          tester,
          screen: screen,
          lang: lang,
          stage: BearStage.crawling,
          age: const GameAge(months: 11, days: 28),
        );
        expect(lines.last.didExceedMaxLines, isFalse, reason: '$lang $screen');
        final capsule = tester.getRect(find.byType(SceneLabel));
        final share = tester.getRect(find.byType(ShareButton));
        expect(
          share.left - capsule.right,
          greaterThanOrEqualTo(PetHeader.capsuleGap - 0.01),
          reason: '$lang $screen',
        );
        expect(capsule.height, lessThanOrEqualTo(PetHeader.height));
      }
    }
  });
}
