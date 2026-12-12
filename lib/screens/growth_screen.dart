import 'package:flutter/material.dart';

import '../bear/bear.dart';
import '../l10n/l10n.dart';
import '../l10n/sections_l10n.dart';
import '../l10n/size_l10n.dart';
import '../game/pet_profile.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_panel.dart';
import '../theme/app_theme.dart';
import '../widgets/top_toast.dart';

/// Экран «Рост и развитие» — пять стадий взросления (КП 5).
///
/// Список показывает всю дорогу целиком, а не только текущий шаг: КП 3.5
/// требует показывать закрытое, а не прятать, и по стадиям это особенно важно —
/// пользователю обещают вырастить питомца за две недели, значит он должен
/// видеть, сколько ещё впереди.
///
/// Названия и длительности взяты из таблицы КП 5 и совпадают с [BearStage],
/// то есть с входом `stage` рига (раздел 6 ТЗ аниматора). На макете и то и
/// другое другое — расхождение разобрано в `docs/design-review.md`, пункт 2, и
/// вынесено подписью внизу экрана, чтобы оно не потерялось.
///
/// **ЗАГЛУШКА:** кнопка «Повзрослеть» переводит стадию вручную. По КП 5.6 и 5.7
/// момент взросления считает сервер (скорость зависит от общего ухода,
/// длительности настраиваются с панели), и клиент только принимает событие.
/// Пока сервера нет, кнопка заменяет его — как и в принятом прототипе.
class GrowthScreen extends StatelessWidget {
  const GrowthScreen({super.key, required this.controller, this.profile});

  /// Карточка мишки — ради роста и веса при рождении, от которых считается
  /// текущий размер по стадии (КП 2.2, решение заказчика 25.09). `null` —
  /// строки о размере нет.
  final PetProfile? profile;

  /// Тот же контроллер, что и на главной: экран читает из него текущую стадию
  /// и через него же взрослеет, чтобы риг получил `trg_stage_up` до смены
  /// значения `stage` (раздел 8.2 ТЗ аниматора).
  final BearController controller;

  /// Длительности из таблицы КП 5, строка в строку с прототипом.
  ///
  /// Хранятся здесь, а не в [BearStage]: это цифры коммерческого предложения,
  /// они настраиваются с сервера (КП 5.6), а перечисление описывает контракт с
  /// ригом и меняться от настроек не должно.
  static String _durationOf(AppLocalizations l10n, BearStage stage) =>
      switch (stage) {
        BearStage.newborn => l10n.growthDurationNewborn,
        BearStage.crawling => l10n.growthDurationCrawling,
        BearStage.firstSteps => l10n.growthDurationFirstSteps,
        BearStage.growing => l10n.growthDurationGrowing,
        BearStage.adult => l10n.growthDurationAdult,
      };

  /// Значок стадии — в одном стиле со значками меню лапы (заказчик 06.12,
  /// тест U-60): круглые иконки Material в белом кружке с каймой. До 06.12
  /// здесь были эмодзи из прототипа (🐣 🐻 🚶 🧸 🎓) — разного стиля, а
  /// шагающий человечек и шапочка выпускника для мишки чужие.
  static IconData iconOf(BearStage stage) => switch (stage) {
    // кроватка — новорождённый
    BearStage.newborn => Icons.crib_rounded,
    // малыш
    BearStage.crawling => Icons.child_care_rounded,
    // следы лапок — первые шаги
    BearStage.firstSteps => Icons.pets_rounded,
    // игрушки — подрастает и играет
    BearStage.growing => Icons.toys_rounded,
    // звёздочка — вырос
    BearStage.adult => Icons.star_rounded,
  };

  void _growUp(BuildContext context) {
    // growUp сам возвращает false для взрослого — кнопка в этом состоянии уже
    // погашена, но проверку не убираем: она дешевле, чем ложный тост.
    if (!controller.growUp()) return;

    showTopToast(
      context,
      context.l10n.growthNewStage(
        stageTitle(
          context.l10n,
          controller.state.stage,
          girl: controller.state.skin == BearSkin.girl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final l10n = context.l10n;
            final stage = controller.state.stage;
            final isAdult = stage == BearStage.adult;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassScreenHeader(title: l10n.growthTitle),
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
                        for (final item in BearStage.values) ...[
                          _StageRow(
                            stage: item,
                            current: stage,
                            girl: controller.state.skin == BearSkin.girl,
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (profile case final p?)
                          if (p.birthHeightCm != null && p.birthWeightG != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                              child: Text(
                                key: const ValueKey('growth-size'),
                                l10n.growthSizeNow(
                                  formatCm(context, p.heightAt(stage)!),
                                  formatG(p.weightAt(stage)!),
                                  formatCm(context, p.birthHeightCm!),
                                  formatG(p.birthWeightG!),
                                ),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: AppColors.textPrimary,
                                      height: 1.5,
                                    ),
                              ),
                            ),
                        const SizedBox(height: 2),
                        FilledButton(
                          // Взрослому расти некуда: кнопка гаснет, но остаётся
                          // на месте и объясняет, почему не работает.
                          onPressed: isAdult ? null : () => _growUp(context),
                          style: FilledButton.styleFrom(
                            // Погашенная кнопка остаётся зелёной, просто
                            // бледной: серый «выключенный» вид из темы Material
                            // читается как поломка, а не как «уже вырос».
                            disabledBackgroundColor: AppColors.sage.withValues(
                              alpha: 0.45,
                            ),
                            disabledForegroundColor: Colors.white.withValues(
                              alpha: 0.45,
                            ),
                          ),
                          child: Text(
                            // В прототипе к надписи было приписано имя триггера
                            // «(trg_stage_up)» — это отладочная пометка для
                            // сверки с ТЗ аниматора, пользователю она не нужна.
                            isAdult
                                ? l10n.growthAlreadyAdult
                                : l10n.growthGrowUp,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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

/// Строка одной стадии: картинка, название с длительностью, отметка справа.
class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.stage,
    required this.current,
    this.girl = false,
  });

  /// Девочка — стадии в женском роде (U-14).
  final bool girl;

  final BearStage stage;

  /// Текущая стадия питомца — по ней считаются и подсветка, и отметки.
  final BearStage current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    // Сравниваем по riveValue, а не по индексу в values: номер стадии — это то
    // же число, которое уходит в риг и которое пользователь видит в подписях
    // вроде «Откроется на стадии 3».
    final isNow = stage == current;
    final isPassed = stage.riveValue < current.riveValue;

    final mark = isPassed
        ? l10n.growthMarkPassed
        : isNow
        ? l10n.growthMarkNow
        : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        // Текущая стадия — единственная заливка на экране: список длинный, и
        // взгляд должен находить «где я» без чтения.
        color: isNow
            ? AppColors.sageSoft.withValues(alpha: 0.85)
            : Colors.white.withValues(alpha: 0.64),
        borderRadius: BorderRadius.circular(AppDimens.radiusCard),
        border: Border.all(color: isNow ? AppColors.sage : AppColors.outline),
      ),
      child: Row(
        children: [
          // Как лепесток меню лапы: белый кружок, кайма, тёмный значок.
          Container(
            key: ValueKey('growth-icon-${stage.name}'),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.outline, width: 2),
            ),
            child: Icon(
              GrowthScreen.iconOf(stage),
              size: 21,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  stageTitle(context.l10n, stage, girl: girl),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  GrowthScreen._durationOf(l10n, stage),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (mark.isNotEmpty)
            Text(
              mark,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.sageDark,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}
