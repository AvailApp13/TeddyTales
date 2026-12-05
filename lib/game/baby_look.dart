import '../bear/bear_rig_spec.dart';
import 'test_stubs.dart';

/// Кого показывать на экране: «ребёнка» (риг целиком, как было) или малыша
/// стадий 1–2 (заказчик 01.12: «бутылка с малышом тоже нужна… создавать…
/// анимировать»; ТЗ: новорождённый лежит, голова крупная, глаза чаще
/// закрыты; малыш сидит и ползает). Подробно — `docs/baby-stage.md`.
enum BabyLook {
  /// «Ребёнок» — Rive-мишка целиком, как до малыша.
  child,

  /// Новорождённый (стадия 1): лежит на спине головой влево.
  lying,

  /// Малыш (стадия 2): сидит на полу анфас.
  sitting;

  bool get isBaby => this != child;
}

/// Вид по стадии. [picked] — проверочная плитка ленты эмоций
/// ([BearFaceCue.stage]); без неё стадия сервера [server] показывает
/// малыша, только когда включён [byStage] (`kBabyByStage`, ⚠ ждёт «да»
/// заказчика или Ирины). Девочке малыша нет — её образцов ещё нет
/// (⚠ ждёт набора девочки): у неё всегда прежний вид.
BabyLook babyLook({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
  bool byStage = kBabyByStage,
}) {
  if (hero == BearSkin.girl) return BabyLook.child;
  final stage = picked ?? (byStage ? server : null);
  return switch (stage) {
    BearStage.newborn => BabyLook.lying,
    BearStage.crawling => BabyLook.sitting,
    _ => BabyLook.child,
  };
}

/// Стадия для кнопок кухни и ванной (бутылочка и подгузник —
/// новорождённому): проверочная плитка, если выбрана, иначе стадия
/// сервера. У девочки плитка ничего не меняет.
BearStage buttonStage({
  required BearSkin hero,
  required BearStage server,
  BearStage? picked,
}) => hero == BearSkin.girl ? server : (picked ?? server);

/// Следующая стадия плитки по кругу «Ребёнок → Новорождённый → Малыш»:
/// от того, что сейчас на экране. «Ребёнок» хранится как
/// [BearStage.growing].
BearStage nextPickedStage(BabyLook shown) => switch (shown) {
  BabyLook.child => BearStage.newborn,
  BabyLook.lying => BearStage.crawling,
  BabyLook.sitting => BearStage.growing,
};

/// Подпись плитки: кто сейчас на экране.
String babyLookTitle(BabyLook look) => switch (look) {
  BabyLook.child => 'Ребёнок',
  BabyLook.lying => 'Новорождённый',
  BabyLook.sitting => 'Малыш',
};

/// Текст уведомления у девочки: её малыша пока нет.
const String kGirlBabyToast = 'Малыш девочки — после её образцов';

/// ⚠ Проверочная подсказка (снять вместе с лентой эмоций и `kBabyByStage`):
/// «Бутылочку» нажали, а на экране «ребёнок» — малыш по стадии ещё не
/// включён. Как и вся лента, только по-русски: отсылает к её плитке.
const String kBottleHintToast =
    'Бутылочка — у малыша: плитка «Новорождённый» в ленте эмоций';

/// ⚠ Проверочная подсказка (снять вместе с лентой эмоций и `kBabyByStage`):
/// «Подгузник» нажали, а на экране «ребёнок» — малыш по стадии ещё не
/// включён. Только по-русски, как [kBottleHintToast].
const String kDiaperHintToast =
    'Подгузник — у малыша: плитка «Новорождённый» в ленте эмоций';

/// ⚠ Проверочная заглушка (снять вместе с лентой эмоций; условие для
/// `kBabyByStage`): «Искупаться» нажали, а на экране малыш стадии 2 — его
/// купание ещё не сделано. Только по-русски, как вся лента.
const String kBabyWashSoonToast =
    'Купание малыша — скоро: пока купается «Ребёнок»';
