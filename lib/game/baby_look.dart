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
/// «важно поставить стадии рождения»). Девочке малыша нет — её образцов
/// ещё нет (⚠ ждёт набора девочки): у неё всегда прежний вид.
BabyLook babyLook({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
  bool byStage = kBabyByStage,
}) {
  if (hero == BearSkin.girl) return BabyLook.child;
  final stage = picked ?? (byStage ? server : null);
  return switch (stage) {
    BearStage.newborn => BabyLook.newborn,
    BearStage.crawling => BabyLook.sitting,
    _ => BabyLook.child,
  };
}

/// Стадия для кнопок кухни и ванной (бутылочка и подгузник —
/// новорождённому): проверочная плитка, если выбрана, иначе стадия
/// сервера. У девочки плитка ничего не меняет.
///
/// Девочка на экране всегда «ребёнок» (её малыша ещё нет, ⚠ ждёт её
/// образцов), и кнопки у неё тоже «ребёнка» (заказчик 06.12, U-02): на
/// стадиях 1–2 — готовые блюда, «Приготовить» и обычное купание, а не
/// бутылочка и подгузник. Поэтому её стадия кнопок — не младше
/// [kGirlButtonStage]. Сервер принимает еду и купание на любой стадии
/// (`feed_dish`, `complete_recipe`, `record_care` — проверено 06.12), а
/// задания дня у неё на стадиях 1–2 — тоже «ребёнка» (миграция 0039).
BearStage buttonStage({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
}) => hero == BearSkin.girl
    ? (server.riveValue < kGirlButtonStage.riveValue
          ? kGirlButtonStage
          : server)
    : (picked ?? server);

/// С какой стадии кнопки «ребёнка» у девочки — она получает их и раньше,
/// пока у неё нет своего малыша (U-02). Когда малыш девочки появится,
/// [buttonStage] у неё станет как у мальчика.
const BearStage kGirlButtonStage = BearStage.firstSteps;

/// Кнопка ванной.
enum BathButton {
  /// «Искупаться» — купание «ребёнка» или малыша стадии 2 ([washReply]).
  wash,

  /// «Подгузник» — смена подгузника новорождённому.
  diaper,
}

/// Кнопки ванной у стадии кнопок [stage] ([buttonStage]). Заказчик 06.12:
/// у новорождённого только «Подгузник» — «Искупаться» у него лишь
/// отказывала, купания на стадии 1 по ТЗ 5 нет (U-48); «В туалет» спрятана
/// у всех — туалета в ТЗ нет (U-26). Остальным — «Искупаться».
List<BathButton> bathButtons(BearStage stage) => stage == BearStage.newborn
    ? const [BathButton.diaper]
    : const [BathButton.wash];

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

/// Какую стадию мальчика показывает плитка стадии ленты эмоций: выбранную
/// плиткой [picked], иначе стадию сервера [server]. «Ребёнок» стадий 1–2
/// (малыш по стадии выключен, [byStage]) — как «Первые шаги»: того же
/// роста ([grownBearScale]).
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

/// Текст уведомления у девочки: её малыша пока нет.
const String kGirlBabyToast = 'Малыш девочки — после её образцов';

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
