import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rive/rive.dart' show File, Artboard, RiveFileWidget;
import 'package:teddy_tales/bear/bear_file_cache.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';

/// Один разобранный файл рига на героя для всех комнат (ТЗ аниматора 4.11):
/// файл грузится один раз, сцены берут тот же объект, при смене комнаты
/// (AnimatedSwitcher держит обе сцены 300 мс) копия в памяти одна.
class _Rig {
  _Rig(this.asset);

  final String asset;
  int freed = 0;
}

class _FakeFile extends Fake implements File {
  int disposed = 0;

  @override
  Artboard? artboard(String name, {bool frameOrigin = true}) => null;

  @override
  Artboard? defaultArtboard({bool frameOrigin = true}) => null;

  @override
  void dispose() => disposed++;
}

const _boy = 'assets/rive/bear_boy_v3.riv';
const _girl = 'assets/rive/bear_girl_v2.riv';

void main() {
  group('RiveFileCache', () {
    late List<String> loads;
    late List<_Rig> made;
    late RiveFileCache<_Rig> cache;

    setUp(() {
      loads = [];
      made = [];
      cache = RiveFileCache<_Rig>(
        load: (asset) async {
          loads.add(asset);
          final rig = _Rig(asset);
          made.add(rig);
          return rig;
        },
        free: (rig) => rig.freed++,
      );
    });

    test('один герой — одна загрузка, тот же файл всем сценам', () async {
      final nursery = cache.acquire(_boy);
      final kitchen = cache.acquire(_boy); // ещё грузится
      final a = await nursery.file;
      final b = await kitchen.file;
      final bedroom = cache.acquire(_boy); // уже загружен
      final c = await bedroom.file;
      expect(loads, [_boy]);
      expect(identical(a, b) && identical(b, c), isTrue);
      expect(cache.loads, 1);
    });

    test('смена комнаты: файл переживает обе сцены и паузу между ними', () async {
      final nursery = cache.acquire(_boy);
      final rig = await nursery.file;
      final kitchen = cache.acquire(_boy); // новая сцена, старая ещё видна
      nursery.release(); // старая ушла через 300 мс
      expect(rig!.freed, 0);
      expect(cache.holds(_boy), isTrue);
      kitchen.release(); // между комнатами сцен нет совсем
      expect(rig.freed, 0, reason: 'последний герой остаётся загруженным');
      final bath = cache.acquire(_boy);
      expect(identical(await bath.file, rig), isTrue);
      expect(loads, [_boy]);
    });

    test('смена героя освобождает файл прежнего', () async {
      final boy = cache.acquire(_boy);
      final boyRig = await boy.file;
      final girl = cache.acquire(_girl); // мальчик ещё на экране
      await girl.file;
      expect(boyRig!.freed, 0);
      boy.release(); // мальчик ушёл, герой уже девочка
      expect(boyRig.freed, 1);
      expect(cache.holds(_boy), isFalse);
      girl.release();
      expect(made.last.freed, 0);
      // мальчика снова попросили — грузится заново, девочка освобождается
      final again = cache.acquire(_boy);
      await again.file;
      expect(loads, [_boy, _girl, _boy]);
      expect(made[1].freed, 1);
    });

    test('повторное release ничего не делает', () async {
      final a = cache.acquire(_boy);
      final b = cache.acquire(_boy);
      await a.file;
      cache.acquire(_girl);
      a.release();
      a.release();
      expect(made.first.freed, 0, reason: 'сцена b ещё держит файл');
      b.release();
      expect(made.first.freed, 1);
    });

    test('отпустили, пока грузился, — файл освобождается по приходу', () async {
      final done = Completer<_Rig?>();
      final slow = RiveFileCache<_Rig>(
        load: (_) => done.future,
        free: (rig) => rig.freed++,
      );
      final boy = slow.acquire(_boy);
      slow.acquire(_girl); // герой сменился до загрузки
      boy.release();
      final rig = _Rig(_boy);
      done.complete(rig);
      expect(await boy.file, isNull);
      expect(rig.freed, 1);
    });

    test('не загрузился — следующий запрос пробует снова', () async {
      var fail = true;
      final flaky = RiveFileCache<_Rig>(
        load: (asset) async {
          loads.add(asset);
          return fail ? null : _Rig(asset);
        },
        free: (rig) => rig.freed++,
      );
      final first = flaky.acquire(_boy);
      expect(await first.file, isNull);
      first.release();
      fail = false;
      final second = flaky.acquire(_boy);
      expect(await second.file, isNotNull);
      expect(loads, [_boy, _boy]);
    });
  });

  group('RiveBearTrial берёт файл у общего кэша', () {
    late List<String> loads;
    late List<_FakeFile> files;
    late RiveFileCache<File> saved;

    setUp(() {
      loads = [];
      files = [];
      saved = bearFiles;
      bearFiles = RiveFileCache<File>(
        load: (asset) async {
          loads.add(asset);
          final f = _FakeFile();
          files.add(f);
          return f;
        },
        free: (f) => f.dispose(),
      );
    });

    tearDown(() => bearFiles = saved);

    Widget room(String name, BearFaceCue cue) => MaterialApp(
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: SizedBox(
          key: ValueKey(name),
          width: 400,
          height: 400,
          child: RiveBearTrial(cue: cue),
        ),
      ),
    );

    Set<File> shown(WidgetTester tester) => tester
        .widgetList<RiveFileWidget>(find.byType(RiveFileWidget))
        .map((w) => w.file)
        .toSet();

    testWidgets('смена комнаты: обе сцены на одном файле, загрузка одна', (
      tester,
    ) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(room('nursery', cue));
      await tester.pump();
      expect(loads, [_boy]);
      expect(find.byType(RiveFileWidget), findsOneWidget);

      await tester.pumpWidget(room('kitchen', cue));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      // переход: на экране обе сцены, файл у них один и тот же
      expect(find.byType(RiveBearTrial), findsNWidgets(2));
      expect(find.byType(RiveFileWidget), findsNWidgets(2));
      expect(shown(tester), {files.single});
      expect(loads, [_boy]);

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(RiveBearTrial), findsOneWidget);
      expect(files.single.disposed, 0, reason: 'файл пережил смену комнаты');

      // ещё одна смена — снова без загрузки
      await tester.pumpWidget(room('bedroom', cue));
      await tester.pump(const Duration(milliseconds: 400));
      expect(loads, [_boy]);
      expect(shown(tester), {files.single});
    });

    testWidgets('смена героя: файл девочки грузится, мальчика освобождается', (
      tester,
    ) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(room('nursery', cue));
      await tester.pump();
      cue.hero.value = BearSkin.girl;
      await tester.pump(); // файл девочки пришёл
      await tester.pump(); // прежний отпущен после кадра
      expect(loads, [_boy, _girl]);
      expect(files.first.disposed, 1);
      expect(shown(tester), {files.last});

      // сцена ушла совсем — последний герой остаётся загруженным
      await tester.pumpWidget(const SizedBox());
      expect(files.last.disposed, 0);
      expect(bearFiles.holds(_girl), isTrue);
    });
  });
}
