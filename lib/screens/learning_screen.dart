import 'dart:async';

import 'package:flutter/material.dart';

import '../bear/bear_rig_spec.dart';
import '../game/audience.dart';
import '../game/edu_tasks.dart';
import '../game/learning_content.dart';
import '../game/game_state.dart';
import '../games/adult_games.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/top_toast.dart';

/// Категория обучения: три штуки, названия из КП 9.1.
///
/// Задания лежат не здесь, а в `learning_content.dart`: по КП 9.4 контент
/// даёт Заказчик через панель управления, и держать его рядом с разметкой
/// экрана значило бы намертво связать текст задания с версией приложения.
class _EduCategory {
  const _EduCategory({
    required this.id,
    required this.emoji,
    required this.title,
    required this.levels,
    required this.minStage,
  });

  /// Ключ прогресса в [GameState.eduProgress].
  final String id;

  final String emoji;
  final String title;

  /// Десять уровней по десять заданий (КП 9.2, 9.4).
  final List<List<EduTask>> levels;

  /// С какой стадии категория открыта.
  final BearStage minStage;

  bool isUnlockedAt(BearStage stage) => stage.riveValue >= minStage.riveValue;
}

/// Три категории КП 9.1. Названия переводятся, задания приходят из контента.
///
/// ## Почему категории открываются не разом
///
/// Раздел обучения доступен с первого дня (решение заказчика 17.09: иначе у
/// игрока нет ни занятия, ни источника монет). Но давать новорождённому
/// «счёт и простую логику» — значит сломать то, ради чего игра и делается:
/// мишка растёт по-настоящему.
///
/// «Цвета и формы» работают с самого начала, и это не уступка, а правда:
/// контрастные карточки — то, с чего начинают с настоящими младенцами.
/// Счёт приходит, когда малыш пополз, окружающий мир — когда пошёл.
///
/// Закрытая категория не прячется, а показывается с замком: видно, что
/// впереди, и ради чего мишку растить.
List<_EduCategory> _categories(AppLocalizations l10n) => [
  _EduCategory(
    id: 'colors',
    emoji: '🎨',
    title: l10n.learnCatColorsTitle,
    levels: EduTasks.levels('colors'),
    minStage: BearStage.newborn,
  ),
  _EduCategory(
    id: 'count',
    emoji: '🔢',
    title: l10n.learnCatCountTitle,
    levels: EduTasks.levels('count'),
    minStage: BearStage.crawling,
  ),
  _EduCategory(
    id: 'world',
    emoji: '🌍',
    title: l10n.learnCatWorldTitle,
    levels: EduTasks.levels('world'),
    minStage: BearStage.firstSteps,
  ),
];

/// Уровней в каждой категории (КП 9.2). Три категории по десять — те самые
/// 30 уровней из заголовка раздела 9 КП.
const int _levelsPerCategory = eduLevelsPerCategory;

/// Взрослая категория: та же строка списка, но вместо квиза открывается
/// собственный экран игры.
class _AdultCategory {
  const _AdultCategory({
    required this.id,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.builder,
  });

  final String id;
  final String emoji;
  final String title;
  final String subtitle;

  /// Экран уровня. [onWin] обязан позвать `GameState.completeLevel`.
  final Widget Function(int level, VoidCallback onWin) builder;
}

/// Взрослый набор (аудитория 18+, см. `docs/tz-app.md» — «Аудитория»):
/// пазл с фото героя — это ещё и витрина каталога, дальше классика
/// взрослого казуала. Ключи прогресса свои, с детскими не пересекаются.
List<_AdultCategory> _adultCategories(AppLocalizations l10n) => [
  _AdultCategory(
    id: 'puzzle',
    emoji: '🧩',
    title: l10n.learnAdultPuzzleTitle,
    subtitle: l10n.learnAdultPuzzleSubtitle,
    builder: (level, onWin) => SlidingPuzzleScreen(level: level, onWin: onWin),
  ),
  _AdultCategory(
    id: 'logic',
    emoji: '🎯',
    title: l10n.learnAdultLogicTitle,
    subtitle: l10n.learnAdultLogicSubtitle,
    builder: (level, onWin) => Game2048Screen(level: level, onWin: onWin),
  ),
  _AdultCategory(
    id: 'memory',
    emoji: '🃏',
    title: l10n.learnAdultMemoryTitle,
    subtitle: l10n.learnAdultMemorySubtitle,
    builder: (level, onWin) => PairsScreen(level: level, onWin: onWin),
  ),
];

/// Награда за пройденный уровень (КП 9.5 — монеты за обучение).
///
/// Значение дублирует умолчание [GameState.completeLevel] и передаётся туда
/// явно: подпись в тосте берётся из этой же константы, чтобы обещанное и
/// начисленное не разъехались.
const int _levelReward = 10;

/// Смена состояний в задании — плитки, строка под ними, следующее задание:
/// в пределах 200–350 мс, без скачков (правило главного экрана, 10.10).
const Duration _kFade = Duration(milliseconds: 250);

/// Отступ под полосой «домой» iPhone: лист обучения прижат к низу экрана
/// (U-33), и последняя строка не должна под неё уходить.
double _bottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom;

/// Рамка раздела в листе: высота — по содержимому (лист начинается под
/// подбородком мишки, U-33), смена высоты между категориями, уровнями и
/// заданием — плавно. До 06.12 здесь был [Scaffold] во весь лист 0,88.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: child,
      ),
    );
  }
}

/// Экран обучения (КП 9): категории → уровни → задание.
///
/// Три вложенных состояния живут внутри одного экрана, а не отдельными
/// маршрутами, — так было в принятом прототипе: «назад» из задания возвращает
/// к сетке уровней, «назад» из сетки — к списку категорий, и только третий
/// «назад» закрывает обучение.
///
/// Экран ничего не начисляет сам: монеты, радость мишки и вклад в характер
/// (КП 9.5) делает [GameState.completeLevel] — один источник правды с остальной
/// игрой, как и на экране кормления.
///
/// Лист обучения — высотой по содержимому, под подбородком мишки (U-33,
/// макет 06.12, вариант А «Лист ниже, мишка виден»): мишка виден весь урок
/// и радуется каждому верному ответу ([onCorrect]).
class LearningScreen extends StatefulWidget {
  const LearningScreen({super.key, required this.game, this.onCorrect});

  /// Прогресс по категориям и кошелёк. Питомца экран дёргает не напрямую, а
  /// через [GameState]: анимация радости на верный ответ (КП 9.3) — часть
  /// `completeLevel`.
  final GameState game;

  /// Верный ответ в задании (КП 9.3: «верный — радость»): главный экран
  /// играет мишке над листом «Восторг» (U-33). Монеты — как раньше, только
  /// за весь уровень (КП 9.5); звезда у «Верно!» — лишь знак.
  final VoidCallback? onCorrect;

  @override
  State<LearningScreen> createState() => _LearningScreenState();
}

class _LearningScreenState extends State<LearningScreen> {
  /// Открытая категория. `null` — показываем список категорий.
  _EduCategory? _category;

  /// Открытая взрослая категория. Взрослый уровень — отдельный экран через
  /// Navigator, поэтому третьего состояния, как у детского квиза, здесь нет.
  _AdultCategory? _adultCategory;

  /// Открытый уровень внутри категории. `null` — показываем сетку уровней.
  int? _level;

  /// Какое задание уровня идёт сейчас, 0…9. Уровень засчитывается, когда
  /// пройдены все десять (КП 9.4).
  int _taskIndex = 0;

  /// Верный вариант, по которому тапнули. `null` — верного ответа ещё нет.
  int? _answered;

  /// Неверные варианты этого задания: плитка гаснет и остаётся погасшей до
  /// следующего задания (U-33, макет 06.12).
  final Set<int> _wrong = <int>{};

  /// Сколько раз в этом задании ответили неверно. После второй ошибки
  /// верная плитка мягко светится — подсказка (КП 9.3: «неверный —
  /// подсказка и повтор»).
  int _misses = 0;

  /// Ответ верный и мы ждём закрытия задания. Нужен, чтобы за эту паузу
  /// нельзя было тапнуть по верному варианту второй раз: в прототипе такой
  /// повторный тап начислял монеты ещё раз.
  bool _solved = false;

  Timer? _closeTimer;

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  // --- Переходы внутри экрана ----------------------------------------------

  void _openCategory(_EduCategory category) {
    setState(() => _category = category);
  }

  void _closeCategory() {
    setState(() => _category = null);
  }

  void _openLevel(int level) {
    _closeTimer?.cancel();
    setState(() {
      _level = level;
      _taskIndex = 0;
      _resetTask();
    });
  }

  void _closeLevel() {
    _closeTimer?.cancel();
    setState(() {
      _level = null;
      _taskIndex = 0;
      _resetTask();
    });
  }

  /// Новое задание — с чистого листа: ни погасших плиток, ни подсказки.
  void _resetTask() {
    _answered = null;
    _wrong.clear();
    _misses = 0;
    _solved = false;
  }

  // --- Задание (КП 9.3) ----------------------------------------------------

  /// Сколько держится «★ Верно!» с зелёной плиткой до следующего задания:
  /// успеть прочитать и увидеть, как мишка над листом радуется (U-33; до
  /// 06.12 — 0,5 с, «и сразу следующее задание»).
  static const Duration _solvedHold = Duration(milliseconds: 1200);

  void _answer(_EduCategory category, EduTask task, int index) {
    if (_solved) return;

    // Неверный ответ: плитка гаснет, под плитками — подсказка, после
    // второй ошибки светится верная (U-33, макет 06.12). Ни монет, ни
    // прогресса не отнимаем и уровень не закрываем — КП 9.3 прямо требует
    // «без штрафа».
    if (index != task.correct) {
      setState(() {
        _wrong.add(index);
        _misses += 1;
      });
      return;
    }

    final level = _level;
    if (level == null) return;

    // Верный: плитка зелёная, «★ Верно!», мишка над листом — «Восторг».
    setState(() => _answered = index);
    widget.onCorrect?.call();

    // Уровень — это десять заданий подряд (КП 9.4). Пока они не кончились,
    // верный ответ ведёт к следующему, а не закрывает уровень.
    final isLast = _taskIndex >= eduTasksPerLevel - 1;
    if (!isLast) {
      _solved = true;
      _closeTimer = Timer(_solvedHold, () {
        if (!mounted) return;
        setState(() {
          _taskIndex += 1;
          _resetTask();
        });
      });
      return;
    }

    final paid = widget.game.completeLevel(category.id, level, reward: _levelReward);
    _solved = true;

    // Пауза, чтобы успели прочитаться зелёная подсветка ответа и реакция
    // мишки, и только потом возврат к сетке уровней.
    _closeTimer = Timer(_solvedHold, () {
      if (!mounted) return;
      _closeLevel();
      showTopToast(
        context,
        paid ? context.l10n.learnCorrectToast(_levelReward) : context.l10n.learnCorrectRepeatToast,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // Перерисовываемся на кошелёк и на прогресс обучения: и то и другое меняет
    // completeLevel, а не сам экран. Мишку слушаем ради стадии: от неё зависит,
    // какие категории открыты, и переход может случиться прямо на этом экране —
    // тогда «Счёт» должен разблокироваться на глазах, а не после перезахода.
    return AnimatedBuilder(
      animation: Listenable.merge([widget.game, widget.game.bear]),
      builder: (context, _) {
        final age = widget.game.playerAge;
        final category = _category;
        final level = _level;

        // Возраст ещё не спрашивали — раздел начинается с этого вопроса.
        // Это и есть «регистрация» возрастной развилки: КП входа без
        // регистрации (1.2) не даёт другой точки спросить.
        if (age == null) {
          return _SheetFrame(child: _buildAgeGate(context));
        }

        if (Audience.forAge(age) == Audience.adult) {
          final adult = _adultCategory;
          return PopScope(
            canPop: adult == null,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              setState(() => _adultCategory = null);
            },
            child: _SheetFrame(
              child: adult == null
                  ? _buildAdultCategories(context)
                  : _buildAdultLevels(context, adult),
            ),
          );
        }

        return PopScope(
          // Системная «назад» должна повторять кнопку в шапке: сначала выйти из
          // задания, потом из категории, и только потом закрыть экран.
          canPop: category == null,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_level != null) {
              _closeLevel();
              return;
            }
            _closeCategory();
          },
          child: _SheetFrame(
            child: switch ((category, level)) {
              (null, _) => _buildCategories(context),
              (final c?, null) => _buildLevels(context, c),
              (final c?, final l?) => _buildQuiz(context, c, l),
            },
          ),
        );
      },
    );
  }

  // --- Возрастная развилка ---------------------------------------------------

  /// Первый вход: спрашиваем возраст игрока. Взрослый вариант — первым:
  /// основная аудитория 18+ (см. `docs/tz-app.md`, «Аудитория»).
  Widget _buildAgeGate(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: l10n.learnTitle,
          coins: widget.game.coins,
          onBack: () => Navigator.maybePop(context),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              8,
              AppDimens.pagePadding,
              AppDimens.pagePadding + _bottomInset(context),
            ),
            children: [
              Text(
                l10n.learnAgeGateTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.learnAgeGateSubtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              _AgeOption(
                emoji: '🧸',
                title: l10n.learnAgeAdultTitle,
                subtitle: l10n.learnAgeAdultSubtitle,
                onTap: () => widget.game.setPlayerAge(18),
              ),
              const SizedBox(height: 8),
              _AgeOption(
                emoji: '🎈',
                title: l10n.learnAgeChildTitle(Audience.adultFrom),
                subtitle: l10n.learnAgeChildSubtitle,
                onTap: () => widget.game.setPlayerAge(6),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- Взрослый набор --------------------------------------------------------

  Widget _buildAdultCategories(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: context.l10n.learnTitle,
          coins: widget.game.coins,
          onBack: () => Navigator.maybePop(context),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              0,
              AppDimens.pagePadding,
              AppDimens.pagePadding + _bottomInset(context),
            ),
            children: [
              for (final category in _adultCategories(context.l10n)) ...[
                _AdultCategoryTile(
                  category: category,
                  done: widget.game.eduProgress(category.id),
                  onTap: () => setState(() => _adultCategory = category),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdultLevels(BuildContext context, _AdultCategory category) {
    final done = widget.game.eduProgress(category.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: category.title,
          coins: widget.game.coins,
          onBack: () => setState(() => _adultCategory = null),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              0,
              AppDimens.pagePadding,
              AppDimens.pagePadding + _bottomInset(context),
            ),
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _levelsPerCategory,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) {
                  final isDone = index < done;
                  final isLocked = index > done;

                  return _LevelTile(
                    number: index + 1,
                    isDone: isDone,
                    onTap: isLocked
                        ? null
                        : () => _openAdultLevel(category, index),
                  );
                },
              ),
              const SizedBox(height: 10),
              _Note(context.l10n.learnAdultLevelsNote),
            ],
          ),
        ),
      ],
    );
  }

  void _openAdultLevel(_AdultCategory category, int level) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => category.builder(level, () {
          widget.game.completeLevel(category.id, level, reward: _levelReward);
          showTopToast(context, context.l10n.learnLevelDoneToast(_levelReward));
        }),
      ),
    );
  }

  /// Список категорий с прогрессом N/10 (КП 9.1, 9.2).
  Widget _buildCategories(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: context.l10n.learnTitle,
          coins: widget.game.coins,
          onBack: () => Navigator.maybePop(context),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              0,
              AppDimens.pagePadding,
              AppDimens.pagePadding + _bottomInset(context),
            ),
            children: [
              for (final category in _categories(context.l10n)) ...[
                _CategoryTile(
                  category: category,
                  done: widget.game.eduProgress(category.id),
                  stage: widget.game.bear.state.stage,
                  girl: widget.game.profile.skin == BearSkin.girl,
                  onTap: () => _openCategory(category),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Сетка из десяти уровней категории (КП 9.2).
  Widget _buildLevels(BuildContext context, _EduCategory category) {
    final done = widget.game.eduProgress(category.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: category.title,
          coins: widget.game.coins,
          onBack: _closeCategory,
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              0,
              AppDimens.pagePadding,
              AppDimens.pagePadding + _bottomInset(context),
            ),
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _levelsPerCategory,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) {
                  // Открыт ровно один следующий уровень: пройденные — позади,
                  // остальные закрыты. Закрытые показываем, а не прячем
                  // (КП 3.5), чтобы видна была вся десятка.
                  final isDone = index < done;
                  final isLocked = index > done;

                  return _LevelTile(
                    number: index + 1,
                    isDone: isDone,
                    onTap: isLocked ? null : () => _openLevel(index),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Само задание с вариантами ответа (КП 9.3).
  ///
  /// Лист короче и ниже (U-33, макет 06.12, вариант А «Лист ниже, мишка
  /// виден»): плитки ниже, отступы плотнее — лист с заданием начинается под
  /// подбородком мишки на 375×667, 430×932 и планшете. Высота строки под
  /// плитками («Почти!…» / «★ Верно!») занята всегда — плитки не прыгают,
  /// когда она появляется.
  Widget _buildQuiz(BuildContext context, _EduCategory category, int level) {
    final task = category.levels[level][_taskIndex];
    final answered = _answered;
    final theme = Theme.of(context);
    final l10n = context.l10n;

    // Высота плитки по высоте экрана: 375×667 — 44, 430×932 — 50, планшет
    // (в своих уменьшенных точках, см. TabletScale) — 52, как на макете.
    final tileH = (MediaQuery.sizeOf(context).height * 0.054).clamp(44.0, 52.0);
    final tileGap = tileH < 48 ? 6.0 : 8.0;
    // После второй ошибки в задании верная плитка мягко светится.
    final hint = answered == null && _misses >= 2;

    final Widget note;
    if (answered != null) {
      note = _RightNote(
        key: const ValueKey('right'),
        text: l10n.learnQuizRightNote,
      );
    } else if (_wrong.isNotEmpty) {
      note = _Note(
        key: const ValueKey('wrong'),
        l10n.learnQuizWrongNote,
        isError: true,
      );
    } else {
      note = const SizedBox.shrink(key: ValueKey('none'));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHead(
          title: l10n.learnQuizTitle(category.title, level + 1),
          coins: widget.game.coins,
          onBack: _closeLevel,
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(
              AppDimens.pagePadding,
              0,
              AppDimens.pagePadding,
              14 + _bottomInset(context),
            ),
            children: [
              // Сколько заданий уровня пройдено. Без этой полоски уровень
              // из десяти вопросов выглядит бесконечным: ответил верно, а
              // экран будто не изменился.
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
                child: Row(
                  children: [
                    for (var i = 0; i < eduTasksPerLevel; i++) ...[
                      Expanded(
                        child: AnimatedContainer(
                          duration: _kFade,
                          height: 4,
                          decoration: BoxDecoration(
                            color: i < _taskIndex
                                ? AppColors.sage
                                : i == _taskIndex
                                ? AppColors.sageSoft
                                : AppColors.outline,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      if (i < eduTasksPerLevel - 1) const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
              // Следующее задание проявляется, а не подменяется скачком.
              AnimatedSwitcher(
                duration: _kFade,
                child: Column(
                  key: ValueKey(_taskIndex),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.learnTaskProgress(_taskIndex + 1, eduTasksPerLevel),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
                      child: Text(
                        task.question(context.language),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: task.options.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: tileGap,
                        crossAxisSpacing: tileGap,
                        // Высота фиксированная: варианты — одиночные эмодзи
                        // или цифры, пропорция под них подстраивалась бы
                        // вхолостую.
                        mainAxisExtent: tileH,
                      ),
                      itemBuilder: (context, index) {
                        return _AnswerTile(
                          label: task.options[index],
                          isCorrect: answered == index,
                          isDimmed: _wrong.contains(index),
                          glows: hint && index == task.correct,
                          onTap: () => _answer(category, task, index),
                        );
                      },
                    ),
                  ],
                ),
              ),
              // Под плитками — подсказка после неверного ответа (КП 9.3:
              // «подсказка и повтор без штрафа») или «★ Верно!». Строки из
              // ТЗ «Верный ответ — анимация радости и награда» здесь больше
              // нет (заказчик 05.12): игроку незачем читать задание
              // разработчику.
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: AnimatedSwitcher(duration: _kFade, child: note),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Шапка экрана: «назад», заголовок по центру, кошелёк справа.
///
/// Своя, а не [AppBar]: в макете это лист поверх комнаты. Кошелёк тут есть
/// (в прототипе обучение открывалось с кошельком), потому что уровень приносит
/// монеты по КП 9.5 — баланс должен меняться на глазах.
class _SheetHead extends StatelessWidget {
  const _SheetHead({
    required this.title,
    required this.coins,
    required this.onBack,
  });

  final String title;
  final int coins;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDimens.pagePadding,
        8,
        AppDimens.pagePadding,
        10,
      ),
      child: Row(
        children: [
          _BackButton(onTap: onBack),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          _CoinPill(coins: coins),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: const CircleBorder(side: BorderSide(color: AppColors.outline)),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: const SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            Icons.chevron_left,
            size: 22,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Кошелёк в шапке (КП 11.1).
class _CoinPill extends StatelessWidget {
  const _CoinPill({required this.coins});

  final int coins;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 13,
            height: 13,
            // Иконки монеты в макете нет, есть кружок фирменного цвета.
            decoration: const BoxDecoration(
              color: AppColors.coin,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '$coins',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Строка категории: эмодзи, название, «10 уровней» и прогресс N/10.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.done,
    required this.stage,
    required this.onTap,
    this.girl = false,
  });

  final _EduCategory category;
  final int done;

  /// Девочка — стадия замка в женском роде (U-14).
  final bool girl;

  /// Стадия питомца: от неё зависит, открыта ли категория.
  final BearStage stage;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final unlocked = category.isUnlockedAt(stage);

    return Material(
      color: unlocked ? AppColors.surface : AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: InkWell(
        // Закрытая категория всё равно нажимается — и объясняет, когда
        // откроется. Плитка, которая молча не реагирует, читается как
        // поломка, а не как «пока рано».
        onTap: unlocked ? onTap : () => _explainLock(context),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Opacity(
                opacity: unlocked ? 1 : 0.45,
                child: Text(
                  category.emoji,
                  style: const TextStyle(fontSize: 24),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      category.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: unlocked
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unlocked
                          ? l10n.learnLevelsCount(_levelsPerCategory)
                          : l10n.learnCatLocked(
                              stageTitle(l10n, category.minStage, girl: girl),
                            ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (unlocked)
                Text(
                  '$done/$_levelsPerCategory',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.sageDark,
                  ),
                )
              else
                const Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _explainLock(BuildContext context) {
    final l10n = context.l10n;
    showTopToast(
      context,
      l10n.learnCatLocked(stageTitle(l10n, category.minStage, girl: girl)),
    );
  }
}

/// Плитка уровня в сетке.
///
/// Три звезды у пройденного — ЗАГЛУШКА: КП 9.2 говорит про «счёт звёзд», но по
/// каким условиям даётся одна, две или три, нигде не сказано, и в прототипе
/// звёзд всегда три. Когда правило появится, меняется только эта плитка.
class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.number,
    required this.isDone,
    required this.onTap,
  });

  final int number;
  final bool isDone;

  /// `null` — уровень ещё закрыт.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Material(
        color: isDone ? AppColors.sageSoft : AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimens.radiusChip),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppDimens.radiusChip),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppDimens.radiusChip),
              border: Border.all(
                color: isDone ? AppColors.sage : AppColors.outline,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$number',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (isDone)
                  const Text(
                    '★★★',
                    style: TextStyle(
                      fontSize: 9,
                      height: 1.2,
                      letterSpacing: -1,
                      color: AppColors.coin,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Вариант ответа: крупная кнопка с эмодзи или короткой строкой.
///
/// Состояния — по макету 06.12 (U-33, вариант А): неверный гаснет, верный
/// зеленеет, после второй ошибки верный мягко светится. Переходы — 250 мс.
class _AnswerTile extends StatelessWidget {
  const _AnswerTile({
    required this.label,
    required this.isCorrect,
    required this.isDimmed,
    required this.glows,
    required this.onTap,
  });

  final String label;

  /// Тапнули по этому варианту, и он верный — зелёная заливка.
  final bool isCorrect;

  /// Тапнули по этому варианту, и он неверный — плитка гаснет и остаётся
  /// погасшей до следующего задания: это подсказка, а не штраф (КП 9.3).
  final bool isDimmed;

  /// Вторая ошибка в задании — верный вариант мягко светится (подсказка).
  final bool glows;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppDimens.radiusCard);
    final marked = isCorrect || glows;
    return AnimatedContainer(
      duration: _kFade,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: isCorrect
            ? AppColors.sageSoft
            : isDimmed
            ? AppColors.surfaceMuted
            : AppColors.surface,
        borderRadius: radius,
        border: Border.all(
          color: marked ? AppColors.sage : AppColors.outline,
          width: marked ? 2 : 1,
        ),
        boxShadow: glows
            ? [
                BoxShadow(
                  color: AppColors.sage.withValues(alpha: 0.55),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Center(
            child: AnimatedOpacity(
              duration: _kFade,
              opacity: isDimmed ? 0.4 : 1,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «★ Верно!» под плитками после верного ответа (U-33, макет 06.12).
/// Звезда — только знак: монеты, как и раньше, за весь уровень (КП 9.5).
class _RightNote extends StatelessWidget {
  const _RightNote({super.key, required this.text});

  final String text;

  /// Зелёный строки «Верно!» на макете — темнее [AppColors.sageDark], чтобы
  /// читался на светлом листе.
  static const Color _green = Color(0xFF588C50);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 20, color: AppColors.coin),
          const SizedBox(width: 4),
          Text(
            text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: _green,
            ),
          ),
        ],
      ),
    );
  }
}

/// Пояснение под списком: подсказка после неверного ответа и правила
/// взрослых уровней. Только то, что нужно игроку, — без пересказа ТЗ.
class _Note extends StatelessWidget {
  const _Note(this.text, {super.key, this.isError = false});

  final String text;
  final bool isError;

  /// Подсказка после ошибки — тёплым коричневым, как на макете 06.12
  /// (U-33): не тревожный розовый, ошибка здесь не наказание.
  static const Color _hint = Color(0xFFB0785A);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final text = Text(
      this.text,
      style: (isError ? theme.labelMedium : theme.labelSmall)?.copyWith(
        color: isError ? _hint : AppColors.textSecondary,
        height: 1.5,
        // Подсказка задания — одной строкой на 375 точках, как на макете.
        letterSpacing: isError ? 0 : null,
      ),
    );
    // Подсказка задания — слева, по краю плиток, как на макете.
    if (isError) return Align(alignment: Alignment.centerLeft, child: text);
    return text;
  }
}

/// Вариант ответа на вопрос «кто будет играть».
class _AgeOption extends StatelessWidget {
  const _AgeOption({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppDimens.radiusCard),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppDimens.radiusCard),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 26)),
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
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Строка взрослой категории: как детская, но с подзаголовком-описанием.
class _AdultCategoryTile extends StatelessWidget {
  const _AdultCategoryTile({
    required this.category,
    required this.done,
    required this.onTap,
  });

  final _AdultCategory category;
  final int done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: AppColors.surface,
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
              Text(category.emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      category.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$done/$_levelsPerCategory',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.sageDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
