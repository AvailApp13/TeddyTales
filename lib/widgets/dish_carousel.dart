import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../game/food.dart';
import '../theme/app_colors.dart';
import '../l10n/food_l10n.dart';
import '../l10n/l10n.dart';
import 'scene_label.dart';
import 'food_image.dart';

/// Готовые блюда прямо на столе кухни — дугой, с прокруткой по кругу.
///
/// Заказчик 24.09: «при нажатии на „Готовые блюда“ они показываются сразу
/// на столе, без рамки и обводки, под каждым видна цена; прокрутка пальцем
/// влево и вправо по кругу, без стопоров». Уточнение: «паста посередине
/// перед мишкой — на столе; по бокам чуть выше, скролл полукругом; уходящее
/// блюдо уменьшается и поднимается, приходящее увеличивается и садится на
/// стол». Макет и ролик согласованы тем же днём.
///
/// И ещё (24.09): «тарелка перед мишкой закрывает лапки — так не должно
/// быть ни с одним блюдом; каждое блюдо садится плавно и не задевает
/// лапки». Поэтому:
/// - блюдо перед мишкой на 20 % меньше первого размера (заказчик 24.09:
///   «на 15–20 %»), боковые — на 6 %; глубокие миски (каша, суп, йогурт)
///   ещё меньше ([tableFit]). Стоит там же, где в согласованном макете, —
///   не у края стола. Картинки блюд не меняются. В покое ни одно
///   не касается лапок — проверено по маскам картинок
///   (`tool/check_dish_paws.py`);
/// - по пути с края на середину блюдо сначала садится на стол у края и
///   только потом едет к мишке низом;
/// - блюда ([DishPlates]) лежат поверх мишки целиком: на лету миска может
///   пройти по нему — это нормально, но ничем не срезается (заказчик
///   24.09: «никаких масок»). Касания ловит [DishCarousel] поверх всего.
///
/// Положение блюда описывает одно число `s` — где оно относительно центра:
/// 0 — перед мишкой на столе, ±1 — приподнято по бокам, дальше — уходит за
/// край и гаснет. Прокрутка сдвигает все `s` разом ([DishArc.offset]).
///
/// Геометрия — в долях кадра кухни, как у остальных её слоёв
/// (`KitchenScene`): кадр 941 × 1672, задний край стола на 0.6065,
/// передний — на 0.698.
abstract final class DishArcGeometry {
  /// Центр стола по горизонтали и шаг до соседнего места.
  static const double centerX = 0.5;
  static const double step = 0.276;

  /// Донышко: перед мишкой — на столе, там же, где в согласованном макете;
  /// по бокам — приподнято. Заказчик 24.09: «не убирать на край стола —
  /// поменять размер».
  static const double centerBottom = 0.6754;
  static const double sideBottom = 0.6043;

  /// Ширина тарелки перед мишкой и по бокам. Первые были 0.261 и 0.168;
  /// заказчик 24.09 попросил сначала на 5–7 % меньше, потом центральное —
  /// на 15–20 %: оно закрывало лапки. Центральное — на 20 %.
  static const double centerWidth = 0.209;
  static const double sideWidth = 0.158;

  /// Высокие миски уже тарелок: при общей ширине их край заходил бы на
  /// лапки. Доли подобраны по маскам с запасом 4 px кадра. Мясное и
  /// овощное блюда готовки (24.09) проверены тем же скриптом — им доля не
  /// нужна.
  static const Map<String, double> tableFit = {'porridge': 0.92, 'soup': 0.85};

  /// С какой доли пути к краю блюдо начинает подниматься. До неё оно едет
  /// по столу — ниже лапок.
  static const double liftFrom = 0.55;

  /// Плоскость стола, на которую падает тень парящего блюда.
  static const double tableShadowY = 0.673;

  /// Наклон бокового блюда к центру, радианы (≈6°).
  static const double sideTilt = 0.105;

  /// Полоса, где ловятся свайпы и касания: от верха парящих блюд до
  /// свисающей скатерти. Выше и ниже касания уходят мишке.
  static const double bandTop = 0.50;
  static const double bandBottom = 0.78;

  /// Где стоит блюдо [dishId] при положении [s] в кадре размера [size]:
  /// квадрат, картинка в нём прижата к низу.
  static Rect plate(String dishId, double s, Size size) =>
      _Placed.at(0, s, size, tableFit[dishId] ?? 1).rect;

  /// Положение блюда [index] на дуге при сдвиге [offset] — по кругу, без
  /// краёв: после последнего снова первое.
  static double slot(int index, double offset, int count) {
    final raw = index - offset;
    final half = count / 2;
    return ((raw + half) % count + count) % count - half;
  }
}

/// Сдвиг дуги: общий для блюд в сцене и для слоя касаний.
class DishArc extends ChangeNotifier {
  DishArc({required int count, int initial = 0})
    : _count = count,
      _offset = initial.toDouble();

  int _count;
  double _offset;

  /// Сколько блюд на дуге. Меняется: съеденное блюдо уходит со стола до
  /// следующего голода (заказчик 24.09).
  int get count => _count;

  /// Дуга стала из [count] блюд, перед мишкой — [current].
  void reset({required int count, required int current}) {
    _count = count;
    _offset = current.toDouble();
    notifyListeners();
  }

  double get offset => _offset;
  set offset(double value) {
    if (value == _offset) return;
    _offset = value;
    notifyListeners();
  }

  /// Пустое место на месте съеденного блюда: 1 — блюда справа ещё стоят
  /// там, где стояли, 0 — съехали влево и закрыли его.
  double get gap => _gap;
  double _gap = 0;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    notifyListeners();
  }

  /// Блюдо перед мишкой.
  int get current => count == 0 ? 0 : (_offset.round() % count + count) % count;

  /// Все блюда на своих местах: ближние к центру — первыми.
  List<_Placed> _placed(List<TablePlate> dishes, Size size, {double? at}) {
    final offset = at ?? _offset;
    final count = dishes.length;
    // Пока пустое место не закрылось, блюда от центра и правее стоят на
    // шаг дальше — там, где были до того, как съели центральное.
    double slot(int i) {
      final s = DishArcGeometry.slot(i, offset, count);
      return _gap > 0 && s > -0.5 ? s + _gap : s;
    }

    final placed = [
      for (var i = 0; i < count; i++)
        _Placed.at(
          i,
          slot(i),
          size,
          DishArcGeometry.tableFit[dishes[i].id] ?? 1,
        ),
    ]..removeWhere((p) => p.alpha <= 0.01);
    placed.sort((a, b) => a.s.abs().compareTo(b.s.abs()));
    return placed;
  }
}

/// Что написано на табло под тарелкой: название, описание потише, число
/// с монеткой (цена блюда или награда за рецепт) и, если это готовка,
/// кружки шагов.
class BoardText {
  const BoardText({
    required this.name,
    this.description = '',
    required this.value,
    this.steps = 0,
    this.done = 0,
    this.favourite = false,
    this.food = '',
  });

  final String name;
  final String description;
  final String value;

  /// Сколько кружков шагов; 0 — кружков нет.
  final int steps;

  /// Сколько закрашено. Дробное — кружок как раз закрашивается.
  final double done;

  /// Любимое блюдо характера (КП 7.4): перед названием — сердечко.
  final bool favourite;

  /// Насколько поднимется «Еда», «+25%» — после цены, со значком вилки
  /// (заказчик 04.10: «сколько стоит и какой процент поднимется»). Пусто —
  /// не показывается.
  final String food;
}

/// Табло для блюда или рецепта [plate].
typedef BoardOf<T> = BoardText Function(AppLocalizations l10n, T plate);

/// Табло готового блюда: «Паста  с томатным соусом  ● 12»; любимое
/// блюдо характера — с сердечком впереди ([favourite] — его id).
BoardText dishBoard(AppLocalizations l10n, Dish dish, {String? favourite}) =>
    BoardText(
      name: dishName(l10n, dish.id),
      description: dishDescription(l10n, dish.id),
      value: '${dish.price}',
      favourite: dish.id == favourite,
      food: '+${dish.foodGain.round()}%',
    );

/// Табло рецепта на дуге: «Сэндвич  3 шага  ● +9» (макет готовки,
/// утверждён заказчиком 24.09).
BoardText recipeBoard(AppLocalizations l10n, Recipe recipe) => BoardText(
  name: recipeName(l10n, recipe.id),
  description: l10n.cookSteps(recipe.steps.length),
  value: '+${recipe.reward}',
);

/// Блюда, тени и табло с ценой — картинка без касаний. Лежит поверх сцены
/// кухни. На той же дуге стоят и рецепты «Приготовить» — тогда на табло
/// вместо цены награда ([board]).
///
/// Появление (заказчик 25.09): тарелки по очереди — от той, что перед
/// мишкой, к краям — опускаются на стол сверху, чуть пружинят, тень под
/// ними вырастает; табло с названием выезжает последним.
class DishPlates<T extends TablePlate> extends StatefulWidget {
  const DishPlates({
    super.key,
    required this.arc,
    required this.dishes,
    this.board,
    this.tag = 'dish',
    this.shown = true,
  });

  final DishArc arc;
  final List<T> dishes;

  /// Что писать на табло. По умолчанию — [dishBoard].
  final BoardOf<T>? board;

  /// Начало ключей виджетов: у блюд — `dish`, у рецептов — `recipe`.
  final String tag;

  /// Блюда на столе. Стало `true` — играется появление.
  final bool shown;

  /// Сколько длится появление целиком.
  static const Duration appearDuration = Duration(milliseconds: 950);

  @override
  State<DishPlates<T>> createState() => _DishPlatesState<T>();
}

class _DishPlatesState<T extends TablePlate> extends State<DishPlates<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _appear = AnimationController(
    vsync: this,
    duration: DishPlates.appearDuration,
    value: widget.shown ? 0 : 1,
  );

  // Доля общего времени: задержка между соседними тарелками и сколько
  // летит одна.
  static const _stagger = 0.11;
  static const _flight = 0.5;

  @override
  void initState() {
    super.initState();
    if (widget.shown) _play();
  }

  @override
  void didUpdateWidget(DishPlates<T> old) {
    super.didUpdateWidget(old);
    if (widget.shown && !old.shown) _play();
  }

  void _play() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
        _appear.value = 1;
      } else {
        _appear.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _appear.dispose();
    super.dispose();
  }

  BoardText _boardOf(AppLocalizations l10n, T plate) =>
      widget.board?.call(l10n, plate) ?? dishBoard(l10n, plate as Dish);

  @override
  Widget build(BuildContext context) {
    final dishes = widget.dishes;
    final tag = widget.tag;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) => ListenableBuilder(
          listenable: Listenable.merge([widget.arc, _appear]),
          builder: (context, _) {
            final size = constraints.biggest;
            final v = _appear.value;
            // Очередь появления: ближние к центру — первыми.
            final order = widget.arc._placed(dishes, size);
            double local(int rank) =>
                ((v - rank * _stagger) / _flight).clamp(0.0, 1.0);
            final placed = [
              for (var r = 0; r < order.length; r++) order[r].shown(local(r)),
            ];
            // Рисуем от дальних к ближним: центральное — поверх соседей.
            final drawn = placed.reversed.toList();
            final board = Curves.easeOutBack.transform(
              ((v - 0.45) / 0.4).clamp(0.0, 1.0),
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Ключи обязательны: блюда появляются и гаснут по краям.
                Positioned.fill(
                  key: ValueKey('$tag-shadows'),
                  child: CustomPaint(painter: _ShadowPainter(drawn)),
                ),
                for (final p in drawn) ...[
                  Positioned.fromRect(
                    key: ValueKey('$tag-slot-${p.index}'),
                    rect: p.rect,
                    child: _Landing(
                      t: p.show,
                      drop: p.rect.height * 0.55,
                      child: Opacity(
                        opacity: p.alpha,
                        child: Transform.rotate(
                          angle: p.tilt,
                          alignment: Alignment.bottomCenter,
                          child: FoodImage(
                            dishes[p.index].image,
                            key: ValueKey('$tag-${dishes[p.index].id}'),
                            emoji: _emojiOf(dishes[p.index]),
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                // Табло на скатерти: название, описание и цена блюда перед
                // мишкой (заказчик 24.09, вариант B — «как подписи комнат»).
                // Появляется последним — когда блюдо уже на столе.
                // Пока место съеденного блюда пустует ([DishArc.gap]),
                // табло следующего не видно: оно выезжает вместе с самим
                // блюдом (тест 06.12, U-55).
                _PriceBoard(
                  key: ValueKey('$tag-price-board'),
                  arc: widget.arc,
                  count: dishes.length,
                  lineOf: (l10n, i) => _boardOf(l10n, dishes[i]),
                  idOf: (i) => '$tag-board-${dishes[i].id}',
                  size: size,
                  appear: board * (1 - widget.arc.gap),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Тарелка опускается на стол: сверху, с прозрачности, чуть сплющивается
/// в момент касания и выпрямляется. [t] 0 → 1.
class _Landing extends StatelessWidget {
  const _Landing({required this.t, required this.drop, required this.child});

  final double t;
  final double drop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (t >= 1) return child;
    // До своей очереди тарелка на месте, но невидима.
    if (t <= 0) return Opacity(opacity: 0, child: child);
    // Падение с разгоном — до 70 % времени, потом касание и пружинка.
    final fall = Curves.easeIn.transform((t / 0.7).clamp(0.0, 1.0));
    final squash = t > 0.7 ? math.sin((t - 0.7) / 0.3 * math.pi) * 0.08 : 0.0;
    return Opacity(
      opacity: (t * 2.5).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -drop * (1 - fall)),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.diagonal3Values(1 + squash, 1 - squash, 1),
          child: child,
        ),
      ),
    );
  }
}

/// Слой касаний поверх кухни: свайп крутит дугу, нажатие на блюдо перед
/// мишкой — покупка, на боковое — подкатить его в центр.
class DishCarousel<T extends TablePlate> extends StatefulWidget {
  const DishCarousel({
    super.key,
    required this.arc,
    required this.dishes,
    required this.onBuy,
    this.onTapElsewhere,
    this.onClose,
    this.closeLabel,
    this.tag = 'dish',
    this.spinTo,
    this.onGapTouch,
  });

  final DishArc arc;
  final List<T> dishes;

  /// Коснулись стола, пока место съеденного блюда ещё пустует
  /// ([DishArc.gap] > 0, мишка ест): касание не выбирает блюдо и не крутит
  /// дугу — следующее блюдо въезжает сразу (тест 06.12, U-55).
  final VoidCallback? onGapTouch;

  /// Блюдо, которое мишка просит (КП 8.1, 7.4): когда тарелки опустились
  /// на стол, дуга плавно проворачивается и ставит его перед мишкой
  /// (заказчик 04.10: «не просто появляется, а проворачивается и
  /// показывает»). `null` — дуга остаётся как есть.
  final String? spinTo;

  /// Нажали на блюдо перед мишкой — мишка ест (на кухне без окна
  /// подтверждения, заказчик 24.09). У рецептов — начать готовку.
  final ValueChanged<T> onBuy;

  /// Крестик под табло — убрать блюда со стола (заказчик 24.09).
  final VoidCallback? onClose;

  /// Подпись крестика для озвучки. По умолчанию «Убрать блюда со стола».
  final String? closeLabel;

  /// Нажали мимо блюд — отдать касание дальше (погладить мишку).
  final VoidCallback? onTapElsewhere;

  /// Начало ключей виджетов: у блюд — `dish`, у рецептов — `recipe`.
  final String tag;

  @override
  State<DishCarousel<T>> createState() => _DishCarouselState<T>();
}

class _DishCarouselState<T extends TablePlate> extends State<DishCarousel<T>>
    with SingleTickerProviderStateMixin {
  // Доводка после свайпа — пружиной. Создаётся сразу, а не лениво:
  // иначе при уходе с кухни без касаний её создавал бы dispose().
  late final AnimationController _snap;
  double _target = 0;

  /// Пружина без отскока (критическое затухание). Заказчик 24.09:
  /// «уменьшить резкость движения». Жёсткость 55 — блюдо доезжает примерно
  /// за 0.7 с, трогается и тормозит плавно, скорость пальца не теряется.
  static final SpringDescription _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 55,
    ratio: 1,
  );

  DishArc get _arc => widget.arc;

  @override
  void initState() {
    super.initState();
    _snap = AnimationController.unbounded(vsync: this)
      ..addListener(() => _arc.offset = _snap.value)
      ..addStatusListener((status) {
        // Пружина останавливается «около» цели — ставим ровно на место.
        if (status == AnimationStatus.completed) _arc.offset = _target;
      });
    if (widget.spinTo != null) {
      // Сначала тарелки садятся на стол и мишка говорит, чего хочет, —
      // потом дуга едет к этому блюду.
      _spinTimer = Timer(
        DishPlates.appearDuration + const Duration(milliseconds: 350),
        _spin,
      );
    }
  }

  Timer? _spinTimer;

  void _spin() {
    if (!mounted) return;
    final index = widget.dishes.indexWhere((d) => d.id == widget.spinTo);
    final count = widget.dishes.length;
    if (index < 0 || count == 0) return;
    // Кратчайшим путём по кругу.
    final from = _arc.offset.roundToDouble();
    var steps = (index - from.toInt()) % count;
    if (steps > count / 2) steps -= count;
    if (steps == 0) return;
    final target = from + steps;
    _target = target;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _arc.offset = target;
      return;
    }
    _snap.value = _arc.offset;
    _snap.animateTo(
      target,
      duration: Duration(
        milliseconds: (450 + 230 * steps.abs()).clamp(600, 1600),
      ),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _spinTimer?.cancel();
    _snap.dispose();
    super.dispose();
  }

  /// Доехать до [target] пружиной, начиная со скорости [velocity]
  /// (блюд в секунду).
  void _springTo(double target, {double velocity = 0}) {
    _target = target;
    _snap.value = _arc.offset;
    _snap.animateWith(
      SpringSimulation(
        _spring,
        _arc.offset,
        target,
        velocity,
        // Остановиться, когда сдвиг уже не виден глазу, а не ждать
        // тысячных долей: хвост пружины иначе тянется лишние полсекунды.
        tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
      ),
    );
  }

  void _onDragUpdate(DragUpdateDetails details, double width) {
    _spinTimer?.cancel();
    if (_arc.gap > 0) {
      widget.onGapTouch?.call();
      return;
    }
    _snap.stop();
    _arc.offset -= details.delta.dx / (width * DishArcGeometry.step);
  }

  void _onDragEnd(DragEndDetails details, double width) {
    if (_arc.gap > 0) return;
    final stepPx = width * DishArcGeometry.step;
    // Скорость пальца в блюдах за секунду: блюдо продолжает движение с ней.
    final velocity = -details.velocity.pixelsPerSecond.dx / stepPx;
    final offset = _arc.offset;
    var target = offset.roundToDouble();
    // Бросок пальцем докручивает на одно блюдо, даже если сдвинули мало.
    if (velocity.abs() > 0.8 * width / stepPx &&
        (target - offset).abs() < 0.5) {
      target = velocity > 0 ? offset.ceilToDouble() : offset.floorToDouble();
    }
    // Быстрый бросок — не дальше соседнего блюда: иначе улетало бы мимо.
    _springTo(target, velocity: velocity.clamp(-6.0, 6.0));
  }

  void _onTap(Offset local, Size size) {
    _spinTimer?.cancel();
    if (_arc.gap > 0) {
      widget.onGapTouch?.call();
      return;
    }
    if (widget.dishes.isEmpty) {
      widget.onTapElsewhere?.call();
      return;
    }
    // Блюдо ещё доезжает после свайпа — касание засчитываем по тому, где
    // оно встанет: человек видит, какое блюдо садится перед мишкой, и
    // жмёт на него. Раньше такое касание терялось, и окна «Купить» не
    // было (заказчик 24.09).
    final settling = _snap.isAnimating;
    final at = settling ? _target : _arc.offset;
    for (final hit in _arc._placed(widget.dishes, size, at: at)) {
      if (!hit.rect.contains(local)) continue;
      if (hit.s.abs() < 0.5) {
        widget.onBuy(widget.dishes[hit.index]);
      } else {
        // Боковое — подкатываем в центр, покупают уже его.
        _springTo(at + hit.s.roundToDouble());
      }
      return;
    }
    widget.onTapElsewhere?.call();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          children: [
            // Касания — только в полосе стола.
            Positioned(
              key: ValueKey('${widget.tag}-carousel-band'),
              left: 0,
              right: 0,
              top: size.height * DishArcGeometry.bandTop,
              height:
                  size.height *
                  (DishArcGeometry.bandBottom - DishArcGeometry.bandTop),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _onDragUpdate(d, size.width),
                onHorizontalDragEnd: (d) => _onDragEnd(d, size.width),
                onTapUp: (d) => _onTap(
                  d.localPosition.translate(
                    0,
                    size.height * DishArcGeometry.bandTop,
                  ),
                  size,
                ),
              ),
            ),
            // Крестик под табло: убрать блюда со стола (заказчик 24.09).
            if (widget.onClose case final onClose?)
              TableBoard.closeButton(
                key: ValueKey('${widget.tag}-close'),
                size: size,
                label: widget.closeLabel ?? context.l10n.dishesClose,
                onClose: onClose,
                // Проявляется вместе с табло, когда блюда уже на столе.
                appear: true,
              ),
            // Для тестов и озвучки: какое блюдо сейчас перед мишкой.
            if (widget.dishes.isNotEmpty)
              Positioned(
                key: ValueKey('${widget.tag}-carousel-current'),
                left: 0,
                top: 0,
                child: ListenableBuilder(
                  listenable: _arc,
                  builder: (context, _) => Semantics(
                    label: widget.dishes[_arc.current].id,
                    child: const SizedBox.shrink(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Блюдо на своём месте дуги: где стоит, насколько «сел» на стол.
class _Placed {
  _Placed._({
    required this.index,
    required this.s,
    required this.rect,
    required this.tilt,
    required this.alpha,
    required this.land,
    required this.tableY,
    this.show = 1,
  });

  factory _Placed.at(int index, double s, Size size, double fit) {
    final k = math.min(s.abs(), 1.0);
    final side = s < 0 ? -1.0 : 1.0;
    // По горизонтали блюдо идёт за пальцем один к одному (раньше у центра
    // оно бежало в 1.6 раза быстрее пальца — заказчик назвал это резкостью).
    // Вверх поднимается только на последнем участке пути к краю; садится
    // обратно так же плавно.
    final across = s.abs();
    final t = ((k - DishArcGeometry.liftFrom) / (1 - DishArcGeometry.liftFrom))
        .clamp(0.0, 1.0);
    final lift = t * t * (3 - 2 * t);
    final land = 1 - lift;
    final width =
        size.width *
        fit *
        lerpDouble(
          DishArcGeometry.centerWidth,
          DishArcGeometry.sideWidth,
          math.min(across, 1.0),
        )!;
    final bottom =
        size.height *
        lerpDouble(
          DishArcGeometry.centerBottom,
          DishArcGeometry.sideBottom,
          lift,
        )!;
    final cx =
        size.width *
        (DishArcGeometry.centerX + DishArcGeometry.step * side * across);
    // Высота с запасом: тарелки ниже квадрата, картинка прижата к низу.
    final height = width;
    var alpha = lerpDouble(1, 0.92, k)!;
    if (s.abs() > 1) alpha *= math.max(0, 1 - (s.abs() - 1) / 0.6);
    return _Placed._(
      index: index,
      s: s,
      rect: Rect.fromLTWH(cx - width / 2, bottom - height, width, height),
      tilt: -DishArcGeometry.sideTilt * side * lift,
      alpha: alpha,
      land: land,
      tableY: size.height * DishArcGeometry.tableShadowY,
    );
  }

  final int index;
  final double s;
  final Rect rect;
  final double tilt;
  final double alpha;

  /// 1 — стоит на столе, 0 — парит сбоку.
  final double land;
  final double tableY;

  /// Появление на столе: 0 — ещё нет, 1 — стоит (тень растёт вместе с ним).
  final double show;

  _Placed shown(double value) => _Placed._(
    index: index,
    s: s,
    rect: rect,
    tilt: tilt,
    alpha: alpha,
    land: land,
    tableY: tableY,
    show: value,
  );
}

/// Тени: под стоящим — плотная у донышка и мягкая пошире; под парящим —
/// бледное пятно на столе ниже него, чтобы было видно, что оно в воздухе.
class _ShadowPainter extends CustomPainter {
  _ShadowPainter(this.placed);

  final List<_Placed> placed;

  static const Color _shadow = Color(0xFF50371E);

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 844;
    for (final p in placed) {
      final w = p.rect.width * lerpDouble(0.4, 1, p.show)!;
      final k = p.show;
      final cx = p.rect.center.dx;
      final bottom = p.rect.bottom;

      void oval(double cy, double rw, double rh, double opacity, double blur) {
        if (opacity <= 0.005) return;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, cy), width: rw, height: rh),
          Paint()
            ..color = _shadow.withValues(alpha: opacity)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * unit),
        );
      }

      oval(p.tableY, w * 0.85, 12 * unit, 0.20 * k * p.alpha * (1 - p.land), 6);
      oval(bottom, w * 0.94, w * 0.2, 0.28 * k * p.land, 7);
      oval(bottom, w * 0.70, w * 0.08, 0.47 * k * p.land, 2.5);
    }
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => true;
}

/// Табло на свисающей скатерти и крестик под ним — общие для готовых
/// блюд, рецептов и самой готовки.
abstract final class TableBoard {
  /// Центр табло в долях кадра: на свисающей части скатерти, под блюдом.
  static const Offset center = Offset(0.5, 0.716);

  /// Высота капсулы на экране высотой 844 × [scale].
  static double height(double scale) => 22 * scale;

  /// Тёмная капсула «как подписи комнат» (заказчик 24.09, вариант B).
  static BoxDecoration decoration(double scale, {bool circle = false}) =>
      BoxDecoration(
        color: AppColors.textPrimary.withValues(alpha: 0.88),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: 0.25),
            blurRadius: 10 * scale,
            offset: Offset(0, 3 * scale),
          ),
        ],
      );

  /// Круглая кнопка в стиле табло: тёмный кружок, белый крестик. Стоит
  /// под табло на свисающей скатерти. [size] — кадр кухни, [origin] —
  /// где он начинается в родителе.
  static Widget closeButton({
    Key? key,
    required Size size,
    required String label,
    required VoidCallback onClose,
    Offset origin = Offset.zero,
    bool appear = false,
  }) {
    final scale = size.height / 844;
    final diameter = 24 * scale;
    final boardBottom = size.height * center.dy + height(scale) / 2;
    return Positioned(
      key: key,
      left: origin.dx + size.width * center.dx - diameter / 2 - 8 * scale,
      top: origin.dy + boardBottom + 6 * scale - 8 * scale,
      // Поле для пальца шире самого кружка.
      width: diameter + 16 * scale,
      height: diameter + 16 * scale,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onClose,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: appear ? 0 : 1, end: 1),
              duration: DishPlates.appearDuration,
              curve: const Interval(0.6, 0.9),
              builder: (context, v, child) => Opacity(opacity: v, child: child),
              child: Container(
                width: diameter,
                height: diameter,
                decoration: decoration(scale, circle: true),
                child: Icon(
                  Icons.close_rounded,
                  size: 15 * scale,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Табло с ценой на свисающей скатерти — одно на всю дугу.
///
/// Заказчик 24.09: вместо капсулы под каждым блюдом — одно табло, «в стиле
/// подписей кнопок комнат»: тёмная капсула, белое название, описание
/// потише, монетка и цена. Показывает блюдо перед мишкой; при прокрутке
/// надпись катится вслед за пальцем: уходящая уезжает вверх и гаснет,
/// приходящая выезжает снизу, ширина капсулы плавно подстраивается.
class _PriceBoard extends StatelessWidget {
  const _PriceBoard({
    super.key,
    required this.arc,
    required this.count,
    required this.lineOf,
    required this.idOf,
    required this.size,
    this.appear = 1,
  });

  final DishArc arc;
  final int count;

  /// Появление табло: 0 — нет, 1 — на месте (выезжает снизу с пружинкой).
  final double appear;
  final BoardText Function(AppLocalizations l10n, int index) lineOf;
  final String Function(int index) idOf;
  final Size size;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final l10n = context.l10n;
    final scale = size.height / 844;
    final base = arc.offset.floorToDouble();
    final t = arc.offset - base;
    final from = (base.toInt() % count + count) % count;
    final to = (from + 1) % count;

    final a = TableBoardLine(text: lineOf(l10n, from), scale: scale);
    final b = TableBoardLine(text: lineOf(l10n, to), scale: scale);

    final height = TableBoard.height(scale);
    final pad = 10 * scale;
    final width = lerpDouble(a.width, b.width, t)! + pad * 2;
    final cx = size.width * TableBoard.center.dx;
    final cy = size.height * TableBoard.center.dy;

    if (appear <= 0) return const SizedBox.shrink();
    return Positioned(
      left: cx - width / 2,
      top: cy - height / 2 + (1 - appear) * 14 * scale,
      width: width,
      height: height,
      child: Opacity(
        opacity: appear.clamp(0.0, 1.0),
        child: DecoratedBox(
          decoration: TableBoard.decoration(scale),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                _rolled(a, -height * t, 1 - t, idOf(from)),
                if (t > 0) _rolled(b, height * (1 - t), t, idOf(to)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rolled(TableBoardLine line, double dy, double opacity, String id) {
    return Positioned.fill(
      key: ValueKey(id),
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: OverflowBox(
            maxWidth: double.infinity,
            child: Center(child: line),
          ),
        ),
      ),
    );
  }
}

/// Строка табло: «Паста  с томатным соусом  ● 12», у готовки —
/// «Фруктовый салат  ●●○○  ● +14».
class TableBoardLine extends StatelessWidget {
  const TableBoardLine({super.key, required this.text, required this.scale});

  final BoardText text;
  final double scale;

  TextStyle get _name =>
      sceneText(size: 11 * scale, weight: 800, color: Colors.white);
  TextStyle get _description => sceneText(
    size: 10 * scale,
    weight: 600,
    color: Colors.white.withValues(alpha: 0.72),
  );
  TextStyle get _price =>
      sceneText(size: 11.5 * scale, weight: 900, color: TableBoardLine.gold);

  /// Цвет цены и закрашенного кружка.
  static const Color gold = Color(0xFFFFECBE);

  String get _plain => text.description.isEmpty
      ? text.name
      : '${text.name}  ${text.description}';

  double get _gap => 8 * scale;
  double get _coin => 10 * scale;
  double get _dot => 9 * scale;
  double get _dotGap => 4 * scale;
  double get _heart => 11 * scale;
  double get _fork => 11 * scale;

  /// Цвет прибавки «Еды» — как у кружка «Еда» наверху, посветлее для
  /// тёмной капсулы.
  static const Color foodTint = Color(0xFFF7C3BD);

  TextStyle get _foodStyle =>
      sceneText(size: 11 * scale, weight: 800, color: foodTint);

  double get _dots =>
      text.steps == 0 ? 0 : text.steps * _dot + (text.steps - 1) * _dotGap;

  /// Ширина строки без полей капсулы — по ней табло меняет ширину.
  double get width {
    double measure(InlineSpan span) {
      final painter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    return (text.favourite ? _heart + 4 * scale : 0) +
        measure(_span) +
        (text.steps == 0 ? 0 : _gap + _dots) +
        _gap +
        _coin +
        4 * scale +
        measure(TextSpan(text: text.value, style: _price)) +
        (text.food.isEmpty
            ? 0
            : _gap +
                  _fork +
                  3 * scale +
                  measure(TextSpan(text: text.food, style: _foodStyle)));
  }

  InlineSpan get _span => TextSpan(
    text: text.name,
    style: _name,
    children: [
      if (text.description.isNotEmpty)
        TextSpan(text: '  ${text.description}', style: _description),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (text.favourite) ...[
          Icon(
            Icons.favorite_rounded,
            key: const ValueKey('board-favourite'),
            size: _heart,
            color: AppColors.blush,
            semanticLabel: context.l10n.feedFavourite,
          ),
          SizedBox(width: 4 * scale),
        ],
        Text.rich(_span, maxLines: 1, semanticsLabel: _plain),
        if (text.steps > 0) ...[
          SizedBox(width: _gap),
          for (var i = 0; i < text.steps; i++) ...[
            if (i > 0) SizedBox(width: _dotGap),
            _StepDot(
              key: ValueKey('board-step-$i'),
              fill: (text.done - i).clamp(0.0, 1.0),
              size: _dot,
              scale: scale,
            ),
          ],
        ],
        SizedBox(width: _gap),
        Container(
          width: _coin,
          height: _coin,
          decoration: BoxDecoration(
            color: AppColors.coin,
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFE2AA46),
              width: 0.8 * scale,
            ),
          ),
        ),
        SizedBox(width: 4 * scale),
        Text(text.value, style: _price),
        if (text.food.isNotEmpty) ...[
          SizedBox(width: _gap),
          Icon(
            Icons.restaurant_rounded,
            key: const ValueKey('board-food'),
            size: _fork,
            color: foodTint,
          ),
          SizedBox(width: 3 * scale),
          Text(text.food, style: _foodStyle),
        ],
      ],
    );
  }
}

/// Кружок шага на табло готовки: пустой — белое кольцо, собранный —
/// золотой. Закрашивается, разрастаясь из середины.
class _StepDot extends StatelessWidget {
  const _StepDot({
    super.key,
    required this.fill,
    required this.size,
    required this.scale,
  });

  final double fill;
  final double size;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: fill >= 1 ? '●' : '○',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.6 * (1 - fill)),
                  width: 1.5 * scale,
                ),
              ),
            ),
            if (fill > 0)
              Transform.scale(
                scale: fill,
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: TableBoardLine.gold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Значок тарелки — на случай, если её картинка из сети не загрузилась.
String? _emojiOf(TablePlate plate) => switch (plate) {
  Dish(:final emoji) => emoji,
  Recipe(:final emoji) => emoji,
  _ => null,
};
