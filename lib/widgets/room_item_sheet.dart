import 'package:flutter/material.dart';

import '../game/game_state.dart';
import '../game/photo_frame.dart';
import '../game/room_slots.dart';
import '../game/shop_items.dart';
import '../l10n/catalog_l10n.dart';
import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import 'glass_panel.dart';
import 'item_picture.dart';
import 'photo_frame_crop.dart';
import 'purchase_confirm.dart';
import 'scene_label.dart';
import 'top_toast.dart';

/// Что можно сделать с местом в комнате.
///
/// Один лист на два случая — место занято и место свободно, — потому что
/// действие по сути одно: решить, что здесь стоит. Свободное место
/// предлагает поставить, занятое добавляет сверху «убрать».
///
/// Список — это и есть витрина: рядом со своими вещами лежат покупные, с
/// ценой. Человек пришёл обставить угол и видит, чем может его обставить.
/// Более честного места для продажи в игре нет.
///
/// [keepBottom] — точек снизу экрана, где лапа и проверочная лента эмоций:
/// окно встаёт выше них (заказчик 06.12, U-25: окно кресла с пятью
/// строками «Заменить на» ложилось на ленту и лапу).
Future<void> showSlotSheet({
  required BuildContext context,
  required GameState game,
  required RoomSlot slot,
  double keepBottom = 0,
}) {
  // Заказчик 26.09: окно из матового стекла посреди комнаты.
  return showGlassPanel<void>(
    context: context,
    center: const Offset(0.5, 0.6),
    width: 340,
    bottomReserve: keepBottom,
    builder: (context) => _SlotSheet(game: game, slot: slot),
  );
}

class _SlotSheet extends StatelessWidget {
  const _SlotSheet({required this.game, required this.slot});

  /// Высота списка «Заменить на» / «Поставить»: два ряда и половина
  /// третьего (ряд — 46, между рядами — 8).
  static const double listMaxHeight = 2 * (46 + 8) + 23;

  final GameState game;
  final RoomSlot slot;

  void _toast(BuildContext context, String message) =>
      showTopToast(context, message);

  void _clear(BuildContext context, String itemId) {
    final name = shopItemName(context.l10n, itemId);
    game.clearSlot(slot.id);
    Navigator.of(context).pop();
    _toast(context, context.l10n.roomItemRemoved(name));
  }

  Future<void> _put(BuildContext context, ShopItem item) async {
    final l10n = context.l10n;
    final name = shopItemName(l10n, item.id);
    final wasOwned = game.isOwned(item.id);

    // Не куплено — сначала окно «Купить?» (заказчик 24.09: каждая покупка
    // с подтверждением). Отказался или не хватило монет — место остаётся
    // как было: окно само сказало, сколько не хватает.
    if (!wasOwned) {
      final bought = await buyItemConfirmed(
        context: context,
        game: game,
        item: item,
        showToast: false,
      );
      if (!bought || !context.mounted) return;
    }

    game.placeInSlot(slot.id, item.id);
    Navigator.of(context).pop();
    _toast(
      context,
      wasOwned ? l10n.roomItemPlaced(name) : l10n.roomItemBought(name),
    );
  }

  /// Своё фото в рамку (п. 24, 16.12): окно вещи закрывается, дальше —
  /// камера или галерея и подгонка по сетке.
  void _photo(BuildContext context, PhotoFrameSource source) {
    final nav = Navigator.of(context);
    final toasts = topToasts(context);
    final l10n = context.l10n;
    nav.pop();
    pickPhotoForFrame(nav: nav, toasts: toasts, l10n: l10n, source: source);
  }

  void _photoReset(BuildContext context) {
    final toasts = topToasts(context);
    final l10n = context.l10n;
    Navigator.of(context).pop();
    PhotoFrame.clear();
    toasts.show(l10n.photoFrameResetDone);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final standing = game.itemInSlot(slot.id);
    final stage = game.bear.state.stage;
    // Рамка «мишка с сердцем» на стене — в неё можно поставить своё фото.
    final photoFrame =
        standing == PhotoFrame.itemId &&
        PhotoFrame.layerWindow.containsKey(slot.id);

    // Что сюда становится: вещи подходящих категорий, кроме той, что уже
    // стоит здесь, и кроме тех, что заняты другими местами. Вещь не может
    // стоять в двух местах сразу, и предлагать её второй раз — обман.
    final options =
        [
          for (final item in ItemCatalog.all)
            if (slot.takes(item) &&
                item.id != standing &&
                (game.slotOf(item.id) == null))
              item,
        ]..sort((a, b) {
          // Своё вперёд покупного: поставить то, что уже есть, бесплатно.
          final ownedA = game.isOwned(a.id);
          final ownedB = game.isOwned(b.id);
          if (ownedA != ownedB) return ownedA ? -1 : 1;
          // Дальше — подходящее возрасту, потом по цене.
          final suitsA = a.suitsAt(stage);
          final suitsB = b.suitsAt(stage);
          if (suitsA != suitsB) return suitsA ? -1 : 1;
          return a.price.compareTo(b.price);
        });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                standing == null
                    ? l10n.roomSlotEmpty
                    : shopItemName(l10n, standing),
                style: glassText(18, 850, color: AppColors.textPrimary),
              ),
            ),
            _Purse(coins: game.coins),
            const SizedBox(width: 8),
            const GlassCloseButton(),
          ],
        ),
        if (photoFrame) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: SceneLabel(
              text: l10n.photoFrameTitle,
              size: 12.5,
              weight: 800,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            ),
          ),
          const SizedBox(height: 8),
          GlassButton(
            key: const ValueKey('photo-frame-camera'),
            icon: Icons.photo_camera_rounded,
            label: l10n.photoFrameCamera,
            primary: true,
            onPressed: () => _photo(context, PhotoFrameSource.camera),
          ),
          const SizedBox(height: 8),
          GlassButton(
            key: const ValueKey('photo-frame-gallery'),
            icon: Icons.photo_library_rounded,
            label: l10n.photoFrameGallery,
            onPressed: () => _photo(context, PhotoFrameSource.gallery),
          ),
          if (PhotoFrame.photo.value != null) ...[
            const SizedBox(height: 8),
            GlassButton(
              key: const ValueKey('photo-frame-reset'),
              icon: Icons.undo_rounded,
              label: l10n.photoFrameReset,
              onPressed: () => _photoReset(context),
            ),
          ],
        ],
        if (standing != null) ...[
          const SizedBox(height: 14),
          GlassButton(
            key: const ValueKey('slot-remove'),
            icon: Icons.delete_outline_rounded,
            label: l10n.roomSheetRemove,
            onPressed: () => _clear(context, standing),
          ),
        ],
        if (options.isNotEmpty) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: SceneLabel(
              text: standing == null ? l10n.roomSlotPut : l10n.roomSheetReplace,
              size: 12.5,
              weight: 800,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            ),
          ),
          const SizedBox(height: 8),
          // Высота ограничена: в мебели и декоре вещей столько, что лист
          // занял бы весь экран и перестал быть листом. С 06.12 (U-25) —
          // два с половиной ряда: половинка следующего показывает, что
          // список листается; на низком экране — сколько поместится.
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: listMaxHeight),
              child: ListView.separated(
                key: const ValueKey('slot-options'),
                shrinkWrap: true,
                itemCount: options.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = options[index];
                  return _OptionTile(
                    item: item,
                    owned: game.isOwned(item.id),
                    affordable: game.coins >= item.price,
                    onTap: () => _put(context, item),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Строка варианта: своё — с пометкой, покупное — с ценой.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.item,
    required this.owned,
    required this.affordable,
    required this.onTap,
  });

  final ShopItem item;
  final bool owned;
  final bool affordable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Денег не хватает — строка гаснет, но остаётся видимой: это витрина,
    // и недоступное сейчас должно быть видно, иначе незачем копить.
    final enabled = owned || affordable;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: glassTile(),
            child: Row(
              children: [
                ItemPicture(item: item, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    shopItemName(l10n, item.id),
                    style: glassText(14, 700, color: AppColors.textPrimary),
                  ),
                ),
                if (owned)
                  Text(
                    l10n.roomSheetOwned,
                    style: glassText(13, 800, color: AppColors.sageDark),
                  )
                else
                  _Price(price: item.price),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Цена в монетах.
class _Price extends StatelessWidget {
  const _Price({required this.price});

  final int price;

  @override
  Widget build(BuildContext context) {
    // Бесплатное — словом, без монетки (заказчик 09.10).
    if (price == 0) {
      return Text(
        context.l10n.furnishFree,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.sageDark,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$price',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 4),
        const _Coin(),
      ],
    );
  }
}

/// Кошелёк в шапке листа: видно, на что хватает, не выходя из комнаты.
class _Purse extends StatelessWidget {
  const _Purse({required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: glassTile(radius: 999),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Coin(),
          const SizedBox(width: 5),
          Text(
            '$coins',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Coin extends StatelessWidget {
  const _Coin();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: const BoxDecoration(
        color: AppColors.coin,
        shape: BoxShape.circle,
      ),
    );
  }
}
