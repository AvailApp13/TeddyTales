import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/widgets/pet_speech_bubble.dart';

/// Пузырь инициативы зовёт по характеру (КП 3.4, 7.4; план 12.12, п. 6).
/// До 12.12 частота из `BearInitiativePolicy.cooldownFor` нигде не
/// применялась: мишка звал один раз на повод и больше не повторял, а при
/// каждом входе в игровую — снова, у любого характера одинаково.
void main() {
  setUp(PetSpeechBubble.resetSession);

  const play = BearInitiative(BearAction.play, BearInitiativeReason.trait);
  const feed = BearInitiative(BearAction.feed, BearInitiativeReason.need);
  const policy = BearInitiativePolicy();

  Widget bubble(BearInitiative? initiative, {Duration? every}) => MaterialApp(
    home: Center(
      child: PetSpeechBubble(
        mood: BearMood.normal,
        initiative: initiative,
        initiativeEvery: every,
      ),
    ),
  );

  Set<String> shown(WidgetTester tester) => {
    for (final w in tester.widgetList<RichText>(find.byType(RichText)))
      w.text.toPlainText(),
  };

  bool says(WidgetTester tester, BearPhraseContext context) {
    final texts = shown(tester);
    return BearPhrases.forContext(
      context,
    ).any((p) => texts.any((t) => t.contains(p.ru)));
  }

  /// Облачко договорило и растаяло.
  Future<void> melt(WidgetTester tester) =>
      tester.pumpAndSettle(const Duration(seconds: 1));

  /// Поздоровался — и после приветствия первый раз позвал.
  Future<void> greetThenCall(
    WidgetTester tester,
    BearInitiative initiative,
    Duration every,
  ) async {
    await tester.pumpWidget(bubble(initiative, every: every));
    await melt(tester);
    await tester.pumpWidget(bubble(initiative, every: every));
  }

  testWidgets('активный зовёт снова через 3 минуты, не раньше', (tester) async {
    final every = policy.cooldownFor(BearTrait.active);
    expect(every, const Duration(minutes: 3));

    await greetThenCall(tester, play, every);
    expect(says(tester, BearPhraseContext.invitePlay), isTrue);
    await melt(tester);
    expect(says(tester, BearPhraseContext.invitePlay), isFalse);

    await tester.pump(const Duration(minutes: 2));
    expect(says(tester, BearPhraseContext.invitePlay), isFalse);

    await tester.pump(const Duration(minutes: 1));
    expect(says(tester, BearPhraseContext.invitePlay), isTrue);
    await melt(tester);
  });

  testWidgets('замкнутый просит о нужде раз в 20 минут', (tester) async {
    final every = policy.cooldownFor(BearTrait.reserved);
    expect(every, const Duration(minutes: 20));

    await greetThenCall(tester, feed, every);
    expect(says(tester, BearPhraseContext.hungry), isTrue);
    await melt(tester);

    // Через 3 минуты активный позвал бы снова — замкнутый молчит.
    await tester.pump(const Duration(minutes: 3));
    expect(says(tester, BearPhraseContext.hungry), isFalse);
    await tester.pump(const Duration(minutes: 16));
    expect(says(tester, BearPhraseContext.hungry), isFalse);

    await tester.pump(const Duration(minutes: 1));
    expect(says(tester, BearPhraseContext.hungry), isTrue);
    await melt(tester);
  });

  testWidgets('вернулись в игровую раньше срока — та же просьба не звучит', (
    tester,
  ) async {
    final every = policy.cooldownFor(BearTrait.calm);
    const sleep = BearInitiative(BearAction.sleep, BearInitiativeReason.trait);

    await greetThenCall(tester, sleep, every);
    expect(says(tester, BearPhraseContext.sleepy), isTrue);
    await melt(tester);

    // Ушли на кухню и вернулись через минуту: облачко новое.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpWidget(bubble(sleep, every: every));
    expect(says(tester, BearPhraseContext.sleepy), isFalse);

    // Срок спокойного — 8 минут от прошлого раза.
    await tester.pump(const Duration(minutes: 7));
    expect(says(tester, BearPhraseContext.sleepy), isTrue);
    await melt(tester);
  });

  testWidgets('новая просьба — сразу, не дожидаясь срока', (tester) async {
    final every = policy.cooldownFor(BearTrait.reserved);

    await greetThenCall(tester, play, every);
    expect(says(tester, BearPhraseContext.invitePlay), isTrue);
    await melt(tester);

    await tester.pump(const Duration(minutes: 1));
    await tester.pumpWidget(bubble(feed, every: every));
    expect(says(tester, BearPhraseContext.hungry), isTrue);
    await melt(tester);
  });

  testWidgets('повод прошёл — больше не зовёт', (tester) async {
    final every = policy.cooldownFor(BearTrait.active);

    await greetThenCall(tester, feed, every);
    expect(says(tester, BearPhraseContext.hungry), isTrue);
    await melt(tester);

    // Покормили: просить не о чем.
    await tester.pumpWidget(bubble(null, every: every));
    await melt(tester);
    await tester.pump(const Duration(minutes: 10));
    expect(says(tester, BearPhraseContext.hungry), isFalse);
  });

  testWidgets('без частоты (облачко сцены) — один раз на повод', (
    tester,
  ) async {
    await greetThenCall(tester, play, const Duration(minutes: 3));
    await tester.pumpWidget(bubble(play));
    await melt(tester);
    await tester.pump(const Duration(minutes: 30));
    expect(says(tester, BearPhraseContext.invitePlay), isFalse);
  });

  test('контроллер отдаёт частоту своего характера', () {
    final active = BearController(
      initialState: const BearState(trait: BearTrait.active),
    );
    final reserved = BearController(
      initialState: const BearState(trait: BearTrait.reserved),
    );
    addTearDown(active.dispose);
    addTearDown(reserved.dispose);

    expect(active.initiativeCooldown, const Duration(minutes: 3));
    expect(reserved.initiativeCooldown, const Duration(minutes: 20));
    expect(
      policy.cooldownFor(BearTrait.independent),
      greaterThan(policy.cooldownFor(BearTrait.active)),
    );
  });
}
