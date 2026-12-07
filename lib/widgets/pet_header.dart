import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart' show BearSkin, BearStage;
import '../game/game_calendar.dart';
import '../game/pet_profile.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'feed_burst.dart';
import 'scene_label.dart';
import 'share_button.dart';

/// Шапка главного экрана: монеты, имя питомца с возрастом, под ними
/// стадия, вход в профиль (КП 3.3: «имя, стадия и день, баланс монет»).
///
/// Перестроена 20.09 решением заказчика: профиль поднялся из нижнего меню
/// сюда, на место, где стояли монеты, а монеты ушли левее. Шапка перестала
/// быть одной карточкой — теперь это три отдельных предмета поверх комнаты:
/// комната идёт на весь экран, и сплошная плашка закрывала бы её зря.
///
/// На макете правее монет есть счётчик сердец и полоса уровня — обе механики
/// в КП отсутствуют и отложены во вторую версию, поэтому здесь их нет.
class PetHeader extends StatelessWidget {
  const PetHeader({
    super.key,
    required this.profile,
    required this.age,
    required this.stage,
    this.onOpenProfile,
    this.onShare,
    this.fx,
    this.hero,
  });

  final PetProfile profile;

  /// Герой на экране. `null` — по профилю; главный экран передаёт героя с
  /// учётом проверочной плитки «Мальчик / Девочка».
  final BearSkin? hero;
  final GameAge age;

  /// Стадия роста — второй строкой под именем (КП 3.3).
  final BearStage stage;

  /// Пузырь сытости: монеты делают «у-у» в момент его удара (заказчик
  /// 24.09) — до удара на кнопке прежний баланс.
  final FeedFx? fx;

  /// Открыть профиль. `null` — кружок справа не нажимается.
  final VoidCallback? onOpenProfile;

  /// «Поделиться» (заказчик 25.09): карточка мишки и код друга в одном
  /// окне. `null` — кнопки нет.
  final VoidCallback? onShare;

  /// Высота строки шапки — по кружку профиля (по нему на планшете
  /// считается, где кончается шапка над комнатой).
  static const double height = 40;

  /// Наименьший зазор между капсулой имени и соседними кнопками.
  static const double capsuleGap = 4;

  /// Поля капсулы слева и справа.
  static const double capsulePadding = 8;

  @override
  Widget build(BuildContext context) {
    final skin = hero ?? profile.skin;
    return Row(
      children: [
        if (fx case final fx?)
          ListenableBuilder(
            listenable: fx,
            builder: (context, _) => _CoinBalance(
              coins: fx.coins(profile.coins),
              bump: fx.coinBump,
              delta: fx.coinDelta,
              chip: fx.coinChip,
            ),
          )
        else
          _CoinBalance(coins: profile.coins),
        // Имя с возрастом, под ними стадия — одной капсулой, как подписи колец
        // и лепестков. Обводка по букве, стоявшая здесь до 20.09, на светлом
        // потолке сливалась с фоном, а на тёмном давала ореол. Две строки
        // помещаются в высоту кружка профиля — шапка не выше прежней.
        Expanded(
          child: Padding(
            // 4, а не 8: длинной второй строке капсула может подойти к
            // монетам и «Поделиться» почти вплотную — так стадия и день
            // помещаются целиком на iPhone 390 точек (проверка 06.12 по
            // U-10). Короткая капсула стоит посередине, как раньше.
            padding: const EdgeInsets.symmetric(horizontal: capsuleGap),
            child: Center(
              child: SceneLabel(
                text: petDisplayName(context.l10n, profile.name),
                // Первая строка — имя, вторая — стадия и возраст (тест
                // 06.12, U-10, решение заказчика: «день — на вторую строку,
                // к названию стадии»). Раньше возраст стоял за именем и
                // первым уходил под многоточие: «Мой малыш 0 дн…», а с
                // именем из 15 знаков дней не было видно вовсе. Возраст не
                // обрезается никогда.
                // У девочки стадия — в женском роде: «Новорождённая» (U-14).
                subtitle: stageTitle(
                  context.l10n,
                  stage,
                  girl: skin == BearSkin.girl,
                ),
                subtitleTrailing: formatAge(context.l10n, age),
                // Не помещается и в самом мелком кегле — «3 мес. 12 дн.»,
                // чтобы стадия была видна целиком (заказчик 07.12).
                subtitleTrailingShort: formatAgeShort(context.l10n, age),
                size: 13.5,
                weight: 800,
                // Поля капсулы — 8, а не 14 (U-10 и его проверка): на
                // телефоне 375 «Новорождённый · 0 дней» помещается целиком
                // и без уменьшения.
                padding: const EdgeInsets.symmetric(
                  horizontal: capsulePadding,
                  vertical: 4,
                ),
              ),
            ),
          ),
        ),
        if (onShare case final onShare?) ...[
          ShareButton(onTap: onShare),
          const SizedBox(width: 6),
        ],
        _ProfileButton(skin: skin, onTap: onOpenProfile),
      ],
    );
  }
}

/// Вход в профиль: кружок с портретом питомца.
class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.skin, required this.onTap});

  final BearSkin skin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final white = skin.furColor == 'White';
    return Semantics(
      button: true,
      label: context.l10n.navSectionProfile,
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.outline, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: PetHeader.height,
            height: PetHeader.height,
            child: Center(
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  // Цвет кружка — по меху героя: SLOW тёплый бежевый, JOY
                  // белый.
                  color: white ? AppColors.cream : AppColors.tan,
                  shape: BoxShape.circle,
                ),
                // Портрет питомца появится, когда будет риг: КП 3.3
                // показывает в шапке именно мишку, а не иконку.
                // Белая лапка на кремовом кружке белого меха почти не видна
                // и кажется выключенной (тест 06.12, U-44, решение
                // заказчика: «тёмная лапка или обводка для белого меха») —
                // у белого меха лапка тёмная.
                child: Icon(
                  Icons.pets,
                  key: const ValueKey('profile-paw'),
                  size: 16,
                  color: white ? AppColors.textPrimary : Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoinBalance extends StatefulWidget {
  const _CoinBalance({
    required this.coins,
    this.bump,
    this.delta = 0,
    this.chip,
  });

  final int coins;

  /// «У-у»: 0…1 от удара пузыря до покоя, `null` — покой.
  final double? bump;

  /// Сколько монет ушло или пришло и где плашка «−7» в своём пути 0…1.
  final int delta;
  final double? chip;

  @override
  State<_CoinBalance> createState() => _CoinBalanceState();
}

class _CoinBalanceState extends State<_CoinBalance> {
  // Плашка «−7» живёт в оверлее, а к кнопке привязана ссылкой: в колонке
  // шапки кольца показателей идут следом и рисовались поверх неё — «−7»
  // пряталось под кружком «Игра» (заказчик 24.09: «чтобы он был поверх
  // всего»).
  final _link = LayerLink();
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) {
    final t = widget.bump;
    final pill = _pill(context, t);
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _chip,
      child: CompositedTransformTarget(
        link: _link,
        child: t == null
            ? pill
            // Кнопка вздыхает: раздувается и, покачавшись, сдувается. Вокруг
            // — тёплое свечение.
            : Transform.scale(
                scale: 1 + 0.16 * FeedFx.bounce(t),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppDimens.radiusPill),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFFFFD58A,
                        ).withValues(alpha: 0.8 * math.pow(1 - t, 2)),
                        blurRadius: 18,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: pill,
                ),
              ),
      ),
    );
  }

  Widget _chip(BuildContext context) {
    final c = widget.chip;
    final delta = widget.delta;
    if (c == null || delta == 0) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        offset: Offset(26, 34 + 22 * Curves.easeOutCubic.transform(c)),
        child: IgnorePointer(
          child: Opacity(
            key: const ValueKey('coins-delta'),
            opacity: (c < 0.15 ? c / 0.15 : 1 - (c - 0.15) / 0.85).clamp(
              0.0,
              1.0,
            ),
            child: Transform.scale(
              scale: c < 0.15 ? 0.6 + 0.4 * (c / 0.15) : 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: delta < 0
                      ? const Color(0xFFD6705F)
                      : AppColors.sageDark,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  delta < 0 ? '−${-delta}' : '+$delta',
                  style: sceneText(
                    size: 12.5,
                    weight: 900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, double? t) {
    // Монетка крутится ребром, пока кнопка «вздыхает».
    final spin = t == null ? 1.0 : math.cos(t * math.pi * 3).abs();
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22 * math.max(spin, 0.15),
            height: 22,
            margin: EdgeInsets.symmetric(
              horizontal: 11 * (1 - math.max(spin, 0.15)),
            ),
            decoration: BoxDecoration(
              gradient: const RadialGradient(
                center: Alignment(-0.3, -0.4),
                colors: [Color(0xFFFCE4AC), AppColors.coin],
              ),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFDFA83E), width: 1.5),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            '${widget.coins}',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
