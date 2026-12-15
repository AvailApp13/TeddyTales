import 'package:flutter/material.dart';

import '../bear/bear_controller.dart';
import '../theme/app_colors.dart';

/// ⚠ ПРОВЕРОЧНАЯ ПАНЕЛЬ ПОКАЗАТЕЛЕЙ — снять перед публикацией вместе с
/// лентой эмоций (заказчик 27.09: «живой мишка»). Кнопки опускают
/// показатель на [step] на месте, минуя сервер, «Всё 100 %» поднимает все
/// четыре до 100 — так видно, когда мишка голодный, сонный, грязнуля,
/// скучает. Следующий уход, ушедший на сервер, вернёт его значения.
///
/// Заказчик 15.12 (снимок из TestFlight, п. 22 `docs/plan-2026-12-12.md`):
/// по −15 % за нажатие и одна кнопка «всё на 100 %»; столбиком справа,
/// ниже полки — место с его обводки (макет `22-1-stats-panel-mock.jpg`).
/// Порядок и цвета — как у колец наверху: игра, еда, гигиена, сон. До 15.12:
/// с 10.10 спрятана, строкой над лентой, по −25.
class StatsTestPanel extends StatelessWidget {
  const StatsTestPanel({super.key, required this.controller});

  final BearController controller;

  /// На сколько опускает одно нажатие, процентов.
  static const double step = 15;

  /// Высота кнопки и промежуток между кнопками.
  static const double buttonHeight = 22;
  static const double gap = 6;

  /// Высота столбика без уменьшения.
  static const double height = 5 * buttonHeight + 4 * gap;

  @override
  Widget build(BuildContext context) {
    Widget down(String name, Color color, VoidCallback onTap) =>
        _Btn(label: '$name −${step.round()}%', ring: color, onTap: onTap);
    return Column(
      key: const ValueKey('stats-test-panel'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        down(
          'Игра',
          AppColors.statPlay,
          () => controller.nudgeStats(play: -step),
        ),
        down(
          'Еда',
          AppColors.statFood,
          () => controller.nudgeStats(food: -step),
        ),
        down(
          'Гигиена',
          AppColors.statHygiene,
          () => controller.nudgeStats(hygiene: -step),
        ),
        down(
          'Сон',
          AppColors.statSleep,
          () => controller.nudgeStats(sleep: -step),
        ),
        _Btn(
          label: 'Всё 100%',
          onTap: () => controller.nudgeStats(
            food: 100,
            sleep: 100,
            hygiene: 100,
            play: 100,
          ),
        ),
      ],
    );
  }
}

/// Кнопка панели: с кольцом цвета показателя слева, без кольца — зелёная
/// «Всё 100 %».
class _Btn extends StatelessWidget {
  const _Btn({required this.label, required this.onTap, this.ring});

  final String label;
  final VoidCallback onTap;
  final Color? ring;

  static const Color _all = Color(0xFF629E70);

  @override
  Widget build(BuildContext context) {
    final ring = this.ring;
    return GestureDetector(
      key: ValueKey('stats-test-$label'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: StatsTestPanel.buttonHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: ring == null ? _all : Colors.white.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(StatsTestPanel.buttonHeight / 2),
          border: Border.all(
            color: ring == null
                ? Colors.white.withValues(alpha: 0.8)
                : const Color(0x2E000000),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: ring == null
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            if (ring != null) ...[
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ring, width: 2.4),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: ring == null ? Colors.white : const Color(0xFF3B2A1E),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
