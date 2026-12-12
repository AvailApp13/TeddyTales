import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_colors.dart';
import 'glass_panel.dart';

/// Раздел открывается листом поверх комнаты, а не отдельным экраном.
///
/// Решение заказчика 20.09: «с выпадающими окнами на самом экране». Разница
/// не косметическая. Полноэкранный переход уводит от питомца — человек
/// перестаёт его видеть, и возвращение читается как «выйти обратно». Лист
/// оставляет комнату на месте: магазин выезжает снизу, мишка виден над ним,
/// и покупка происходит при нём, а не вместо него.
///
/// Высота — доля экрана, а не содержимого: полоска комнаты сверху должна
/// оставаться всегда, иначе лист ничем не отличается от экрана.
///
/// [fitContent] — лист высотой по содержимому (не выше [heightFactor]),
/// комната над ним не затемнена: так открыто обучение — см. [_showFitSheet].
/// [onHeight] (только с [fitContent]) — высота листа после каждой её смены:
/// по ней комната приподнимается, чтобы мишка был над листом.
Future<T?> showSectionSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double heightFactor = 0.88,
  bool fitContent = false,
  ValueChanged<double>? onHeight,
}) {
  assert(
    onHeight == null || fitContent,
    'высоту сообщает только лист по содержимому',
  );
  if (fitContent) {
    return _showFitSheet<T>(
      context: context,
      builder: builder,
      heightFactor: heightFactor,
      onHeight: onHeight,
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Во всю ширину (планшеты, 01.12): лист шириной 640 оставлял по бокам
    // обрезки ленты эмоций и половину лапы. Раздел внутри — прежней
    // колонкой. Телефон у́же 640 — на нём ничего не меняется.
    constraints: const BoxConstraints(),
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.textPrimary.withValues(alpha: 0.32),
    builder: (context) => FractionallySizedBox(
      heightFactor: heightFactor,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          child: Column(
            children: [
              // Полоска-ручка: знак, что лист тянется вниз и закрывается
              // жестом, а не только кнопкой.
              Container(
                width: 46,
                height: 5,
                margin: const EdgeInsets.only(top: 10, bottom: 2),
                decoration: BoxDecoration(
                  color: AppColors.outline,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kWideColumn),
                    child: SizedBox.expand(child: Builder(builder: builder)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Лист высотой по содержимому, прижатый к низу (U-33, макет 06.12,
/// вариант А «Лист ниже, мишка виден»): урок обучения начинается под
/// подбородком мишки — мишка над листом виден весь урок и радуется
/// верному ответу. Комната не затемняется; лист отделяет от неё мягкая
/// тень над краем, как на макете. Выше [heightFactor] экрана лист не
/// растёт — дальше содержимое листается внутри.
///
/// Высота меняется вместе с содержимым (список категорий → уровни →
/// задание): плавность — забота раздела ([AnimatedSize] в нём), здесь
/// только рамка. Каждую новую высоту получает [onHeight].
///
/// Касание комнаты над листом лист не закрывает (проверка U-33, 06.12):
/// комната не затемнена и выглядит живой, ребёнок трогает мишку — а лист
/// молча закрывался и сбрасывал начатый уровень. Закрывают лист стрелка
/// «назад» и свайп вниз; Escape на клавиатуре, как и прежде, — шаг назад,
/// как стрелка. Сама комната под листом касаний по-прежнему не получает
/// (отвечать мишке на касание во время урока — вопрос заказчику).
Future<T?> _showFitSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required double heightFactor,
  ValueChanged<double>? onHeight,
}) {
  const radius = BorderRadius.vertical(top: Radius.circular(30));
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    constraints: const BoxConstraints(),
    backgroundColor: Colors.transparent,
    barrierColor: Colors.transparent,
    // Escape маршрут ловит, только когда лист закрывается касанием мимо:
    // здесь шаг назад по Escape — свой (фокус внутри листа).
    builder: (context) => Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) => Navigator.maybePop(context),
        ),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, c) => ConstrainedBox(
            constraints: BoxConstraints(maxHeight: c.maxHeight * heightFactor),
            child: _HeightReport(
              onHeight: onHeight,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x2E3C2814),
                      blurRadius: 18,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Полоска-ручка — как у обычного листа.
                      Container(
                        width: 46,
                        height: 5,
                        margin: const EdgeInsets.only(top: 10, bottom: 2),
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      Flexible(
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: kWideColumn,
                            ),
                            child: Builder(builder: builder),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Сообщает высоту листа после раскладки, только когда она изменилась —
/// не посреди раскладки, а следующим кадром. [onHeight] `null` — молчит.
class _HeightReport extends SingleChildRenderObjectWidget {
  const _HeightReport({required this.onHeight, required super.child});

  final ValueChanged<double>? onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReport(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReport renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderHeightReport extends RenderProxyBox {
  _RenderHeightReport(this.onHeight);

  ValueChanged<double>? onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (onHeight == null || height == _reported) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight?.call(height);
    });
  }
}
