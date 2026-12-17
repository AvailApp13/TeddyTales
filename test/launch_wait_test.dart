import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/game/launch_wait.dart';
import 'package:teddy_tales/game/referral_info.dart';

/// Окна запуска не ждут сервер дольше 3 с (проверка 06.12 по U-12): иначе
/// зависший `my_referral` держал ряд колец раскрытым, мишку молчащим, а
/// «Сегодня» закрытым — без единого окна на экране.
void main() {
  const info = ReferralInfo(
    code: 'ZP65BM',
    invited: 0,
    coins: 100,
    link: 'https://example.com/',
    canRedeem: true,
    earned: 0,
    milestones: [],
  );

  group('withinLaunchWait', () {
    test('сервер молчит — через 3 с null, запуск идёт дальше', () {
      fakeAsync((async) {
        final hung = Completer<ReferralInfo?>();
        ReferralInfo? got = info;
        var finished = false;
        withinLaunchWait(hung.future).then((value) {
          got = value;
          finished = true;
        });
        async.elapse(const Duration(milliseconds: 2900));
        expect(finished, isFalse);
        async.elapse(const Duration(milliseconds: 200));
        expect(finished, isTrue);
        expect(got, isNull);
      });
    });

    test('ответ без «?» в типе (redeemReferral) — не падает', () {
      fakeAsync((async) {
        final hung = Completer<RedeemResult>();
        Object? error;
        var finished = false;
        withinLaunchWait(hung.future).then((value) {
          expect(value, isNull);
          finished = true;
        }, onError: (Object e) => error = e);
        async.elapse(launchNetWait);
        async.flushMicrotasks();
        expect(error, isNull);
        expect(finished, isTrue);
      });
    });

    test('успел — ответ как есть', () {
      fakeAsync((async) {
        final quick = Completer<RedeemResult>();
        RedeemResult? got;
        withinLaunchWait(quick.future).then((value) => got = value);
        async.elapse(const Duration(seconds: 1));
        quick.complete(RedeemResult.ok);
        async.flushMicrotasks();
        expect(got, RedeemResult.ok);
      });
    });
  });

  group('LaunchReferral', () {
    test('запрос уходит заранее — окну ждать не нужно', () {
      fakeAsync((async) {
        var calls = 0;
        final referral = LaunchReferral(() async {
          calls++;
          await Future<void>.delayed(const Duration(seconds: 2));
          return info;
        })..start();
        // Пока идут рождение и имя — 5 с.
        async.elapse(const Duration(seconds: 5));
        ReferralInfo? got;
        referral.info.then((value) => got = value);
        async.flushMicrotasks();
        expect(got, same(info));
        expect(calls, 1);
      });
    });

    test('ответ пришёл позже старта, но в пределах 3 с от окна', () {
      fakeAsync((async) {
        final referral = LaunchReferral(() async {
          await Future<void>.delayed(const Duration(seconds: 4));
          return info;
        })..start();
        async.elapse(const Duration(seconds: 2));
        ReferralInfo? got;
        referral.info.then((value) => got = value);
        async.elapse(const Duration(seconds: 2));
        expect(got, same(info));
      });
    });

    test('сервер завис — окно ждёт 3 с, второе не ждёт совсем', () {
      fakeAsync((async) {
        final hung = Completer<ReferralInfo?>();
        var calls = 0;
        final referral = LaunchReferral(() {
          calls++;
          return hung.future;
        })..start();

        var first = false;
        ReferralInfo? got = info;
        referral.info.then((value) {
          got = value;
          first = true;
        });
        async.elapse(const Duration(milliseconds: 2900));
        expect(first, isFalse);
        async.elapse(const Duration(milliseconds: 200));
        expect(first, isTrue);
        expect(got, isNull);

        // Код по ссылке после этого — сразу, без новых 3 с.
        var second = false;
        referral.info.then((_) => second = true);
        async.flushMicrotasks();
        expect(second, isTrue);
        expect(calls, 1);
      });
    });

    test('ошибка запроса — null, без исключения', () {
      fakeAsync((async) {
        final referral = LaunchReferral(
          () => Future<ReferralInfo?>.error(StateError('нет сети')),
        );
        Object? error;
        var got = false;
        referral.info.then((value) {
          expect(value, isNull);
          got = true;
        }, onError: (Object e) => error = e);
        async.flushMicrotasks();
        expect(error, isNull);
        expect(got, isTrue);
      });
    });
  });
}
