import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/screens/loading_screen.dart';

/// Экран загрузки (КП 1.1): первым кадром — сцена и «Загружаем мишку…».
void main() {
  testWidgets('сцена с мишками, колесо и подпись', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ru')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const LoadingApp());
    await tester.pump();

    expect(find.byKey(const ValueKey('loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Загружаем мишку…'), findsOneWidget);
    expect(
      find.text('Плюшевый малыш, который растёт вместе с тобой'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/ui/signin_scene.jpg',
      ),
      findsOneWidget,
    );
  });

  testWidgets('язык телефона: по-английски', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const LoadingApp());
    await tester.pump();

    expect(find.text('Loading your bear…'), findsOneWidget);
  });
}
