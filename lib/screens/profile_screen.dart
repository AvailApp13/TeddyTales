import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../backend/pet_snapshot.dart' show AccountInfo;

import '../bear/bear.dart';
import '../game/game_calendar.dart';
import '../game/game_state.dart';
import '../game/pet_name.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../l10n/size_l10n.dart';
import '../l10n/zodiac_l10n.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_panel.dart';
import '../theme/app_theme.dart';
import '../widgets/daily_sheet.dart';
import '../widgets/rename_pet_dialog.dart';
import '../widgets/sign_out_dialog.dart';
import '../widgets/top_toast.dart';
import 'email_auth_screen.dart' show openLinkEmail;

/// Профиль питомца (КП 14.1): карточка рождения, характер, история стадий.
///
/// Экран собран по принятому прототипу (`renderProfile`) и ничего к нему не
/// добавляет. Три блока идут в том же порядке и с теми же заголовками, потому
/// что порядок здесь — это порядок пункта 14.1 КП: «карточка рождения, характер,
/// стадия, история переходов».
///
/// Данные приходят из двух источников и не дублируются: то, что задано при
/// рождении и дальше не меняется (пол, дата, знак зодиака), лежит в
/// `GameState.profile` — КП 2.4 и 2.5 отдают это серверу; то, что живёт и
/// меняется по ходу игры (стадия, характер), берётся из [BearController], у
/// которого с ригом общий источник правды.
///
/// Кошелька в шапке нет намеренно: в прототипе профиль открывается через
/// `sheetHead('Профиль', false)` — на этом экране ничего не покупают.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.controller,
    required this.game,
    required this.onOpenGrowth,
    this.onOpenDiary,
    required this.onOpenSettings,
    this.onSignOut,
    this.onRename,
    this.calendar = const GameCalendar(),
    this.language = BearLanguage.ru,
    this.portrait,
  });

  /// Портрет героя в верхней карточке — живой Rive-мишка (`HeroPortrait`,
  /// тест 06.12, U-18); его ставит главный экран. `null` — круг с лапкой:
  /// в проверках без рига (нативный Rive на сборочной машине Codemagic
  /// роняет весь процесс тестов, `dart_test.yaml`).
  final Widget Function(BearSkin skin, BearTrait trait)? portrait;

  /// Стадия и характер — оттуда же, откуда их берёт риг: расхождение между
  /// профилем и картинкой мишки читалось бы как ошибка.
  final BearController controller;

  /// Карточка рождения и кошелёк. Экран только читает [GameState], но
  /// подписывается на него: имя питомца по КП 14.2 меняется в настройках, и
  /// профиль обязан это увидеть без перезахода.
  final GameState game;

  /// Переход в «Рост и развитие» (КП 5) и «Настройки» (КП 14.2). Экран не
  /// знает про роутинг — навигацию подключает вызывающий.
  final VoidCallback onOpenGrowth;
  final VoidCallback onOpenSettings;

  /// «Дневник». `null` — строки нет: с 06.12 дневник спрятан (заказчик,
  /// тест U-06: в ТЗ его нет, а события в нём были выдуманные — «Первый
  /// зубик» у мишки нулевого дня); идея — в `docs/irina-wishes.md`.
  final VoidCallback? onOpenDiary;

  /// Выход из аккаунта (КП 14.2). `null` — кнопка не показывается.
  final VoidCallback? onSignOut;

  /// Переименовать питомца (КП 2.3). Возвращает текст ошибки или `null`,
  /// если сервер имя принял. `null` вместо самой функции — переименование
  /// недоступно, карандаш не показывается.
  final Future<PetNameError?> Function(String name)? onRename;

  /// Перевод реального времени в возраст — с 06.12 в настоящих сутках, как
  /// в шапке и «Росте и развитии» (тест U-34). По КП 1.5 и 15.4 календарь
  /// настраиваемый и может приезжать с сервера — поэтому он параметр, а не
  /// константа внутри экрана.
  final GameCalendar calendar;

  /// Язык интерфейса (КП 13.4). Влияет на формат возраста: «3 месяца 12 дней»
  /// против «3 months 12 days».
  final BearLanguage language;

  Future<void> _rename(BuildContext context, String current) async {
    final l10n = context.l10n;
    final name = await showRenamePetDialog(
      context: context,
      // Сентинел имени по умолчанию человеку показывать нельзя: он увидит
      // «__default__» вместо «Мой малыш».
      current: petDisplayName(l10n, current),
      onSubmit: onRename!,
    );

    if (name == null || !context.mounted) return;
    showTopToast(context, l10n.nameChanged(name));
  }

  static String _date(BuildContext context, DateTime at) => DateFormat.yMMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  ).format(at.toLocal());

  /// Личный кабинет (заказчик 24.09): как вошёл, когда зарегистрирован,
  /// сколько монет в кошельке.
  List<_InfoRow> _accountRows(BuildContext context, AccountInfo account) {
    final l10n = context.l10n;
    final email = account.email;
    final login = email == null
        ? l10n.profileAccountGuest
        : account.emailConfirmed || account.providers.contains('apple')
        ? email
        : l10n.profileAccountUnconfirmed(email);
    return [
      _InfoRow(l10n.profileAccountLogin, login),
      if (account.registeredAt case final at?)
        _InfoRow(l10n.profileAccountRegistered, _date(context, at)),
      _InfoRow(l10n.profileAccountWallet, '${game.coins}'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          // Слушаем оба: стадия растёт в контроллере, имя и профиль живут в
          // GameState.
          animation: Listenable.merge([controller, game]),
          builder: (context, _) {
            final l10n = context.l10n;
            final state = controller.state;
            final profile = game.profile;

            // Пол берём из карточки рождения, а не из `state.skin`: в риг то же
            // значение только зеркалится, а первоисточник по КП 2.4 — сервер.
            final skin = profile.skin;
            final age = calendar.ageAt(profile.birthAt);

            // История переходов (КП 14.1): всё, что мишка уже прошёл, включая
            // текущую стадию. Будущие стадии сюда не попадают — им место на
            // экране роста, где показывают, что впереди.
            final history = BearStage.values
                .where((stage) => stage.riveValue <= state.stage.riveValue)
                .toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassScreenHeader(title: l10n.profileTitle),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppDimens.pagePadding,
                      0,
                      AppDimens.pagePadding,
                      AppDimens.pagePadding,
                    ),
                    child: GlassStagger(
                      children: [
                        _BirthCard(
                          name: petDisplayName(l10n, profile.name),
                          skin: skin,
                          portrait: portrait?.call(skin, state.trait),
                          // Имя правится там, где человек его видит. КП 14.2
                          // относит это к настройкам, но идти за именем
                          // питомца в настройки — всё равно что менять
                          // подпись к фотографии в системных параметрах.
                          onRename: onRename == null
                              ? null
                              : () => _rename(context, profile.name),
                        ),

                        GlassSectionTitle(l10n.profileSectionBirth),
                        _InfoRows(
                          rows: [
                            _InfoRow(
                              l10n.profileSexLabel,
                              skin == BearSkin.girl
                                  ? l10n.profileSexGirl
                                  : l10n.profileSexBoy,
                            ),
                            // День рождения — день регистрации: мишка
                            // появляется на свет вместе с кабинетом
                            // (заказчик 24.09).
                            _InfoRow(
                              l10n.profileBirthdayLabel,
                              _date(context, profile.birthAt),
                            ),
                            _InfoRow(
                              l10n.profileAgeLabel,
                              formatAge(l10n, age),
                            ),
                            _InfoRow(
                              l10n.profileZodiacLabel,
                              // ДОПУЩЕНИЕ: пока сервера нет, показываем Льва —
                              // ровно как в прототипе, чтобы строка не пустовала.
                              '${(profile.zodiac ?? BearZodiac.leo).symbol} '
                              '${zodiacTitle(context.l10n, profile.zodiac ?? BearZodiac.leo)}',
                              // Пометка стоит только здесь: остальные две
                              // заглушки объяснены подписью внизу экрана, и три
                              // одинаковых ярлыка подряд превратили бы карточку
                              // в список недоделок.
                              isStub: profile.zodiac == null,
                            ),
                            // Рост и вес при рождении назначает сервер
                            // (миграция 0013). Пока не прислал — заглушка
                            // «Карманного мишки» из каталога, с пометкой.
                            _InfoRow(
                              l10n.profileHeightLabel,
                              switch (profile.birthHeightCm) {
                                final cm? => l10n.profileHeightValue(
                                  formatCm(context, cm),
                                ),
                                null => l10n.profileHeightStub,
                              },
                              isStub: profile.birthHeightCm == null,
                            ),
                            _InfoRow(
                              l10n.profileWeightLabel,
                              switch (profile.birthWeightG) {
                                final g? => l10n.profileWeightValue(formatG(g)),
                                null => l10n.profileWeightStub,
                              },
                              isStub: profile.birthWeightG == null,
                            ),
                          ],
                        ),

                        if (game.account case final account?) ...[
                          GlassSectionTitle(l10n.profileSectionAccount),
                          _InfoRows(rows: _accountRows(context, account)),
                        ],

                        GlassSectionTitle(l10n.profileSectionTrait),
                        _InfoRows(
                          rows: [
                            _InfoRow(
                              l10n.profileTraitNowLabel,
                              traitTitle(
                                l10n,
                                state.trait,
                                girl: skin == BearSkin.girl,
                              ),
                            ),
                            // КП 7.3: характер складывается из совокупности
                            // действий за период, а не из одного действия.
                            // «3 дня» — окно `BearTraitTracker.window`; строка
                            // объясняет, почему черта не меняется от одного
                            // кормления.
                            _InfoRow(
                              l10n.profileTraitHowLabel,
                              l10n.profileTraitHowValue,
                            ),
                          ],
                        ),

                        GlassSectionTitle(l10n.profileSectionHistory),
                        _StageTimeline(
                          history: history,
                          current: state.stage,
                          girl: skin == BearSkin.girl,
                        ),

                        GlassSectionTitle(l10n.profileSectionLinks),
                        _LinkTile(
                          icon: Icons.trending_up,
                          title: l10n.profileLinkGrowth,
                          subtitle: l10n.profileLinkGrowthSubtitle,
                          onTap: onOpenGrowth,
                        ),
                        if (onOpenDiary case final openDiary?) ...[
                          const SizedBox(height: 9),
                          _LinkTile(
                            icon: Icons.menu_book_outlined,
                            title: l10n.profileLinkDiary,
                            subtitle: l10n.profileLinkDiarySubtitle,
                            onTap: openDiary,
                          ),
                        ],
                        const SizedBox(height: 9),
                        // Подарок и задания дня (миграция 0017) — на
                        // плотной подложке (тест 06.12, U-29).
                        _LinkTile(
                          icon: Icons.card_giftcard_outlined,
                          title: l10n.profileLinkDaily,
                          subtitle: l10n.profileLinkDailySubtitle,
                          onTap: () =>
                              showDailySheet(context, game, solid: true),
                        ),
                        const SizedBox(height: 9),
                        _LinkTile(
                          icon: Icons.settings_outlined,
                          title: l10n.profileLinkSettings,
                          subtitle: l10n.profileLinkSettingsSubtitle,
                          onTap: onOpenSettings,
                        ),

                        if (onSignOut != null) ...[
                          const SizedBox(height: 22),
                          // Выход стоит здесь, а не только в настройках:
                          // профиль — то место, куда человек идёт, когда
                          // хочет разобраться со своей учётной записью, и
                          // искать выход на два экрана вглубь он не станет.
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => confirmSignOut(
                                context,
                                onSignOut,
                                guest: game.account?.isAnonymous ?? true,
                                // Гостю — яркая «Сохранить через почту»
                                // (тест 06.12, U-58).
                                onLinkEmail: game.onLinkEmail == null
                                    ? null
                                    : () {
                                        if (context.mounted) {
                                          openLinkEmail(context, game);
                                        }
                                      },
                              ),
                              icon: const Icon(Icons.logout, size: 19),
                              label: Text(l10n.settingsSignOut),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                side: const BorderSide(
                                  color: AppColors.outline,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Шапка профиля: портрет, имя, герой и цвет меха.
class _BirthCard extends StatelessWidget {
  const _BirthCard({
    required this.name,
    required this.skin,
    this.portrait,
    this.onRename,
  });

  final String name;
  final BearSkin skin;

  /// Портрет героя (`HeroPortrait`); `null` — круг с лапкой.
  final Widget? portrait;

  /// Открыть переименование. `null` — карандаша нет.
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.64),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      ),
      child: Column(
        children: [
          // Портрет своего героя — тот же Rive-мишка, что в комнате
          // (заказчик 06.12, тест U-18: «портрет своего героя из игрового
          // мишки»). До 06.12 здесь всегда был серый круг с лапкой — теперь
          // только в проверках без рига.
          portrait ??
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.sageSoft, width: 2),
                ),
                child: const Icon(Icons.pets, size: 40, color: AppColors.tan),
              ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onRename != null) ...[
                const SizedBox(width: 6),
                // Карандаш рядом с именем, а не пункт в списке ниже: связь
                // «это имя — его и меняю» должна читаться без подписи.
                IconButton(
                  onPressed: onRename,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  tooltip: context.l10n.profileRename,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 17,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          // Герой и цвет меха — из каталога TeddyTales® (SLOW · Milk Tea,
          // JOY · White). По КП 12.1 данные в приложении должны совпадать с
          // официальным магазином, поэтому названия не переводим — локализуется
          // только слово «мех» вокруг них.
          Text(
            context.l10n.profileBirthFur(skin.heroName, skin.furColor),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Одна строка карточки: подпись слева, значение справа.
class _InfoRow {
  const _InfoRow(this.label, this.value, {this.isStub = false});

  final String label;
  final String value;

  /// Показать ярлык «заглушка» рядом со значением.
  final bool isStub;
}

/// Карточка из строк «подпись — значение» с разделителями.
class _InfoRows extends StatelessWidget {
  const _InfoRows({required this.rows});

  final List<_InfoRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.64),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      ),
      child: Column(
        children: [
          // Идём по индексам, а не по значениям: одинаковые константные строки
          // Dart схлопывает в один объект, и сравнение «это последняя строка?»
          // по значению однажды соврало бы.
          for (var i = 0; i < rows.length; i++) ...[
            _InfoRowTile(row: rows[i]),
            // Разделителя после последней строки нет — иначе он читался бы как
            // обрезанная снизу карточка.
            if (i != rows.length - 1)
              const Divider(height: 1, thickness: 1, color: AppColors.outline),
          ],
        ],
      ),
    );
  }
}

/// Отрисовка одной строки карточки.
class _InfoRowTile extends StatelessWidget {
  const _InfoRowTile({required this.row});

  final _InfoRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        // Выравнивание по базовой линии: подпись и значение разного веса и
        // размера, по центру они бы «плавали» относительно друг друга.
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            row.label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              row.value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (row.isStub) ...[const SizedBox(width: 5), const _StubBadge()],
        ],
      ),
    );
  }
}

/// Ярлык «заглушка» — честная пометка, что значение придёт с сервера.
class _StubBadge extends StatelessWidget {
  const _StubBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        context.l10n.profileStubBadge,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 9,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// История переходов между стадиями (КП 14.1): точки на вертикальной линии.
class _StageTimeline extends StatelessWidget {
  const _StageTimeline({
    required this.history,
    required this.current,
    this.girl = false,
  });

  /// Девочка — стадии в женском роде (U-14).
  final bool girl;

  final List<BearStage> history;
  final BearStage current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final stage in history)
          // IntrinsicHeight нужен, чтобы отрезок линии дотянулся ровно до
          // следующей точки: высоту строки задаёт текст, и знать её заранее
          // нельзя. Стадий максимум пять, на стоимость это не влияет.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  children: [
                    // Отступ до точки равен верхнему паддингу текста — так
                    // кружок встаёт напротив первой строки названия.
                    const SizedBox(height: 8),
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        // Текущая стадия выделена насыщенным зелёным,
                        // пройденные — светлым.
                        color: stage == current
                            ? AppColors.sage
                            : AppColors.sageSoft,
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (stage != history.last)
                      const Expanded(
                        child: VerticalDivider(
                          width: 9,
                          thickness: 1,
                          color: AppColors.outline,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            stageTitle(context.l10n, stage, girl: girl),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          stage == current
                              ? context.l10n.profileStageNow
                              : context.l10n.profileStagePassed,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Строка перехода в соседний раздел: иконка, название, пояснение.
///
/// Иконки материальные, а не эмодзи из прототипа: в прототипе эмодзи стояли
/// вынужденно (HTML без ассетов), а в приложении разделы уже нарисованы
/// иконками в нижней навигации.
class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.white.withValues(alpha: 0.64),
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Icon(icon, size: 26, color: AppColors.sage),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
