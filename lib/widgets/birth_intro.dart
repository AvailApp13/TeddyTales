import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../bear/bear.dart';
import '../game/game_state.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../l10n/size_l10n.dart';
import '../l10n/zodiac_l10n.dart';
import '../theme/app_colors.dart';
import 'birth_movie.dart';
import 'glass_panel.dart';
import 'home_zones.dart';
import 'tablet_scale.dart';

/// «Родился малыш!» — первый запуск, до выбора имени (КП 2.1, 2.2;
/// заказчик 26.09; ролик — раскадровка «Луна-колыбель», 12.12).
///
/// Сначала — ролик рождения на весь экран ([BirthMovie], `birth_movie.dart`):
/// 29 с, субтитры на языке игрока, «Пропустить» с 5-й секунды. Ролик
/// кончается на золоте; поверх золота за 0,4 с проявляется карточка
/// рождения (пол и герой, дата, рост, вес, знак, первая черта), золото тает
/// 0,6 с — за ним игровая ([BirthGoldMelt]). Кнопка «Дать имя» ведёт к «Как
/// зовут малыша?».
///
/// [movie] — показать ролик. Ролик — один раз при рождении: если его уже
/// видели, а карточку не закрыли (приложение закрылось на ней), при
/// следующем запуске — только карточка (`FirstRunStep.movie`).
/// [onMovieEnded] — ролик кончился (доиграл или пропустили): телефон
/// запоминает, что он показан.
///
/// Готовых роликов пока нет — на их месте заглушка с теми же субтитрами;
/// файлы кладутся в `assets/video/` (`docs/birth-scene.md`).
Future<void> showBirthIntro(
  BuildContext context, {
  required GameState game,
  required BearTrait trait,
  bool movie = true,
  VoidCallback? onMovieEnded,
}) async {
  // Тот же навигатор, что у окон (showGlassPanel): карточка встаёт над
  // роликом, ролик снимается из-под неё.
  final navigator = Navigator.of(context, rootNavigator: true);
  Route<void>? shown;
  if (movie) {
    final ended = Completer<void>();
    void end() {
      if (!ended.isCompleted) ended.complete();
    }

    final route = birthMovieRoute(skin: game.profile.skin, onEnded: end);
    shown = route;
    // Маршрут ролика сам не закрывается; если его всё же убрали —
    // карточка не должна ждать вечно.
    unawaited(navigator.push(route).whenComplete(end));
    await ended.future;
    onMovieEnded?.call();
    if (!context.mounted) return;
  }
  final card = showGlassPanel<void>(
    context: context,
    center: const Offset(0.5, 0.5),
    width: 340,
    dismissible: false,
    // На планшете окно крупнее (тест 06.12, U-41) и стоит над лапой.
    tabletBoost: kTabletWindowBoost,
    bottomReserve: TabletScale.isTablet(context)
        ? HomeZones.bottomReserve(context)
        : 0,
    // Карточка проявляется на золоте, которым кончился ролик.
    backdrop: shown == null ? null : const BirthGoldMelt(),
    transitionDuration: shown == null
        ? const Duration(milliseconds: 320)
        : BirthGoldMelt.cardIn,
    builder: (context) => BirthIntro(game: game, trait: trait),
  );
  // Ролик под золотом карточки больше не нужен: за тающим золотом должна
  // быть игровая. Навигатор снимает его, как только карточка встала
  // (через 0,4 с, пока золото ещё не тает).
  if (shown != null && shown.isActive) navigator.removeRoute(shown);
  await card;
}

class BirthIntro extends StatelessWidget {
  const BirthIntro({super.key, required this.game, required this.trait});

  final GameState game;
  final BearTrait trait;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = game.profile;
    final skin = profile.skin;
    final zodiac = profile.zodiac;
    final birthday = DateFormat.yMMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(profile.birthAt.toLocal());
    final facts = <(String, String)>[
      (
        l10n.birthIntroSex,
        '${skin == BearSkin.girl ? l10n.profileSexGirl : l10n.profileSexBoy}'
            ' · ${skin.heroName}',
      ),
      (l10n.profileBirthdayLabel, birthday),
      if (profile.birthHeightCm case final cm?)
        (
          l10n.profileHeightLabel,
          l10n.profileHeightValue(formatCm(context, cm)),
        ),
      if (profile.birthWeightG case final g?)
        (l10n.profileWeightLabel, l10n.profileWeightValue(formatG(g))),
      if (zodiac != null)
        (
          l10n.profileZodiacLabel,
          '${zodiac.symbol} ${zodiacTitle(l10n, zodiac)}',
        ),
      (
        l10n.birthIntroTrait,
        traitTitle(l10n, trait, girl: skin == BearSkin.girl),
      ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            Text(
              l10n.birthIntroTitle,
              key: const ValueKey('birth-intro-title'),
              textAlign: TextAlign.center,
              style: glassText(24, 900, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: glassTile(),
              child: Column(
                children: [
                  for (var i = 0; i < facts.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Text(
                            facts[i].$1,
                            style: glassText(
                              13,
                              650,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              facts[i].$2,
                              textAlign: TextAlign.right,
                              style: glassText(
                                14,
                                800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i != facts.length - 1)
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassButton(
              key: const ValueKey('birth-intro-name'),
              primary: true,
              icon: Icons.edit_rounded,
              label: l10n.birthIntroName,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
