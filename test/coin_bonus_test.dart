import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/pet_snapshot.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/game/coin_bonus.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/l10n/coin_bonus_l10n.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/top_toast.dart';

/// Монеты-бонус называются игроку (тест 06.12, U-57: над тарелкой «−15», а
/// счёт рос — молча пришли «завтрак +5» и «задание дня +10»). Решение
/// заказчика: короткая плашка сверху — «Задание дня выполнено +10»,
/// «Завтрак вовремя +5».
void main() {
  /// Ответ сервера `daily_outlook` (миграция 0039): задания, неделя и бонусы
  /// «вовремя» этого дня.
  DailyInfo day({
    String date = '2026-12-06',
    Map<String, bool> tasks = const {},
    bool weekly = false,
    List<String> rhythm = const [],
  }) => DailyInfo.fromJson({
    'day': date,
    'gift': {
      'available': false,
      'next_day': 2,
      'claimed_day': 1,
      'rewards': [20, 20, 20, 20, 20, 20, 70],
    },
    'tasks': [
      for (final MapEntry(:key, :value) in tasks.entries)
        {
          'id': key,
          'target': 1,
          'progress': value ? 1 : 0,
          'done': value,
          'reward': key == 'cook' ? 15 : 10,
        },
    ],
    'weekly': {'days_done': 5, 'target': 5, 'reward': 50, 'claimed': weekly},
    'rhythm': [
      for (final w in rhythm) {'window': w, 'coins': 5},
    ],
  });

  group('что пришло между ответами', () {
    test('съел блюдо утром: задание дня и завтрак вовремя', () {
      final before = day(tasks: {'feed': false, 'pet': false});
      final after = day(
        tasks: {'feed': true, 'pet': false},
        rhythm: ['breakfast'],
      );
      expect(coinBonuses(before, after), const [
        CoinBonus(CoinBonusKind.task, 10),
        CoinBonus(CoinBonusKind.breakfast, 5),
      ]);
    });

    test('обед, ужин, сон и задание недели — каждый своей плашкой', () {
      final before = day(tasks: {'cook': false}, rhythm: ['breakfast']);
      final after = day(
        tasks: {'cook': true},
        weekly: true,
        rhythm: ['breakfast', 'lunch', 'dinner', 'bedtime'],
      );
      expect(coinBonuses(before, after), const [
        CoinBonus(CoinBonusKind.task, 15),
        CoinBonus(CoinBonusKind.week, 50),
        CoinBonus(CoinBonusKind.lunch, 5),
        CoinBonus(CoinBonusKind.dinner, 5),
        CoinBonus(CoinBonusKind.bedtime, 5),
      ]);
    });

    test('уже было — второй раз не называется', () {
      final both = day(tasks: {'feed': true}, rhythm: ['lunch']);
      expect(coinBonuses(both, both), isEmpty);
    });

    test('первый ответ после запуска — молча (бонус не от действия)', () {
      expect(
        coinBonuses(
          const DailyInfo(),
          day(tasks: {'feed': true}, rhythm: ['breakfast']),
        ),
        isEmpty,
      );
    });

    test('новый день — свои задания, сравнивать нечего', () {
      expect(
        coinBonuses(
          day(date: '2026-12-05', tasks: {'feed': false}),
          day(date: '2026-12-06', tasks: {'feed': true}, rhythm: ['lunch']),
        ),
        isEmpty,
      );
    });

    test('старый сервер без дня и бонусов — молча', () {
      final old = DailyInfo.fromJson({
        'gift': {
          'rewards': [20],
        },
        'tasks': [
          {'id': 'feed', 'target': 1, 'progress': 0, 'done': false},
        ],
      });
      expect(old.day, isNull);
      expect(old.rhythm, isEmpty);
      expect(coinBonuses(old, old), isEmpty);
    });
  });

  test('день и бонусы «вовремя» сохраняются в кеше телефона', () {
    final info = day(tasks: {'feed': true}, rhythm: ['breakfast', 'bedtime']);
    final back = DailyInfo.fromJson(info.toJson());
    expect(back.day, '2026-12-06');
    expect(back.rhythm.map((r) => (r.window, r.coins)), [
      ('breakfast', 5),
      ('bedtime', 5),
    ]);
  });

  test('игра копит бонусы, пока экран их не заберёт', () {
    final bear = BearController(
      initialState: BearState(
        stage: BearStage.growing,
        stats: const BearCareStats(),
      ),
    );
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 12, 1)),
    );
    addTearDown(() {
      game.dispose();
      bear.dispose();
    });
    game.setDaily(day(tasks: {'feed': false}));
    expect(game.takeBonuses(), isEmpty);
    game.setDaily(day(tasks: {'feed': true}, rhythm: ['dinner']));
    expect(game.takeBonuses(), const [
      CoinBonus(CoinBonusKind.task, 10),
      CoinBonus(CoinBonusKind.dinner, 5),
    ]);
    // забрали — больше не отдаёт
    expect(game.takeBonuses(), isEmpty);
  });

  group('плашки на трёх языках', () {
    for (final (locale, task, breakfast) in [
      ('ru', 'Задание дня выполнено +10', 'Завтрак вовремя +5'),
      ('en', 'Daily task done +10', 'Breakfast on time +5'),
      ('zh', '今日任务已完成 +10', '按时吃早餐 +5'),
    ]) {
      testWidgets(locale, (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox.expand();
              },
            ),
          ),
        );
        final l10n = AppLocalizations.of(ctx);
        expect(
          coinBonusText(l10n, const CoinBonus(CoinBonusKind.task, 10)),
          task,
        );
        expect(
          coinBonusText(l10n, const CoinBonus(CoinBonusKind.breakfast, 5)),
          breakfast,
        );
        for (final kind in CoinBonusKind.values) {
          expect(
            coinBonusText(l10n, CoinBonus(kind, 15)),
            endsWith('+15'),
            reason: '$kind',
          );
        }
        // сверху, плашкой — и уходит сама
        showTopToast(ctx, task, icon: Icons.monetization_on_rounded);
        await tester.pumpAndSettle();
        expect(find.text(task), findsOneWidget);
        expect(tester.getRect(find.text(task)).top, lessThan(120));
        await tester.pump(TopToasts.defaultDuration);
        await tester.pumpAndSettle();
        expect(find.text(task), findsNothing);
      });
    }
  });
}
