import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddytales_admin/main.dart';
import 'package:teddytales_admin/screens/errors.dart';
import 'package:teddytales_admin/screens/goods.dart';
import 'package:teddytales_admin/screens/home.dart';
import 'package:teddytales_admin/screens/player_card.dart';
import 'package:teddytales_admin/theme.dart';

import 'sample_data.dart';

/// Снимок экрана для себя (не заказчику): `SHOTS=<папка> flutter test`.
final _shots = Platform.environment['SHOTS'];

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File(f);
      if (file.existsSync()) {
        loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
        any = true;
      }
    }
    if (any) await loader.load();
  }

  await load('Inter', [
    '/usr/share/fonts/opentype/inter/Inter-Regular.otf',
    '/usr/share/fonts/opentype/inter/Inter-SemiBold.otf',
    '/usr/share/fonts/opentype/inter/Inter-Bold.otf',
  ]);
  await load('CJK', ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc']);
  await load('Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
}

Widget _app(FakeData data, Widget home) => AdminApp(
  data: data,
  catalog: sampleCatalog(),
  home: home,
  theme: _shots == null ? null : adminTheme(fontFamily: 'Inter', fallback: const ['CJK', 'Emoji']),
);

Future<void> _pump(WidgetTester tester, Widget w) async {
  tester.view.physicalSize = const Size(402 * 2, 874 * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(w);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = _shots;
  if (dir == null) return;
  await tester.runAsync(() async {
    for (final el in find.byType(Image).evaluate()) {
      await precacheImage((el.widget as Image).image, el);
    }
  });
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot')));
  final bytes = await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  File('$dir/$name.png').writeAsBytesSync(bytes!);
}

Widget _wrap(Widget child) => RepaintBoundary(key: const Key('shot'), child: child);

void main() {
  setUpAll(() async {
    if (_shots != null) await _loadFonts();
  });

  testWidgets('игроки: плитки, фильтры, карточки как в макете', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const HomeScreen(initialTab: 1, pollBadge: false))));
    expect(find.text('Игроки'), findsWidgets);
    expect(find.text('+3'), findsOneWidget);
    expect(find.text('740'), findsOneWidget);
    expect(find.text('Все · 740'), findsOneWidget);
    expect(find.text('糖糖'), findsOneWidget);
    expect(find.text('Тедди'), findsOneWidget);
    expect(find.text('● в игре'), findsNWidgets(2));
    expect(find.text('🛍 2 покупки'), findsOneWidget);
    expect(find.textContaining('гость'), findsOneWidget);
    await _shot(tester, 'players');
  });

  testWidgets('карточка игрока: мишка, покупки, устройство, активность', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(PlayerCardScreen('fb928ad8', now: now))));
    expect(find.text('Тедди'), findsWidgets);
    expect(find.text('● в игре сейчас'), findsOneWidget);
    expect(find.text('Первые шаги'), findsOneWidget);
    expect(find.text('Зайчик'), findsOneWidget);
    expect(find.text('Обои «Облака и радуги»'), findsOneWidget);
    expect(find.text('Коврик'), findsNothing);
    await _shot(tester, 'card_top');
    await tester.drag(find.byType(ListView).first, const Offset(0, -700));
    await tester.pump();
    expect(find.text('iPhone 15 Pro · iOS 18.2'), findsOneWidget);
    expect(find.text('TeddyTales 1.0.0 (42)'), findsOneWidget);
    expect(find.text('можно'), findsOneWidget);
    await _shot(tester, 'card_bottom');
  });

  testWidgets('дашборд: плитки, мишки, страны', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const HomeScreen(initialTab: 0, pollBadge: false))));
    expect(find.text('46%'), findsOneWidget);
    expect(find.text('🕘 Пекин · UTC+8 ▾'), findsOneWidget);
    expect(find.textContaining('Китай'), findsOneWidget);
    expect(find.textContaining('не определена'), findsOneWidget);
    await _shot(tester, 'dashboard');
  });

  testWidgets('ошибки: новые, статусы, подробности и отметка', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(Scaffold(body: ErrorsScreen(active: true, now: now)))));
    expect(find.text('Мишка не загрузился'), findsOneWidget);
    expect(find.text('новая'), findsOneWidget);
    expect(find.text('в работе'), findsOneWidget);
    expect(find.text('исправлено в 1.0.1'), findsOneWidget);
    await _shot(tester, 'errors');
    await tester.tap(find.text('Мишка не загрузился'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В работе'));
    await tester.pump();
    expect(data.statuses['a1'], 'work');
    // Таймер опроса — остановить вместе с экраном.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('товары: цена с 4 не сохраняется, без 4 — сохраняется', (tester) async {
    final data = FakeData();
    await _pump(tester, _app(data, _wrap(const Scaffold(body: GoodsScreen()))));
    await tester.pump();
    expect(find.text('Обои «Облака и радуги»'), findsOneWidget);
    expect(find.text('купили 34'), findsOneWidget);
    expect(find.text('скрыта'), findsOneWidget);
    await _shot(tester, 'goods');
    await tester.tap(find.text('60 🪙 ✎').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '140');
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(find.textContaining('Без цифры 4'), findsOneWidget);
    expect(data.writes, isEmpty);
    await tester.enterText(find.byType(TextField).last, '130');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    final prices = data.writes['item_prices'] as Map;
    expect(prices.values, contains(130));
    expect(prices['wall_clouds'], 60, reason: 'остальные цены остаются');
  });
}
