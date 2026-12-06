import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import 'glass_panel.dart';
import 'paw_zone.dart';
import 'tablet_scale.dart';

/// Выбор времени будильника «проснёмся вместе». Заказчик 22.09: «скролл,
/// как на айфоне»; 26.09: не лист снизу, а компактное окно из матового
/// стекла прямо на одеяле, кнопки — в стиле главного экрана.
///
/// Формат времени пока 24-часовой для всех: к региону привяжем при
/// регистрации, это отдельное решение заказчика. Возвращает выбранное
/// время или `null`, если закрыли без «Готово».
///
/// Окно лапу не задевает (тест 06.12, U-28: на маленьком телефоне низ окна
/// и «Готово» лежали на лапе): где места мало, барабан ниже, а окно чуть
/// выше — ровно настолько, чтобы его низ был над лапой ([AlarmPlace]).
Future<TimeOfDay?> showAlarmSheet({
  required BuildContext context,
  required TimeOfDay initial,
}) {
  final screen = MediaQuery.sizeOf(context);
  final place = AlarmPlace.of(
    screen: screen,
    padding: MediaQuery.paddingOf(context),
    lift: TabletScale.bottomLift(context),
    header: AlarmPanelSize.header(
      context.l10n.bedroomAlarmHelp,
      panelWidth: math.min(AlarmPanelSize.width, screen.width - 32),
      textScaler: MediaQuery.textScalerOf(context),
    ),
  );
  return showGlassPanel<TimeOfDay>(
    context: context,
    // На одеяле, под мишкой.
    center: Offset(0.5, place.centerY),
    width: AlarmPanelSize.width,
    builder: (context) => _AlarmPanel(initial: initial, compact: place.compact),
  );
}

/// Где встаёт окно будильника и какой высоты барабан.
class AlarmPlace {
  const AlarmPlace({required this.centerY, required this.compact});

  /// Где центр окна, в долях высоты безопасной зоны.
  final double centerY;

  /// Барабан ниже ([AlarmPanelSize.wheelCompact]): на маленьком экране окно
  /// в полную высоту легло бы на лапу или закрыло бы мишку.
  final bool compact;

  /// Как всегда — на одеяле, под мишкой.
  static const double usualCenter = 0.71;

  /// Место окна на экране [screen] с безопасными полями [padding]; [lift] —
  /// подъём лапы над панелью навигации планшета; [header] — высота строки
  /// заголовка ([AlarmPanelSize.header]). Окно раскладывается внутри
  /// безопасной зоны ([showGlassPanel]), лапа стоит от низа экрана.
  factory AlarmPlace.of({
    required Size screen,
    EdgeInsets padding = EdgeInsets.zero,
    double lift = 0,
    double header = AlarmPanelSize.headerMin,
  }) {
    final height = screen.height - padding.vertical;
    if (height <= 0) {
      return const AlarmPlace(centerY: usualCenter, compact: false);
    }
    // Низ окна — не ниже верха лапы с зазором (в точках безопасной зоны).
    final floor =
        PawZone.rect(screen, lift: lift).top - PawZone.gap - padding.top;
    final usual = usualCenter * height;
    final full = AlarmPanelSize.height(header: header, compact: false);
    if (usual + full / 2 <= floor) {
      return const AlarmPlace(centerY: usualCenter, compact: false);
    }
    final compact = AlarmPanelSize.height(header: header, compact: true);
    final y = math.min(usual, floor - compact / 2);
    return AlarmPlace(centerY: y / height, compact: true);
  }
}

/// Размеры окна будильника: стеклянные поля и рамка, заголовок, барабан,
/// кнопки.
abstract final class AlarmPanelSize {
  /// Ширина окна (на узком экране — по экрану без полей 16).
  static const double width = 292;

  /// Поля стекла ([GlassPanel]: 14 сверху, 16 снизу, 16 по бокам) и его
  /// рамка 1,2.
  static const double _padTop = 14;
  static const double _padBottom = 16;
  static const double _padSide = 16;
  static const double _border = 1.2;

  /// Строка заголовка — не ниже кружка с будильником.
  static const double headerMin = 34;

  /// Кружок с будильником и отступ до текста.
  static const double _badge = 34 + 10;

  /// Кнопки «Отмена» и «Готово» ([GlassButton]).
  static const double _buttons = 46;

  /// Барабан в полную высоту: видны три строки.
  static const double wheel = 132;

  /// Барабан маленького экрана: выбранная строка и края соседних.
  static const double wheelCompact = 104;

  /// Отступы между заголовком, барабаном и кнопками.
  static const double gapAbove = 10;
  static const double gapBelow = 12;
  static const double gapAboveCompact = 8;
  static const double gapBelowCompact = 10;

  /// Высота строки заголовка с текстом [text] в окне шириной [panelWidth]:
  /// длинный текст переносится на вторую строку.
  static double header(
    String text, {
    double panelWidth = width,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: glassText(17, 800)),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: panelWidth - 2 * (_padSide + _border) - _badge);
    final height = painter.height;
    painter.dispose();
    return math.max(headerMin, height);
  }

  /// Высота всего окна.
  static double height({required double header, required bool compact}) =>
      2 * _border +
      _padTop +
      header +
      (compact ? gapAboveCompact : gapAbove) +
      (compact ? wheelCompact : wheel) +
      (compact ? gapBelowCompact : gapBelow) +
      _buttons +
      _padBottom;
}

class _AlarmPanel extends StatefulWidget {
  const _AlarmPanel({required this.initial, this.compact = false});

  final TimeOfDay initial;

  /// Маленький экран — барабан ниже ([AlarmPlace]).
  final bool compact;

  @override
  State<_AlarmPanel> createState() => _AlarmPanelState();
}

class _AlarmPanelState extends State<_AlarmPanel> {
  static const _step = 5;
  late int _hour = widget.initial.hour;
  late int _minute = widget.initial.minute - widget.initial.minute % _step;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // Кружок как у колец ухода: белый, лиловая иконка сна.
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.statSleep, width: 3),
              ),
              child: const Icon(
                Icons.alarm_rounded,
                size: 18,
                color: Color(0xFF7D76B4),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.bedroomAlarmHelp,
                style: glassText(17, 800, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
        SizedBox(
          height: widget.compact
              ? AlarmPanelSize.gapAboveCompact
              : AlarmPanelSize.gapAbove,
        ),
        SizedBox(
          height: widget.compact
              ? AlarmPanelSize.wheelCompact
              : AlarmPanelSize.wheel,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Выбранная строка — белая капсула, как кнопки сцены.
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.textPrimary.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Wheel(
                    key: const ValueKey('alarm-hours'),
                    count: 24,
                    initial: _hour,
                    label: (i) => i.toString().padLeft(2, '0'),
                    onChanged: (i) => _hour = i,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      ':',
                      style: glassText(30, 900, color: AppColors.textPrimary),
                    ),
                  ),
                  _Wheel(
                    key: const ValueKey('alarm-minutes'),
                    count: 60 ~/ _step,
                    initial: _minute ~/ _step,
                    label: (i) => (i * _step).toString().padLeft(2, '0'),
                    onChanged: (i) => _minute = i * _step,
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          height: widget.compact
              ? AlarmPanelSize.gapBelowCompact
              : AlarmPanelSize.gapBelow,
        ),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: l10n.commonCancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                key: const ValueKey('alarm-done'),
                label: l10n.bedroomAlarmDone,
                icon: Icons.check_rounded,
                primary: true,
                onPressed: () => Navigator.of(
                  context,
                ).pop(TimeOfDay(hour: _hour, minute: _minute)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Барабан чисел: крутится по кругу, выбранное — крупно в центре.
class _Wheel extends StatelessWidget {
  const _Wheel({
    super.key,
    required this.count,
    required this.initial,
    required this.label,
    required this.onChanged,
  });

  final int count;
  final int initial;
  final String Function(int index) label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 74,
      child: CupertinoPicker.builder(
        itemExtent: 44,
        diameterRatio: 1.3,
        squeeze: 1.05,
        selectionOverlay: const SizedBox.shrink(),
        backgroundColor: Colors.transparent,
        scrollController: FixedExtentScrollController(
          initialItem: count * 50 + initial,
        ),
        onSelectedItemChanged: (i) => onChanged(i % count),
        childCount: count * 100,
        itemBuilder: (context, i) => Center(
          child: Text(
            label(i % count),
            style: glassText(30, 800, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}
