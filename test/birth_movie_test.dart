import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/l10n/birth_l10n.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/birth_movie.dart';
import 'package:video_player/video_player.dart';

/// Ролик рождения «Луна-колыбель» на весь экран (раскадровка 12.12,
/// КП 2.1, 4.10): тайминги, тексты по языкам и героям, «Пропустить» с
/// 5-й секунды, золото в конце, заглушка без файла.
void main() {
  const script = BirthSceneScript();

  group('Сценарий «Луна-колыбель»', () {
    test('29 с, «Пропустить» с 5-й, золото с 28,5', () {
      expect(script.duration, const Duration(seconds: 29));
      expect(script.skipAvailableAfter, const Duration(seconds: 5));
      expect(script.goldAt, const Duration(milliseconds: 28500));
    });

    test('такты по раскадровке', () {
      expect(
        [
          for (final c in script.cues)
            (c.start.inMilliseconds, c.end.inMilliseconds, c.id),
        ],
        [
          (0, 4000, BirthSceneCueId.moon),
          (4000, 11000, BirthSceneCueId.starFall),
          (11000, 14000, BirthSceneCueId.firstBreath),
          (14000, 17000, BirthSceneCueId.awakening),
          (17000, 21000, BirthSceneCueId.firstCry),
          (21000, 23500, BirthSceneCueId.finale),
          (23500, 27500, BirthSceneCueId.home),
          (27500, 29000, BirthSceneCueId.welcome),
        ],
      );
    });

    test('субтитр на границах тактов', () {
      BirthSceneCueId? at(int ms) =>
          script.cueAt(Duration(milliseconds: ms))?.id;
      expect(at(0), BirthSceneCueId.moon);
      expect(at(3999), BirthSceneCueId.moon);
      expect(at(4000), BirthSceneCueId.starFall);
      expect(at(10999), BirthSceneCueId.starFall);
      expect(at(11000), BirthSceneCueId.firstBreath);
      expect(at(14000), BirthSceneCueId.awakening);
      expect(at(17000), BirthSceneCueId.firstCry);
      expect(at(21000), BirthSceneCueId.finale);
      expect(at(23499), BirthSceneCueId.finale);
      expect(at(23500), BirthSceneCueId.home);
      expect(at(27499), BirthSceneCueId.home);
      expect(at(27500), BirthSceneCueId.welcome);
      expect(at(28999), BirthSceneCueId.welcome);
      expect(at(29000), isNull);
    });

    test('золото: 0 до 28,5 с, половина к 28,75, всё к 29', () {
      double gold(int ms, {Duration? ramp}) =>
          script.goldAtPosition(Duration(milliseconds: ms), ramp: ramp);
      expect(gold(20000), 0);
      expect(gold(28500), 0);
      expect(gold(28750), closeTo(0.5, 1e-9));
      expect(gold(29000), 1);
      expect(gold(30000), 1);
      // «Уменьшить движение» — набирается за секунду.
      expect(gold(28000, ramp: BirthMovie.goldRampStill), 0);
      expect(gold(28500, ramp: BirthMovie.goldRampStill), closeTo(0.5, 1e-9));
    });
  });

  group('Субтитры по языкам и героям', () {
    // Тексты — из таблицы раскадровки 12.12.
    const ru = {
      BirthSceneCueId.moon: 'Ночь. Месяц качается, как колыбелька…',
      BirthSceneCueId.starFall:
          'Звёздочки собираются вокруг — одна падает прямо в месяц!',
      BirthSceneCueId.firstBreath: 'Первый вдох…',
      BirthSceneCueId.awakening: 'Малыш открывает глаза и осматривается.',
      BirthSceneCueId.firstCry: 'Первый плач — он зовёт вас.',
      BirthSceneCueId.finale: 'Он успокоился. Здравствуй, малыш.',
      BirthSceneCueId.home: 'Месяц несёт малыша домой, в колыбельку…',
      BirthSceneCueId.welcome: 'Добро пожаловать домой!',
    };
    final ruGirl = {
      ...ru,
      BirthSceneCueId.firstCry: 'Первый плач — она зовёт вас.',
      BirthSceneCueId.finale: 'Она успокоилась. Здравствуй, малышка.',
      BirthSceneCueId.home: 'Месяц несёт малышку домой, в колыбельку…',
    };
    const en = {
      BirthSceneCueId.moon: 'Night. The moon rocks gently, like a cradle…',
      BirthSceneCueId.starFall:
          'Little stars gather round — and one falls right into the moon!',
      BirthSceneCueId.firstBreath: 'The first breath…',
      BirthSceneCueId.awakening:
          'The little one opens their eyes and looks around.',
      BirthSceneCueId.firstCry: 'The first cry — calling out for you.',
      BirthSceneCueId.finale: 'Calm at last. Hello, little one.',
      BirthSceneCueId.home:
          'The moon carries the little one home, to a cosy cradle…',
      BirthSceneCueId.welcome: 'Welcome home!',
    };
    const zh = {
      BirthSceneCueId.moon: '夜深了，月亮像摇篮一样轻轻摇晃……',
      BirthSceneCueId.starFall: '小星星围拢过来——有一颗落进了月亮里！',
      BirthSceneCueId.firstBreath: '第一次呼吸……',
      BirthSceneCueId.awakening: '小家伙睁开眼睛，四处张望。',
      BirthSceneCueId.firstCry: '第一声啼哭——他在呼唤你。',
      BirthSceneCueId.finale: '他安静下来了。你好呀，小家伙。',
      BirthSceneCueId.home: '月亮把小家伙送回家，送进小摇篮……',
      BirthSceneCueId.welcome: '欢迎回家！',
    };
    final zhGirl = {
      ...zh,
      BirthSceneCueId.firstCry: '第一声啼哭——她在呼唤你。',
      BirthSceneCueId.finale: '她安静下来了。你好呀，小家伙。',
    };
    final cases = {
      ('ru', false): ru,
      ('ru', true): ruGirl,
      ('en', false): en,
      ('en', true): en,
      ('zh', false): zh,
      ('zh', true): zhGirl,
    };

    for (final MapEntry(key: (lang, girl), value: texts) in cases.entries) {
      test('$lang, ${girl ? 'девочка' : 'мальчик'}: все такты', () {
        final l10n = lookupAppLocalizations(Locale(lang));
        for (final cue in script.cues) {
          expect(
            birthCueText(l10n, cue.id, girl: girl),
            texts[cue.id],
            reason: '${cue.id.name}, ${cue.start.inMilliseconds} мс',
          );
        }
      });
    }

    test('у каждого такта текст на всех трёх языках, без пустых', () {
      for (final lang in ['ru', 'en', 'zh']) {
        final l10n = lookupAppLocalizations(Locale(lang));
        for (final id in BirthSceneCueId.values) {
          for (final girl in [false, true]) {
            expect(birthCueText(l10n, id, girl: girl).trim(), isNotEmpty);
          }
        }
      }
    });
  });

  group('Экран ролика', () {
    testWidgets(
      'нет файла — заглушка; субтитры по тактам; «Пропустить» с 5 с',
      (tester) async {
        var ended = 0;
        final clock = await _start(
          tester,
          BirthMovie(asset: birthMovies[BearSkin.boy], onEnded: () => ended++),
        );

        // Готовых роликов в сборке нет — честная заглушка, без падения.
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('birth-movie-stub')), findsOneWidget);
        expect(find.text('Видео рождения'), findsOneWidget);
        expect(find.byType(VideoPlayer), findsNothing);

        await clock.to(2);
        expect(
          find.text('Ночь. Месяц качается, как колыбелька…'),
          findsOneWidget,
        );
        expect(find.text('Пропустить'), findsNothing);

        await clock.to(4.7);
        expect(
          find.text('Звёздочки собираются вокруг — одна падает прямо в месяц!'),
          findsOneWidget,
        );
        // До 5-й секунды кнопки нет и «Назад» не уводит.
        expect(find.text('Пропустить'), findsNothing);
        expect(find.byKey(const ValueKey('birth-movie-skip')), findsNothing);

        await clock.to(5.4);
        expect(find.text('Пропустить'), findsOneWidget);

        await clock.to(12.5);
        expect(find.text('Первый вдох…'), findsOneWidget);
        await clock.to(15.5);
        expect(
          find.text('Малыш открывает глаза и осматривается.'),
          findsOneWidget,
        );
        await clock.to(19);
        expect(find.text('Первый плач — он зовёт вас.'), findsOneWidget);
        await clock.to(22.3);
        expect(find.text('Он успокоился. Здравствуй, малыш.'), findsOneWidget);
        await clock.to(25.5);
        expect(
          find.text('Месяц несёт малыша домой, в колыбельку…'),
          findsOneWidget,
        );
        await clock.to(28);
        expect(find.text('Добро пожаловать домой!'), findsOneWidget);
        expect(ended, 0);
        expect(_gold(tester), 0);

        // Конец: экран заливает золото, затем ролик сообщает, что кончился.
        await clock.to(28.75);
        expect(_gold(tester), closeTo(0.5, 0.15));
        await clock.to(29.6);
        expect(_gold(tester), 1);
        expect(ended, 1);
        expect(find.text('Пропустить'), findsNothing);
      },
    );

    testWidgets('девочка по-китайски: 她 по героине', (tester) async {
      final clock = await _start(
        tester,
        BirthMovie(
          asset: birthMovies[BearSkin.girl],
          girl: true,
          onEnded: () {},
        ),
        lang: 'zh',
      );
      await clock.to(19);
      expect(find.text('第一声啼哭——她在呼唤你。'), findsOneWidget);
      await clock.to(22.3);
      expect(find.text('她安静下来了。你好呀，小家伙。'), findsOneWidget);
      await clock.to(28.2);
      expect(find.text('欢迎回家！'), findsOneWidget);
      await clock.to(30);
    });

    testWidgets('«Пропустить»: золото за 0,3 с, конец ролика — один раз', (
      tester,
    ) async {
      var ended = 0;
      final clock = await _start(
        tester,
        BirthMovie(asset: null, onEnded: () => ended++),
        lang: 'en',
      );
      await clock.to(6);
      expect(find.text('Skip'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pump();
      // Субтитр и кнопка уходят сразу, золото набирается.
      await tester.pump(const Duration(milliseconds: 150));
      expect(_gold(tester), closeTo(0.5, 0.2));
      expect(ended, 0);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(_gold(tester), 1);
      expect(ended, 1);
      expect(find.text('Skip'), findsNothing);
      // Конец сообщается один раз.
      await tester.pump(const Duration(seconds: 1));
      expect(ended, 1);
    });

    testWidgets('«Уменьшить движение»: после «Пропустить» без вспышки', (
      tester,
    ) async {
      var ended = 0;
      final clock = await _start(
        tester,
        BirthMovie(asset: null, onEnded: () => ended++),
        still: true,
      );
      await clock.to(6);
      await tester.tap(find.text('Пропустить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(_gold(tester), lessThan(0.3));
      await tester.pump(const Duration(milliseconds: 400));
      expect(ended, 0, reason: 'золото набирается дольше 0,5 с');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(ended, 1);
    });

    testWidgets('файла нет по указанному пути — заглушка, без падения', (
      tester,
    ) async {
      await _start(
        tester,
        BirthMovie(asset: 'assets/video/nope.mp4', onEnded: () {}),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('birth-movie-stub')), findsOneWidget);
    });

    testWidgets('файл есть, а плеер не открыл его — та же заглушка', (
      tester,
    ) async {
      // В тестах у плеера нет платформы: initialize() падает, как упал бы
      // битый файл на телефоне.
      final clock = await _start(
        tester,
        BirthMovie(
          asset: birthMovies[BearSkin.boy],
          hasAsset: (_) async => true,
          onEnded: () {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('birth-movie-stub')), findsOneWidget);
      await clock.to(2);
      expect(
        find.text('Ночь. Месяц качается, как колыбелька…'),
        findsOneWidget,
      );
    });

    testWidgets('ролик есть: на весь экран, субтитры — по позиции плеера', (
      tester,
    ) async {
      var ended = 0;
      final video = _FakeVideo();
      await tester.pumpWidget(
        _app(
          BirthMovie(
            asset: birthMovies[BearSkin.girl],
            girl: true,
            hasAsset: (_) async => true,
            openVideo: (_) => video,
            onEnded: () => ended++,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(find.byKey(const ValueKey('birth-movie-stub')), findsNothing);
      expect(video.value.isPlaying, isTrue);
      expect(video.value.volume, 0, reason: 'без звука');
      // Кадр 9:16 вписан с обрезкой краёв.
      final fit = tester.widget<FittedBox>(
        find.ancestor(
          of: find.byType(VideoPlayer),
          matching: find.byType(FittedBox),
        ),
      );
      expect(fit.fit, BoxFit.cover);

      Future<void> seek(double s) async {
        video.value = video.value.copyWith(
          position: Duration(milliseconds: (s * 1000).round()),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await seek(4.5);
      expect(find.text('Пропустить'), findsNothing);
      await seek(5);
      expect(find.text('Пропустить'), findsOneWidget);
      await seek(19);
      expect(find.text('Первый плач — она зовёт вас.'), findsOneWidget);
      await seek(25);
      expect(
        find.text('Месяц несёт малышку домой, в колыбельку…'),
        findsOneWidget,
      );
      expect(_gold(tester), 0, reason: 'золото — в самом ролике');

      // Ролик доиграл: приложение держит то же золото и сообщает о конце.
      video.value = video.value.copyWith(
        position: const Duration(seconds: 29),
        isPlaying: false,
        isCompleted: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(_gold(tester), 1);
      expect(ended, 1);
    });
  });
}

/// Часы теста: секунды от старта ролика. Двигаются шагами по 100 мс —
/// так успевают и такты, и растворение субтитров.
class _Clock {
  _Clock(this.tester);

  final WidgetTester tester;
  double now = 0;

  Future<void> to(double seconds) async {
    while (now < seconds - 1e-9) {
      final step = (seconds - now).clamp(0.0, 0.1);
      await tester.pump(Duration(microseconds: (step * 1e6).round()));
      now += step;
    }
  }
}

Future<_Clock> _start(
  WidgetTester tester,
  Widget movie, {
  String lang = 'ru',
  bool still = false,
}) async {
  await tester.pumpWidget(_app(movie, lang: lang, still: still));
  // Список файлов сборки читается асинхронно; первый кадр часов
  // заглушки — нулевая секунда.
  await tester.pump();
  await tester.pump();
  await tester.pump();
  return _Clock(tester);
}

Widget _app(Widget child, {String lang = 'ru', bool still = false}) =>
    MaterialApp(
      locale: Locale(lang),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child,
        ),
      ),
    );

/// Насколько экран ролика залит золотом.
double _gold(WidgetTester tester) {
  final gold = find.byKey(const ValueKey('birth-movie-gold'));
  if (gold.evaluate().isEmpty) return 0;
  return tester.widget<ColoredBox>(gold).color.a;
}

/// Ролик без платформы: позицию двигает тест.
class _FakeVideo extends VideoPlayerController {
  _FakeVideo() : super.asset('assets/video/birth_joy.mp4');

  @override
  Future<void> initialize() async {
    value = value.copyWith(
      isInitialized: true,
      duration: const Duration(seconds: 29),
      size: const Size(720, 1280),
    );
  }

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> setVolume(double volume) async =>
      value = value.copyWith(volume: volume);
}
