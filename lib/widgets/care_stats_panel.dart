import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bear/bear_action.dart';
import '../bear/bear_rig_spec.dart';
import '../bear/bear_stats.dart';
import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import 'feed_burst.dart';
import 'scene_label.dart';

/// Один показатель.
class CareStat {
  const CareStat({
    required this.label,
    required this.icon,
    required this.value,
    required this.color,
    required this.action,
  });

  final String label;
  final IconData icon;
  final double value;
  final Color color;

  /// Какое действие ухода поднимает этот показатель.
  final BearAction action;
}

/// Гасить ли кольца, недоступные на текущей стадии роста.
///
/// Выключено по просьбе заказчика 20.09: «мне для теста пока нужно, чтобы
/// кнопки работали». Мытьё и игра по ТЗ аниматора открываются только со
/// второй стадии, и на свежем профиле — а он всегда новорождённый — два
/// кольца из пяти гасли и не пускали в свои комнаты. Для проверки комнат это
/// тупик: попасть в ванную было нечем.
///
/// Сам механизм замков цел и нужен по КП 3.5. Включать его обратно надо не
/// этим флагом, а правилами с сервера (КП 15.4) — иначе тестировать игру
/// снова можно будет только выращенным мишкой.
const bool kStageLocksOnStats = false;

/// Кольца показателей, спрятанные в одну кнопку (решение заказчика 20.09).
///
/// До этого пятёрка колец — еда, гигиена, сон, игра, любовь — стояла поверх
/// комнаты постоянно и вместе с процентами занимала весь верх экрана.
/// Заказчик: «вместо любви мы делаем эту кнопку, она будет прятать все».
///
/// Любовь с экрана ушла: гладить мишку можно тапом по нему самому, а
/// показатель по КП 6.1 остался жив — он растёт от поглаживаний, держит
/// характер «ласковый» (КП 7.1) и входит в общий процент на кнопке. Кольца
/// ему не нужно: в отличие от четырёх остальных, оно никуда не вело — ласка
/// происходит там, где мишка стоит.
///
/// Проценты заказчик просил сохранить, но мелко: подпись и число стоят
/// одной строкой под кольцом, число — светлее и на пункт меньше. Двумя
/// строками, как раньше, ряд получался громоздким.
///
/// **Открыт, пока его не свернули** (заказчик 12.12, список по TestFlight,
/// п. 9: «всё меню всегда открыто при открытии приложения, а при нажатии на
/// неё оно закрывается и при нажатии открывается»). При запуске ряд открыт и
/// сам не сворачивается — ни по времени, ни при входе в комнату (так было с
/// 10.10 до 12.12: через 3 с без касаний ряд прятался сам). Крестик в конце
/// ряда сворачивает его в общий круг, тап по кругу раскрывает — самый
/// низкий показатель коротко подсвечен ([highlightFor]). Выбор держится при
/// переходах между комнатами до перезапуска ([shown] живёт у главного
/// экрана, а не у самой панели: в обустройстве панели нет, и после него
/// она строится заново).
///
/// Свёрнутый человеком ряд раскрывается сам только на время и потом
/// возвращается к его выбору: пока летит пузырь сытости — ему нужно кольцо
/// «Еда» (24.09) — и на [revealFor] после купания, подгузника и игры:
/// видно, как выросла «Гигиена» или «Игра» (01.12, 12.12). На время сцены
/// роста ряд свёрнут ([collapsed], план 05.12: «кольца сворачиваются»),
/// после неё — снова как выбрал человек.
///
/// Если какой-то показатель ниже [lowThreshold], свёрнутый круг раз в
/// несколько секунд покачивается, а кольцо у него — цвета самого низкого
/// показателя. Сам общий круг стоит на своём месте и своего размера всегда
/// (заказчик 10.10, повторно: «его двигать никак не нужно») — к краю
/// «язычком» он больше не уезжает.
class CareStatsPanel extends StatefulWidget {
  const CareStatsPanel({
    super.key,
    required this.stats,
    required this.stage,
    this.onAction,
    this.fx,
    this.shown,
    this.revealKey,
    this.collapsed = false,
    this.edgePadding = 0,
  });

  final BearCareStats stats;
  final BearStage stage;
  final ValueChanged<BearAction>? onAction;

  /// Пузырь сытости: кружок «Еда» ловит его, подпрыгивает и считает
  /// проценты вверх (заказчик 24.09).
  final FeedFx? fx;

  /// Выбор человека: открыт ли ряд (`true` — открыт, так при запуске).
  /// Живёт у главного экрана до перезапуска, поэтому переживает и смену
  /// комнаты, и обустройство, после которого панель строится заново.
  /// `null` — выбор хранит сама панель.
  final ValueNotifier<bool>? shown;

  /// Засчитан уход, рост которого стоит увидеть (искупали, сменили
  /// подгузник, поиграли): сменился — свёрнутый ряд раскрывается на
  /// [revealFor] и снова сворачивается. Открытый ряд от этого не меняется.
  final Object? revealKey;

  /// Пока `true`, ряд свёрнут — идёт анимация роста (ТЗ 5.6, план 05.12:
  /// «кольца сворачиваются»). Стало `false` — ряд снова такой, каким его
  /// выбрал человек. Тап по кругу посреди сцены раскрывает ряд, как всегда.
  final bool collapsed;

  /// Отступ ряда от краёв экрана.
  final double edgePadding;

  /// Высота панели: кольцо и подпись под ним.
  static const double height = _ringSize + 4 + 16;

  /// Сколько свёрнутый ряд показан сам после ухода ([revealKey]) и после
  /// пузыря сытости — потом возвращается к выбору человека.
  static const Duration revealFor = Duration(seconds: 3);

  /// Сколько светится самый низкий показатель после тапа по кругу.
  static const Duration highlightFor = Duration(seconds: 3);

  /// Как часто свёрнутый круг напоминает о себе, если показатель низкий.
  static const Duration pulseEvery = Duration(seconds: 4);

  /// Ниже этого показатель просит внимания.
  static const double lowThreshold = 30;

  /// Общий уход — среднее всех пяти показателей КП 6.1, вместе с любовью.
  ///
  /// Любви нет на экране, но она входит сюда: заброшенная ласка так же
  /// тормозит рост (КП 5.7), как несъеденный обед, и по одной этой заливке
  /// должно быть видно, всё ли у мишки хорошо.
  static double totalCare(BearCareStats s) =>
      (s.food + s.hygiene + s.sleep + s.play + s.love) / 5;

  static const double _ringSize = 58;

  /// Сколько длится раскрытие ряда — как у меню лапы (тест 06.12, U-43:
  /// было 0,46 с; решение заказчика — 0,3–0,35 с, пружинку оставить).
  static const Duration openDuration = Duration(milliseconds: 330);

  /// Сколько длится сворачивание.
  static const Duration closeDuration = Duration(milliseconds: 260);

  /// За сколько кольца встают на новые значения, если шкала скакнула
  /// больше чем на [blendJump] (макет быстрого запуска 12.12, п. 5): ответ
  /// сервера после запуска из кеша, «умыли», «поиграли». Раньше кольцо
  /// перескакивало в один кадр.
  static const Duration blendDuration = Duration(milliseconds: 300);

  /// Меньше — без перехода: шкалы убывают каждую секунду на сотые доли
  /// пункта, и гонять ради этого анимацию незачем.
  static const double blendJump = 1;

  /// Кегль подписей колец, пока все помещаются.
  static const double labelSize = 10;

  /// Поля капсулы подписи кольца по бокам.
  static const double labelPad = 7;

  /// Один кегль на все четыре подписи колец (тест 06.12, U-52, решение
  /// заказчика: «один размер всем четырём подписям»).
  ///
  /// Раньше каждая подпись ужималась сама: «Hygiene 100%» в своё место не
  /// влезала и выходила мельче и уже, чем «Play», «Food», «Sleep». Теперь
  /// кегль считается по самой длинной подписи — с «100%», чтобы он не
  /// прыгал вместе с процентами, — и тот же у всех четырёх. Место
  /// подписи — ширина [slot] одного кольца в ряду.
  static double labelSizeFor(
    BuildContext context,
    List<String> labels,
    double slot,
  ) {
    var widest = 0.0;
    for (final label in labels) {
      widest = math.max(
        widest,
        SceneLabel.textWidth(
          context,
          text: label,
          trailing: '100%',
          size: labelSize,
        ),
      );
    }
    // Запас в 2 точки: кегль меняет ширину почти, но не строго пропорционально.
    final room = slot - 2 * labelPad - 2;
    if (widest <= room || widest <= 0) return labelSize;
    return labelSize * room / widest;
  }

  @override
  State<CareStatsPanel> createState() => _CareStatsPanelState();
}

class _CareStatsPanelState extends State<CareStatsPanel>
    with TickerProviderStateMixin {
  // Тот же ход, что у лапы внизу справа: заказчик 20.09 — «нужно сделать
  // анимацию такую же, чтобы как она выпрыгивала».
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: CareStatsPanel.openDuration,
    reverseDuration: CareStatsPanel.closeDuration,
  );

  /// Покачивание свёрнутого круга, когда показатель низкий.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  /// Переход колец к новым значениям ([CareStatsPanel.blendDuration]).
  late final AnimationController _blend = AnimationController(
    vsync: this,
    duration: CareStatsPanel.blendDuration,
  );

  /// Откуда идёт переход — что было на экране в момент скачка.
  BearCareStats _blendFrom = const BearCareStats();

  /// Что на экране: во время перехода — между [_blendFrom] и живыми
  /// значениями (за ними же переход и следует, если шкалы сползают),
  /// иначе — живые.
  BearCareStats get _shown => _shownFor(widget.stats);

  BearCareStats _shownFor(BearCareStats live) {
    if (!_blend.isAnimating) return live;
    final t = Curves.easeOutCubic.transform(_blend.value);
    double mix(double a, double b) => a + (b - a) * t;
    return BearCareStats(
      food: mix(_blendFrom.food, live.food),
      hygiene: mix(_blendFrom.hygiene, live.hygiene),
      sleep: mix(_blendFrom.sleep, live.sleep),
      play: mix(_blendFrom.play, live.play),
      love: mix(_blendFrom.love, live.love),
    );
  }

  /// Шкалы скакнули — кольца идут к новым значениям от того, что на
  /// экране, а не прыгают (макет 12.12, п. 5).
  void _follow(BearCareStats before) {
    final shown = _shownFor(before);
    final live = widget.stats;
    final jump = [
      (shown.food - live.food).abs(),
      (shown.hygiene - live.hygiene).abs(),
      (shown.sleep - live.sleep).abs(),
      (shown.play - live.play).abs(),
      (shown.love - live.love).abs(),
    ].reduce(math.max);
    if (jump <= CareStatsPanel.blendJump) return;
    _blendFrom = shown;
    _blend.forward(from: 0);
  }

  /// Открыт ли ряд на экране. Отдельным полем, а не по значению анимации: в
  /// кадр нажатия контроллер ещё стоит на нуле, и проверка через него
  /// переключала бы состояние вхолостую.
  ///
  /// Обычно совпадает с выбором человека ([_wanted]); расходится, пока ряд
  /// показан на время ([_peek], пузырь сытости) или свёрнут сценой роста
  /// ([CareStatsPanel.collapsed]).
  late bool _open;

  /// Выбор человека, если главный экран его не хранит
  /// ([CareStatsPanel.shown] = `null`). **При запуске ряд открыт** (заказчик
  /// 21.09 и 12.12).
  bool _ownChoice = true;

  /// Открыт ли ряд по выбору человека.
  bool get _wanted => widget.shown?.value ?? _ownChoice;

  set _wanted(bool value) {
    final shown = widget.shown;
    if (shown != null) {
      shown.value = value;
    } else {
      _ownChoice = value;
    }
  }

  /// Свёрнутый ряд показан на время ([CareStatsPanel.revealKey]): до конца
  /// таймера.
  Timer? _peek;

  /// Какой показатель подсвечен после тапа по свёрнутому кругу — самый
  /// низкий. `null` — никакой.
  BearAction? _highlight;
  Timer? _highlightTimer;

  Timer? _pulseTimer;

  bool get _fxBusy => widget.fx?.busy ?? false;

  /// Каким ряду быть сейчас: на время сцены роста — свёрнутым, иначе — по
  /// выбору человека, а свёрнутому — открытым, пока летит пузырь сытости
  /// или идёт показ на время.
  bool get _target =>
      !widget.collapsed && (_wanted || _fxBusy || _peek != null);

  @override
  void initState() {
    super.initState();
    // Сразу в нужном виде, без выезда: анимация при каждом запуске — это не
    // приветствие, а задержка перед тем, что человек пришёл прочитать.
    _open = _target;
    _slide.value = _open ? 1 : 0;
    widget.shown?.addListener(_sync);
    widget.fx?.addListener(_onFx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncPulse();
    });
  }

  @override
  void didUpdateWidget(CareStatsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shown != widget.shown) {
      oldWidget.shown?.removeListener(_sync);
      widget.shown?.addListener(_sync);
    }
    if (oldWidget.fx != widget.fx) {
      oldWidget.fx?.removeListener(_onFx);
      widget.fx?.addListener(_onFx);
    }
    // Засчитан уход — свёрнутый ряд показан на время: видно, как выросло.
    if (oldWidget.revealKey != widget.revealKey &&
        !_open &&
        !widget.collapsed) {
      _peekFor(CareStatsPanel.revealFor);
    }
    // Началась сцена роста — ряд сворачивается; кончилась — каким выбрали.
    if (oldWidget.collapsed != widget.collapsed) {
      _cancelPeek();
      _sync();
    }
    if (oldWidget.stats != widget.stats) _follow(oldWidget.stats);
    // Показатель мог упасть ниже порога или подняться.
    _syncPulse();
  }

  @override
  void dispose() {
    _peek?.cancel();
    _highlightTimer?.cancel();
    _pulseTimer?.cancel();
    widget.shown?.removeListener(_sync);
    widget.fx?.removeListener(_onFx);
    _slide.dispose();
    _pulse.dispose();
    _blend.dispose();
    super.dispose();
  }

  /// Самый низкий из четырёх показателей на экране.
  CareStat _lowest(List<CareStat> tiles) =>
      tiles.reduce((a, b) => b.value < a.value ? b : a);

  bool get _low =>
      _lowest(_tiles(context.l10n)).value < CareStatsPanel.lowThreshold;

  /// Пока летит пузырь сытости, ряд раскрыт — пузырю нужно кольцо «Еда».
  /// Долетел и досчитал — свёрнутый человеком ряд ещё [revealFor] показан
  /// (видно новый процент) и сворачивается обратно.
  void _onFx() {
    if (!mounted) return;
    if (_fxBusy) {
      _cancelPeek();
      _sync();
    } else if (_open && !_wanted && !widget.collapsed && _peek == null) {
      _peekFor(CareStatsPanel.revealFor);
    } else {
      _sync();
    }
  }

  void _peekFor(Duration duration) {
    _peek?.cancel();
    _peek = Timer(duration, () {
      _peek = null;
      _sync();
    });
    _sync();
  }

  void _cancelPeek() {
    _peek?.cancel();
    _peek = null;
  }

  /// Привести ряд к тому, каким ему быть ([_target]).
  void _sync() {
    if (!mounted) return;
    final want = _target;
    if (want == _open) return;
    if (want) {
      _expand(highlight: false);
    } else {
      _collapse();
    }
  }

  void _collapse() {
    if (!mounted || !_open) return;
    _highlightTimer?.cancel();
    setState(() {
      _open = false;
      _highlight = null;
    });
    _slide.reverse();
    _syncPulse();
  }

  void _expand({required bool highlight}) {
    _highlightTimer?.cancel();
    setState(() {
      _open = true;
      _highlight = highlight ? _lowest(_tiles(context.l10n)).action : null;
    });
    if (highlight) {
      _highlightTimer = Timer(CareStatsPanel.highlightFor, () {
        if (mounted) setState(() => _highlight = null);
      });
    }
    _slide.forward();
    _syncPulse();
  }

  /// Тап по общему кругу — выбор человека: раскрытый ряд крестиком
  /// сворачивается, свёрнутый раскрывается, самый низкий показатель коротко
  /// подсвечен. Выбор держится до перезапуска ([CareStatsPanel.shown]).
  void _toggle() {
    _cancelPeek();
    if (_open) {
      _collapse();
      _wanted = false;
    } else {
      _expand(highlight: true);
      _wanted = true;
    }
  }

  /// Покачивание — только у свёрнутого круга и только пока есть низкий
  /// показатель.
  void _syncPulse() {
    final want = !_open && _low;
    if (!want) {
      _pulseTimer?.cancel();
      _pulseTimer = null;
      return;
    }
    _pulseTimer ??= Timer.periodic(CareStatsPanel.pulseEvery, (_) {
      if (mounted) _pulse.forward(from: 0);
    });
  }

  /// Выбор действия ряд не закрывает.
  ///
  /// Закрывал до 21.09 — «он своё дело сделал и уводит в комнату». Но дело
  /// его на этом и начинается: покормив, человек смотрит, сколько осталось
  /// докормить, а ряд в этот момент уезжал. Сворачивает ряд только сам
  /// человек — крестиком (12.12).
  void _pick(BearAction action) => widget.onAction?.call(action);

  /// Порядок колец: игра, еда, гигиена, сон. Пятой справа стоит кнопка,
  /// которая ряд прячет.
  ///
  /// Заказчик 21.09: «игра — это основная, после еда, гигиена и в конце сон».
  /// До этого первой шла еда. Порядок здесь — решение заказчика, а не
  /// следствие чего-то в коде, поэтому менять его на свой вкус нельзя.
  ///
  /// Значения — те, что на экране ([_shown]): во время перехода — между
  /// прежними и новыми.
  List<CareStat> _tiles(AppLocalizations l10n) => [
    CareStat(
      label: l10n.statsPlay,
      icon: Icons.sports_baseball_outlined,
      value: _shown.play,
      color: AppColors.statPlay,
      action: BearAction.play,
    ),
    CareStat(
      label: l10n.statsFood,
      icon: Icons.restaurant,
      value: _shown.food,
      color: AppColors.statFood,
      action: BearAction.feed,
    ),
    CareStat(
      label: l10n.statsHygiene,
      icon: Icons.bathtub_outlined,
      value: _shown.hygiene,
      color: AppColors.statHygiene,
      action: BearAction.wash,
    ),
    CareStat(
      label: l10n.statsSleep,
      icon: Icons.nightlight_round,
      value: _shown.sleep,
      color: AppColors.statSleep,
      action: BearAction.sleep,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final labels = [for (final tile in _tiles(context.l10n)) tile.label];

    return SizedBox(
      height: CareStatsPanel.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Пять мест в ряд, как было с пятью кольцами: четыре показателя и
          // кнопка на месте бывшей «Любви», у самого края. Ряд стоит с
          // отступом от краёв, а сама панель — во всю ширину.
          final pad = widget.edgePadding;
          final slot = (constraints.maxWidth - 2 * pad) / 5;
          final closed = pad + slot * 4;
          final labelSize = CareStatsPanel.labelSizeFor(context, labels, slot);

          return AnimatedBuilder(
            animation: Listenable.merge([_slide, _pulse, _blend]),
            builder: (context, _) {
              final tiles = _tiles(context.l10n);
              final lowest = _lowest(tiles);
              final low = lowest.value < CareStatsPanel.lowThreshold;
              final p = _pulse.value;
              // Покачивание: лёгкий вдох и пара наклонов, затихающих к концу.
              final pulseScale = 1 + 0.12 * math.sin(math.pi * p);
              final wobble = 0.16 * math.sin(4 * math.pi * p) * (1 - p);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Кольца рисуются под кнопкой: они из-под неё и выезжают.
                  for (var i = 0; i < tiles.length; i++)
                    ..._ring(tiles[i], i, pad, slot, closed, labelSize),
                  Positioned(
                    left: closed,
                    width: slot,
                    top: 0,
                    // Покачивание — на месте: круг никуда не уезжает.
                    child: Transform.rotate(
                      angle: wobble,
                      child: Transform.scale(
                        scale: pulseScale,
                        child: Center(
                          child: _TotalButton(
                            key: const ValueKey('care.toggle'),
                            value: CareStatsPanel.totalCare(_shown),
                            open: _open,
                            // Низкий показатель — кольцо его цвета.
                            color: low && !_open
                                ? lowest.color
                                : AppColors.sageDark,
                            squash: math.sin(_slide.value * math.pi) * 0.12,
                            onTap: _toggle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Одно кольцо на своём месте в ряду — или сложенное под кнопкой.
  List<Widget> _ring(
    CareStat tile,
    int index,
    double pad,
    double slot,
    double closed,
    double labelSize,
  ) {
    // Почерк лапы: каждое следующее кольцо стартует чуть позже предыдущего,
    // на вылете проскакивает своё место и возвращается, на сборе — просто
    // уезжает: назад вещи не пружинят.
    // Ближнее к кнопке кольцо трогается первым: очередь читается как вылет
    // из-под кнопки, а не как гонка, где дальний стартовал раньше всех.
    final start = (3 - index) * 0.12;
    final local = ((_slide.value - start) / (1 - start)).clamp(0.0, 1.0);
    final eased = _slide.status == AnimationStatus.reverse
        ? Curves.easeInCubic.transform(local)
        : Curves.easeOutBack.transform(local);

    // Пока ряд сложен, колец в дереве нет вовсе: иначе под кнопкой остаются
    // четыре прозрачных кружка, и скринридер читает спрятанное меню.
    if (local <= 0) return const [];

    return [
      Positioned(
        left: closed + (pad + index * slot - closed) * eased,
        width: slot,
        top: 0,
        child: IgnorePointer(
          ignoring: local < 0.35,
          child: Opacity(
            opacity: local,
            child: Transform.scale(
              scale: 0.55 + 0.45 * local,
              child: Center(child: _statRing(tile, labelSize)),
            ),
          ),
        ),
      ),
    ];
  }
}

extension on _CareStatsPanelState {
  Widget _statRing(CareStat tile, double labelSize) {
    final enabled =
        widget.onAction != null &&
        (!kStageLocksOnStats || tile.action.isAvailableOn(widget.stage));
    final fx = widget.fx;
    final highlight = tile.action == _highlight;
    if (fx == null || tile.action != BearAction.feed) {
      return _StatRing(
        stat: tile,
        enabled: enabled,
        highlight: highlight,
        labelSize: labelSize,
        onTap: () => _pick(tile.action),
      );
    }
    // «Еда» слушает пузырь: пока он летит — прежний процент, после удара
    // проценты бегут вверх, кружок подпрыгивает и вспыхивает.
    return ListenableBuilder(
      listenable: fx,
      builder: (context, _) => _StatRing(
        stat: CareStat(
          label: tile.label,
          icon: tile.icon,
          value: fx.food(tile.value),
          color: tile.color,
          action: tile.action,
        ),
        enabled: enabled,
        highlight: highlight,
        labelSize: labelSize,
        onTap: () => _pick(tile.action),
        ringKey: fx.foodRing,
        bump: fx.foodBump,
        hot: fx.counting,
      ),
    );
  }
}

/// Кнопка с тремя полосками: общий уход на обводке, ряд колец внутри.
class _TotalButton extends StatelessWidget {
  const _TotalButton({
    super.key,
    required this.value,
    required this.open,
    required this.color,
    required this.squash,
    required this.onTap,
  });

  final double value;
  final bool open;

  /// Цвет кольца: обычный зелёный или цвет самого низкого показателя.
  final Color color;

  /// Приседание: в начале нажатия кнопка уходит вниз и сжимается, потом
  /// возвращается. Считается от того же хода, что и вылет колец, поэтому
  /// прыжок и разлёт — одно движение, а не два наложенных.
  final double squash;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Semantics(
      button: true,
      label: open ? l10n.statsHide : l10n.statsShow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.translate(
              offset: Offset(0, squash * 22),
              child: Transform.scale(
                scaleX: 1 + squash * 0.7,
                scaleY: 1 - squash * 0.7,
                child: SizedBox(
                  width: CareStatsPanel._ringSize,
                  height: CareStatsPanel._ringSize,
                  child: CustomPaint(
                    painter: _RingPainter(
                      value: value.clamp(0, 100) / 100,
                      color: color,
                    ),
                    child: Center(
                      child: Container(
                        width: CareStatsPanel._ringSize - 13,
                        height: CareStatsPanel._ringSize - 13,
                        decoration: const BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                        ),
                        // Полоски рисуем сами: у материаловской иконки они
                        // толще и в кружке выглядят тяжело.
                        child: CustomPaint(
                          painter: _BarsPainter(open: open, color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            // Общий уход стоит подписью под кнопкой — на одной строке с
            // подписями колец, мелко и без слова «всего».
            SceneLabel(
              text: '${value.round()}%',
              size: 10,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Три полоски, а в открытом виде — косой крест.
///
/// Переход между ними идёт по тому же ходу, что и вылет колец: средняя
/// полоска тает, верхняя и нижняя сходятся в крест.
class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.open, required this.color});

  final bool open;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = color;

    final center = size.center(Offset.zero);
    const half = 8.0;
    const step = 5.0;

    if (open) {
      canvas.drawLine(
        center + const Offset(-6, -6),
        center + const Offset(6, 6),
        paint,
      );
      canvas.drawLine(
        center + const Offset(6, -6),
        center + const Offset(-6, 6),
        paint,
      );
      return;
    }

    for (final dy in [-step, 0.0, step]) {
      canvas.drawLine(
        center + Offset(-half, dy),
        center + Offset(half, dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.open != open || old.color != color;
}

class _StatRing extends StatelessWidget {
  const _StatRing({
    required this.stat,
    required this.enabled,
    required this.onTap,
    this.highlight = false,
    this.labelSize = CareStatsPanel.labelSize,
    this.ringKey,
    this.bump,
    this.hot = false,
  });

  final CareStat stat;
  final bool enabled;
  final VoidCallback onTap;

  /// Кегль подписи — общий для всех четырёх колец
  /// ([CareStatsPanel.labelSizeFor]).
  final double labelSize;

  /// Самый низкий показатель, когда ряд раскрыли тапом по свёрнутому
  /// кругу: мягкое свечение его цвета.
  final bool highlight;

  /// Ключ самого кольца — по нему пузырь сытости находит цель.
  final Key? ringKey;

  /// Удар пузыря: 0…1 от удара до покоя, `null` — покой.
  final double? bump;

  /// Проценты бегут — число в подписи золотое.
  final bool hot;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _bumped(
              _glow(
                SizedBox(
                  key: ringKey,
                  width: CareStatsPanel._ringSize,
                  height: CareStatsPanel._ringSize,
                  child: CustomPaint(
                    painter: _RingPainter(
                      value: stat.value.clamp(0, 100) / 100,
                      color: stat.color,
                    ),
                    child: Center(
                      child: Container(
                        width: CareStatsPanel._ringSize - 13,
                        height: CareStatsPanel._ringSize - 13,
                        decoration: const BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(stat.icon, size: 22, color: stat.color),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            // Подпись и процент одной строкой в капсуле: проценты заказчик
            // просил сохранить, но мелко. Двумя строками, как было до 20.09,
            // ряд занимал треть потолка комнаты.
            // Самая длинная подпись — «Гигиена 100%» — в своё место в ряду
            // не влезает и обрезалась многоточием. Ужимается не она одна, а
            // кегль всех четырёх подписей разом (U-52): процент важнее
            // красоты кегля, а разный кегль в одном ряду бросается в глаза.
            SceneLabel(
              text: stat.label,
              trailing: '${stat.value.round()}%',
              trailingColor: hot ? const Color(0xFFFFE3A0) : null,
              size: labelSize,
              padding: const EdgeInsets.symmetric(
                horizontal: CareStatsPanel.labelPad,
                vertical: 2.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on _StatRing {
  /// Самый низкий показатель после тапа по свёрнутому кругу: кольцо чуть
  /// крупнее и светится своим цветом (заказчик 10.10).
  Widget _glow(Widget ring) {
    return AnimatedScale(
      scale: highlight ? 1.08 : 1,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: stat.color.withValues(alpha: highlight ? 0.75 : 0),
              blurRadius: 16,
              spreadRadius: highlight ? 3 : 0,
            ),
          ],
        ),
        child: ring,
      ),
    );
  }

  /// Кружок, по которому ударил пузырь: подпрыгнул, чуть раздулся,
  /// вспыхнул золотым ободком и, покачавшись, сел на место.
  Widget _bumped(Widget ring) {
    final t = bump;
    if (t == null) return ring;
    final b = FeedFx.bounce(t);
    final flash = math.pow(1 - t, 2).toDouble();
    return Transform.translate(
      offset: Offset(0, -9 * b),
      child: Transform.scale(
        scale: 1 + 0.13 * b,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFD58A).withValues(alpha: 0.85 * flash),
                blurRadius: 16,
                spreadRadius: 3 * flash,
              ),
            ],
          ),
          child: ring,
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color});

  /// Доля от нуля до единицы.
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.11;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - stroke) / 2,
    );

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppColors.surface.withValues(alpha: 0.85);
    canvas.drawCircle(rect.center, rect.width / 2, track);

    if (value <= 0) return;

    // От двенадцати часов по часовой стрелке: так растущее значение читается
    // как заполняющийся сосуд, а не как стрелка часов.
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}
