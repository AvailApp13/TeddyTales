import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Подсказка от характера на кухне (КП 8.1): реплика мишки о еде в
/// плашке того же вида, что кнопки под ней.
///
/// До трёх строк (тест 06.12, U-36): при двух строках примерно половина
/// английских подсказок обрезалась многоточием («…I want a big plate of
/// pas…»). Решение заказчика — разрешить третью строку, тексты не менять.
/// Плашка стоит над кнопками кухни и растёт вверх.
class KitchenHint extends StatelessWidget {
  const KitchenHint({super.key, required this.text});

  final String text;

  /// Сколько строк помещается в плашку.
  static const int maxLines = 3;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimens.radiusPill),
        elevation: 3,
        shadowColor: AppColors.textPrimary.withValues(alpha: 0.3),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🧸', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  text,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
