import 'package:flutter/material.dart';

import '../game/game_state.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../theme/app_colors.dart';
import 'glass_panel.dart';
import 'tablet_scale.dart';
import 'top_toast.dart';

/// Подтверждение выхода из аккаунта (КП 14.2).
///
/// Живёт отдельно, потому что кнопок выхода две — в профиле и в настройках, —
/// а диалог должен быть один. Два разных подтверждения на одно действие
/// путают сильнее, чем лишний файл.
///
/// Спрашиваем обязательно: выход — единственное необратимое действие в
/// приложении, которое делается одним касанием. И говорим главное — что
/// прогресс никуда не денется: без этой строки человек читает «выйти» как
/// «стереть мишку».
///
/// Гость (вошёл через «Пропустить», без почты и Apple) — другое дело: его
/// мишка привязан только к этому телефону, и выход теряет его навсегда.
/// Ему так и говорим (проверка 17.11 — раньше обещали, что всё вернётся).
///
/// У гостя главная, яркая кнопка — «Сохранить через почту» (открывает
/// привязку почты, [onLinkEmail]), а «Выйти» — второстепенная, без
/// заливки (заказчик 06.12, тест U-58: яркой зелёной была «Выйти», а совет
/// «привяжите вход» — без кнопки перехода). Привязать почту нельзя (нет
/// связи) — яркая «Отмена».
Future<void> confirmSignOut(
  BuildContext context,
  VoidCallback? onSignOut, {
  bool guest = false,
  VoidCallback? onLinkEmail,
}) async {
  if (onSignOut == null) return;
  final l10n = context.l10n;
  final link = guest ? onLinkEmail : null;

  final choice = await showDialog<_SignOutChoice>(
    context: context,
    builder: (context) {
      void pick(_SignOutChoice choice) => Navigator.of(context).pop(choice);
      final signOut = Text(l10n.settingsSignOut);
      final cancel = Text(l10n.commonCancel);
      return AlertDialog(
        // На планшете окно тянулось почти во всю ширину (01.12). На
        // телефоне оно у́же предела (310–350), и ничего не меняется.
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
        // Кнопки не помещаются в ряд — встают столбиком, главная сверху.
        actionsOverflowDirection: VerticalDirection.up,
        actionsOverflowAlignment: OverflowBarAlignment.end,
        title: Text(l10n.settingsSignOutConfirmTitle),
        // Гостю — где сохранён малыш: на планшете не «на этом телефоне»
        // (второй осмотр 01.12).
        content: Text(
          !guest
              ? l10n.settingsSignOutConfirmBody
              : TabletScale.isTablet(context)
              ? l10n.settingsSignOutGuestBodyTablet
              : l10n.settingsSignOutGuestBody,
        ),
        actions: !guest
            ? [
                TextButton(
                  onPressed: () => pick(_SignOutChoice.cancel),
                  child: cancel,
                ),
                FilledButton(
                  onPressed: () => pick(_SignOutChoice.signOut),
                  child: signOut,
                ),
              ]
            : [
                TextButton(
                  key: const ValueKey('sign-out-guest-confirm'),
                  onPressed: () => pick(_SignOutChoice.signOut),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                  ),
                  child: signOut,
                ),
                if (link == null)
                  FilledButton(
                    onPressed: () => pick(_SignOutChoice.cancel),
                    child: cancel,
                  )
                else ...[
                  TextButton(
                    onPressed: () => pick(_SignOutChoice.cancel),
                    child: cancel,
                  ),
                  FilledButton(
                    key: const ValueKey('sign-out-save-email'),
                    onPressed: () => pick(_SignOutChoice.linkEmail),
                    child: Text(l10n.signOutSaveEmail),
                  ),
                ],
              ],
      );
    },
  );

  switch (choice) {
    case _SignOutChoice.signOut:
      onSignOut();
    case _SignOutChoice.linkEmail:
      link?.call();
    case _SignOutChoice.cancel || null:
      break;
  }
}

/// Что выбрали в окне выхода.
enum _SignOutChoice { cancel, signOut, linkEmail }

/// Удаление аккаунта (правило App Store 5.1.1). Два шага: пункт в
/// настройках → стеклянное окно, где прямо сказано, что пропадёт навсегда.
/// Главная кнопка — «Оставить»: случайное касание ничего не стирает.
Future<void> confirmDeleteAccount(BuildContext context, GameState game) async {
  final delete = game.onDeleteAccount;
  if (delete == null) return;
  final ok = await showGlassPanel<bool>(
    context: context,
    center: const Offset(0.5, 0.45),
    width: 330,
    builder: (context) {
      final l10n = context.l10n;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassTitle(l10n.deleteAccountTitle, close: false),
          const SizedBox(height: 10),
          Text(
            l10n.deleteAccountLead(petDisplayName(l10n, game.profile.name)),
            style: glassText(14.5, 650, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 14),
          GlassButton(
            key: const ValueKey('delete-account-keep'),
            primary: true,
            label: l10n.deleteAccountCancel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('delete-account-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              l10n.deleteAccountConfirm,
              style: glassText(14, 800, color: const Color(0xFFB3261E)),
            ),
          ),
        ],
      );
    },
  );
  if (ok != true || !context.mounted) return;
  final toasts = topToasts(context);
  final failed = context.l10n.deleteAccountFailed;
  if (await delete()) return;
  toasts.show(failed);
}
