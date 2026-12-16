import '../bear/bear_rig_spec.dart';
import 'room_camera.dart' show grownBearScale;
import 'test_stubs.dart';

/// Кого показывать на экране: «ребёнка» (риг целиком, как было) или малыша
/// стадий 1–2 (заказчик 01.12: «бутылка с малышом тоже нужна… создавать…
/// анимировать»; ТЗ: голова крупная, глаза у новорождённого чаще закрыты;
/// малыш сидит и ползает). Подробно — `docs/baby-stage.md`.
///
/// Заказчик 06.12 (окончательно): мишка не лежит на полу нигде —
/// новорождённый в игровой и ванной сидит анфас, как малыш стадии 2, из
/// готового (лист D, 01); лежачей позы больше нет. Кухня (за столом) и
/// спальня (колыбель) — как были.
enum BabyLook {
  /// «Ребёнок» — Rive-мишка целиком, как до малыша.
  child,

  /// Новорождённый (стадия 1): сидит на полу анфас, как малыш стадии 2;
  /// глаза чаще прикрыты (сонный покой); в спальне — колыбель; кнопки —
  /// «Бутылочка» и «Подгузник».
  newborn,

  /// Малыш (стадия 2): сидит на полу анфас.
  sitting;

  bool get isBaby => this != child;
}

/// Вид по стадии. [picked] — проверочная плитка ленты эмоций
/// ([BearFaceCue.stage]); без неё стадия сервера [server] показывает
/// малыша, когда включён [byStage] (`kBabyByStage`, включено 05.12:
/// «важно поставить стадии рождения»). У девочки — так же (заказчик 12.12:
/// «Вариант №1» — малышка девочки из листа ElevenLabs, как у мальчика);
/// [hero] решает только, чей малыш на экране (тело, голова рига).
BabyLook babyLook({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
  bool byStage = kBabyByStage,
}) {
  final stage = picked ?? (byStage ? server : null);
  return switch (stage) {
    BearStage.newborn => BabyLook.newborn,
    BearStage.crawling => BabyLook.sitting,
    _ => BabyLook.child,
  };
}

/// Стадия для кнопок кухни и ванной (бутылочка и подгузник —
/// новорождённому): проверочная плитка, если выбрана, иначе стадия
/// сервера. У девочки — так же, как у мальчика (заказчик 12.12): с её
/// малышкой у неё на стадии 1 «Бутылочка» и «Подгузник», на стадии 2 —
/// блюда, готовка и купание малыша. До 12.12 у девочки на стадиях 1–2
/// были кнопки «ребёнка» (06.12, U-02) — пока её малышки не было.
BearStage buttonStage({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
}) => picked ?? server;

/// Кнопка ванной.
enum BathButton {
  /// «Искупаться» — купание «ребёнка» или малыша стадии 2 ([washReply]).
  wash,

  /// «Подгузник» — смена подгузника новорождённому.
  diaper,

  /// «Горшок» — малышу стадии 2 (п. 26, заказчик 16.12; `BathPotty`).
  potty,
}

/// Кнопки ванной у стадии кнопок [stage] ([buttonStage]). Заказчик 06.12:
/// у новорождённого только «Подгузник» — «Искупаться» у него лишь
/// отказывала, купания на стадии 1 по ТЗ 5 нет (U-48); «В туалет» спрятана
/// у всех — туалета в ТЗ нет (U-26). Остальным — «Искупаться». Малышу
/// стадии 2 с 16.12 ещё «Горшок» (заказчик: горшок малышам, которые сидят;
/// «большой мишка» — позже; сверх ТЗ — решение заказчика).
List<BathButton> bathButtons(BearStage stage) => switch (stage) {
  BearStage.newborn => const [BathButton.diaper],
  BearStage.crawling => const [BathButton.wash, BathButton.potty],
  _ => const [BathButton.wash],
};

/// Что делает «Искупаться» в ванной.
enum WashReply {
  /// Купание (`BathScene`): гигиена, монеты ухода, задание дня. «Ребёнок»
  /// или — с 12.12 — малыш стадии 2 (`BathScene.babyLook`; заказчик:
  /// «Да, делай купание малыша»).
  bath,

  /// «Искупаем, когда подрастёт» на языке игрока (`bathWashSoon`): только
  /// новорождённый (решение 01.12 по ТЗ аниматора: `act_wash` — со стадии
  /// 2). Кнопки «Искупаться» у него нет с 06.12 (U-48) — это страховка.
  /// Гигиена не растёт. До 12.12 так отвечали и малышу стадии 2 (под
  /// плиткой — проверочное «Купание малыша — скоро»).
  notYet,
}

/// Ответ на «Искупаться». Стадия — та же, что у кнопок ([buttonStage]):
/// новорождённого не купают, все остальные купаются — малыш стадии 2 своей
/// сценой (с 12.12), «ребёнок» — прежней.
WashReply washReply({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
  bool byStage = kBabyByStage,
}) {
  if (buttonStage(hero: hero, server: server, picked: picked) ==
      BearStage.newborn) {
    return WashReply.notYet;
  }
  final look = babyLook(
    hero: hero,
    server: server,
    picked: picked,
    byStage: byStage,
  );
  // малыш здесь — только сидящий малыш стадии 2: новорождённый отсечён
  // выше по стадии кнопок
  return look == BabyLook.newborn ? WashReply.notYet : WashReply.bath;
}

/// Какую стадию показывает плитка стадии ленты эмоций (у мальчика и у
/// девочки одинаково): выбранную плиткой [picked], иначе стадию сервера
/// [server]. «Ребёнок» стадий 1–2 (малыш по стадии выключен, [byStage]) —
/// как «Первые шаги»: того же роста ([grownBearScale]).
BearStage tileStage({
  required BearStage server,
  BearStage? picked,
  bool byStage = kBabyByStage,
}) {
  final look = babyLook(
    hero: BearSkin.boy,
    server: server,
    picked: picked,
    byStage: byStage,
  );
  final stage = picked ?? server;
  if (look.isBaby) return stage;
  return stage.riveValue < BearStage.firstSteps.riveValue
      ? BearStage.firstSteps
      : stage;
}

/// Следующая стадия плитки по кругу «Новорождённый → Малыш → Первые шаги →
/// Подрастающий → Взрослый» (заказчик 08.12: мальчик растёт по стадиям —
/// плитка показывает все пять): от того, что сейчас на экране
/// ([tileStage]). На сервер не уходит.
BearStage nextPickedStage(BearStage shown) => shown.next ?? BearStage.newborn;

/// ⚠ Проверочная подсказка (снять вместе с лентой эмоций): «Бутылочку»
/// нажали, а на экране «ребёнок» — малыш по стадии выключен. С 05.12
/// `kBabyByStage` включён, и у мальчика сюда не попасть (кнопка — только у
/// новорождённого, а он всегда малыш); остаётся на случай, если флаг снова
/// выключат. Как и вся лента, только по-русски: отсылает к её плитке.
const String kBottleHintToast =
    'Бутылочка — у малыша: плитка «Новорождённый» в ленте эмоций';

/// ⚠ Проверочная подсказка (снять вместе с лентой эмоций): «Подгузник»
/// нажали, а на экране «ребёнок». С 05.12 у мальчика сюда не попасть —
/// как [kBottleHintToast]. Только по-русски.
const String kDiaperHintToast =
    'Подгузник — у малыша: плитка «Новорождённый» в ленте эмоций';
