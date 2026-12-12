import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../bear/bear.dart';
import '../theme/app_colors.dart';
import 'glass_panel.dart' show glassText;

/// Облачко с репликой питомца и его инициативой (КП 3.4, 13.3).
///
/// Заказчик 27.09: реплика всплывает и печатается по буквам, как будто
/// мишка говорит. Заказчик 10.10: над головой облачко закрывало картины на
/// стене — теперь оно слева от мишки, у окна, на уровне головы, на
/// свободном куске стены. Форма — облачко, хвостик из маленьких кружков
/// тянется к голове.
///
/// Ход: облачко всплывает (0,8 → 1 за 250 мс, с лёгким перелётом), текст
/// печатается по 35 мс на букву, через 3,5 с после последней буквы
/// облачко тает, чуть поднимаясь. Новая реплика — при смене контекста:
/// состояния покоя или инициативы.
///
/// Частота инициативы — по характеру (КП 3.4, 7.4; план 12.12, п. 6):
/// пока повод не прошёл, мишка зовёт с той же просьбой или предложением
/// снова раз в [initiativeEvery] (`BearController.initiativeCooldown`:
/// активный — раз в 3 мин, любознательный и ласковый — в 4, спокойный —
/// в 8, самостоятельный — в 12, замкнутый — в 20), и не чаще — в том числе
/// когда снова входите в игровую. Новый повод (другая просьба) — сразу.
///
/// Где стоять, решает сцена ([PetSpeechBubble.tailTo] — куда тянется
/// хвостик, от правого верхнего угла облачка).
class PetSpeechBubble extends StatefulWidget {
  const PetSpeechBubble({
    super.key,
    required this.mood,
    required this.initiative,
    this.forgotten = false,
    this.cue,
    this.language = BearLanguage.ru,
    this.girl = false,
    this.afterBreak = false,
    this.onTap,
    this.tailTo,
    this.initiativeEvery,
  });

  final BearMood mood;
  final BearInitiative? initiative;

  /// Как часто звать снова с той же инициативой — по характеру (КП 7.4).
  /// `null` — один раз на повод, без повторов (облачко сцены роста).
  final Duration? initiativeEvery;

  /// Нужда ниже 15 — реплика «Вы про меня забыли?» (`BearLife.forgotten`).
  final bool forgotten;

  /// Повод от события — покормили, погладили, вырос (КП 13.3,
  /// `BearController.phraseCue`). Свежий и ещё не сказанный — важнее
  /// настроения и просьбы.
  final BearPhraseCue? cue;
  final BearLanguage language;

  /// Героиня JOY — реплики в женском роде.
  final bool girl;

  /// Игрока долго не было (`GameState.longBreak`): мишка здоровается
  /// «Я скучал», иначе — «Привет! Что будем делать?» (тест 06.12, U-42).
  final bool afterBreak;

  /// Тап по облачку — согласиться на предложение питомца.
  final ValueChanged<BearAction>? onTap;

  /// Куда тянется хвостик из кружков — к голове мишки. Точка от правого
  /// верхнего угла облачка: сцена ставит облачко правым краем к голове, а
  /// ширина его зависит от реплики. `null` — вниз направо.
  final Offset? tailTo;

  /// Сколько мс печатается одна буква.
  static const int msPerChar = 35;

  /// Сколько облачко держится после последней буквы.
  static const Duration hold = Duration(milliseconds: 3500);

  /// Новый «запуск» для тестов: мишка снова здоровается.
  @visibleForTesting
  static void resetSession() {
    _PetSpeechBubbleState._greeted = false;
    _PetSpeechBubbleState._saidCue = 0;
    _PetSpeechBubbleState._lastCall = null;
    _PetSpeechBubbleState._lastCallAt = null;
  }

  @override
  State<PetSpeechBubble> createState() => _PetSpeechBubbleState();
}

class _PetSpeechBubbleState extends State<PetSpeechBubble>
    with TickerProviderStateMixin {
  BearPhraseContext? _context;
  BearPhrase? _phrase;

  /// Всплытие: 0,8 → 1 и из прозрачного.
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );

  /// Печать по буквам: 0 — ни одной, 1 — реплика целиком.
  late final AnimationController _type = AnimationController(vsync: this);

  /// Пауза после печати. Контроллером, а не таймером: уходит вместе с
  /// облачком, ничего не срабатывает после него.
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: PetSpeechBubble.hold,
  );

  /// Уход: тает и поднимается.
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void initState() {
    super.initState();
    _in.addStatusListener((s) {
      if (s == AnimationStatus.completed) _type.forward(from: 0);
    });
    _type.addStatusListener((s) {
      if (s == AnimationStatus.completed) _hold.forward(from: 0);
    });
    _hold.addStatusListener((s) {
      if (s == AnimationStatus.completed) _out.forward(from: 0);
    });
    _refresh();
  }

  @override
  void didUpdateWidget(PetSpeechBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refresh();
  }

  @override
  void dispose() {
    _callAgain?.cancel();
    _in.dispose();
    _type.dispose();
    _hold.dispose();
    _out.dispose();
    super.dispose();
  }

  /// Поздоровался ли мишка за этот запуск. Общее на все облачка: пузырь
  /// пересоздаётся при каждом входе в игровую, а здороваются один раз.
  static bool _greeted = false;

  /// Последний сказанный повод — тоже общий, чтобы при возвращении в
  /// игровую «Вкусно!» не прозвучало второй раз.
  static int _saidCue = 0;

  /// Реплика по событию или приветствие: договаривается до конца, смена
  /// настроения её не перебивает.
  bool _sticky = false;

  /// С чем мишка звал последний раз и когда — общее на все облачка: при
  /// возвращении в игровую та же просьба не звучит раньше срока характера.
  static BearInitiative? _lastCall;
  static DateTime? _lastCallAt;

  /// Когда позвать снова с той же инициативой ([PetSpeechBubble.initiativeEvery]).
  Timer? _callAgain;

  /// Срок, который считается наступившим: таймер может проснуться чуть
  /// раньше часов.
  static const Duration _callSlack = Duration(seconds: 1);

  /// Сколько ещё ждать, прежде чем снова позвать с [call]. Новая инициатива —
  /// сразу.
  Duration _callWait(BearInitiative call, Duration every) {
    final at = _lastCallAt;
    if (_lastCall != call || at == null) return Duration.zero;
    final left = every - clock.now().difference(at);
    return left.isNegative ? Duration.zero : left;
  }

  void _callLater(Duration wait) {
    _callAgain?.cancel();
    _callAgain = Timer(wait, () {
      if (mounted) setState(_refresh);
    });
  }

  void _refresh() {
    final cue = widget.cue;
    final freshCue =
        cue != null &&
        cue.serial > _saidCue &&
        clock.now().difference(cue.at) < BearPhraseCue.fresh;
    // Договариваем начатое: настроение пересчитывается каждую секунду.
    if (_sticky && !_out.isCompleted) return;
    _sticky = false;

    BearPhraseContext next;
    BearInitiative? calling;
    if (widget.forgotten) {
      next = BearPhraseContext.forgotten;
    } else if (!_greeted) {
      next = widget.afterBreak
          ? BearPhraseContext.greetingAfterBreak
          : BearPhraseContext.greeting;
      _sticky = true;
    } else if (freshCue) {
      next = cue.context;
      _sticky = true;
    } else {
      next = _resolveContext();
      calling = widget.initiative;
    }
    _greeted = true;
    if (freshCue) _saidCue = cue.serial;

    // Инициатива (просьба или предложение по характеру) — по частоте
    // характера (КП 7.4): та же — не чаще и не реже раза в срок.
    final every = widget.initiativeEvery;
    if (calling != null && every != null) {
      final showing = _phrase != null && !_out.isCompleted;
      if (next == _context && showing) {
        // Уже говорит это — срок считается с этой реплики.
        if (_lastCall != calling) {
          _lastCall = calling;
          _lastCallAt = clock.now();
        }
        _callLater(_callWait(calling, every));
        return;
      }
      final wait = _callWait(calling, every);
      if (wait > _callSlack) {
        // Недавно звал с тем же — молчит до срока; начатое договаривает.
        _callLater(wait);
        return;
      }
      _lastCall = calling;
      _lastCallAt = clock.now();
      _callLater(every);
      _say(next);
      return;
    }
    // Звать не с чем — и повторять нечего.
    _callAgain?.cancel();
    _callAgain = null;

    // То же самое, что уже сказано, — молчим; по событию — повторяем, только
    // если прошлое облачко успело растаять (гладят без остановки).
    if (next == _context && _phrase != null) {
      if (!_sticky || !_out.isCompleted) return;
    }
    _say(next);
  }

  /// Новая реплика из [next]: облачко всплывает и печатает её заново.
  void _say(BearPhraseContext next) {
    _context = next;
    _phrase = BearPhrases.random(next);
    final chars = _phrase!.text(widget.language, girl: widget.girl).length;
    _type.duration = Duration(milliseconds: PetSpeechBubble.msPerChar * chars);
    _hold.reset();
    _out.reset();
    _type.reset();
    _in.forward(from: 0);
  }

  BearPhraseContext _resolveContext() {
    final initiative = widget.initiative;
    if (initiative != null) {
      return switch (initiative.action) {
        BearAction.play => BearPhraseContext.invitePlay,
        BearAction.learn => BearPhraseContext.inviteLearn,
        BearAction.feed => BearPhraseContext.hungry,
        BearAction.sleep => BearPhraseContext.sleepy,
        BearAction.wash => BearPhraseContext.dirty,
        BearAction.pet => BearPhraseContext.sad,
        _ => BearPhrases.contextForMood(widget.mood),
      };
    }
    return BearPhrases.contextForMood(widget.mood);
  }

  @override
  Widget build(BuildContext context) {
    final phrase = _phrase;
    if (phrase == null) return const SizedBox.shrink();

    final initiative = widget.initiative;
    final text = phrase.text(widget.language, girl: widget.girl);
    final style = glassText(12.5, 700, color: AppColors.textPrimary);

    return AnimatedBuilder(
      animation: Listenable.merge([_in, _type, _out]),
      builder: (context, _) {
        // Растаяло — облачка нет, и касаний оно не ловит.
        if (_out.isCompleted) return const SizedBox.shrink();
        final appear = Curves.easeOutBack.transform(_in.value);
        final leave = Curves.easeIn.transform(_out.value);
        final shown = (text.length * _type.value).round();
        final typing = shown < text.length;

        return Opacity(
          opacity: (_in.value * (1 - leave)).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -14 * leave),
            child: Transform.scale(
              scale: 0.8 + 0.2 * appear,
              // Растёт из хвостика — от головы мишки.
              alignment: Alignment.bottomRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Приветствие и «Вкусно!» — не предложение, тап не нужен.
                onTap: initiative == null || _sticky || widget.onTap == null
                    ? null
                    : () => widget.onTap!(initiative.action),
                child: CustomPaint(
                  painter: _CloudPainter(tailTo: widget.tailTo),
                  child: Padding(
                    // Бугорки облака по краям — текст держится внутри.
                    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
                    child: TypedText(
                      text: text,
                      shown: shown,
                      caret: typing,
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Реплика по событию, текст которой задаёт сцена, — «Спасибо, я сыт!» на
/// кухне (КП 6.4; макет 12.12, вариант А). Облачко то же, что в игровой
/// ([PetSpeechBubble], CLAUDE.md «Главный экран»): всплывает за 250 мс,
/// печатается по [PetSpeechBubble.msPerChar] мс на букву, через
/// [PetSpeechBubble.hold] тает, чуть поднимаясь; хвостик из кружков — к
/// голове ([tailTo]). Касаний не ловит.
///
/// Говорит, когда растёт [serial]. Появилось заново (вернулись на кухню) —
/// молчит: прошлый отказ не повторяется.
class SayBubble extends StatefulWidget {
  const SayBubble({
    super.key,
    required this.text,
    required this.serial,
    this.tailTo,
  });

  final String text;

  /// Номер реплики: вырос — облачко печатает [text] заново.
  final int serial;

  /// Куда тянется хвостик — как у [PetSpeechBubble.tailTo].
  final Offset? tailTo;

  @override
  State<SayBubble> createState() => _SayBubbleState();
}

class _SayBubbleState extends State<SayBubble> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final AnimationController _type = AnimationController(vsync: this);
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: PetSpeechBubble.hold,
  );
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// Говорит ли сейчас (от всплытия до конца таяния).
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _in.addStatusListener((s) {
      if (s == AnimationStatus.completed) _type.forward(from: 0);
    });
    _type.addStatusListener((s) {
      if (s == AnimationStatus.completed) _hold.forward(from: 0);
    });
    _hold.addStatusListener((s) {
      if (s == AnimationStatus.completed) _out.forward(from: 0);
    });
    _out.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _shown = false);
      }
    });
  }

  @override
  void didUpdateWidget(SayBubble old) {
    super.didUpdateWidget(old);
    if (widget.serial != old.serial && widget.text.isNotEmpty) _say();
  }

  void _say() {
    _type.duration = Duration(
      milliseconds: PetSpeechBubble.msPerChar * widget.text.length,
    );
    _hold.reset();
    _out.reset();
    _type.reset();
    _shown = true;
    _in.forward(from: 0);
  }

  @override
  void dispose() {
    _in.dispose();
    _type.dispose();
    _hold.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final text = widget.text;
    final style = glassText(12.5, 700, color: AppColors.textPrimary);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([_in, _type, _out]),
        builder: (context, _) {
          final appear = Curves.easeOutBack.transform(_in.value);
          final leave = Curves.easeIn.transform(_out.value);
          final shown = (text.length * _type.value).round();
          return Opacity(
            opacity: (_in.value * (1 - leave)).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, -14 * leave),
              child: Transform.scale(
                scale: 0.8 + 0.2 * appear,
                alignment: Alignment.bottomRight,
                child: CustomPaint(
                  painter: _CloudPainter(tailTo: widget.tailTo),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
                    child: TypedText(
                      text: text,
                      shown: shown,
                      caret: shown < text.length,
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Реплика, напечатанная до [shown] букв, с курсором после последней.
///
/// Тест 06.12, U-45: перед концом фразы слово вместе с курсором на миг
/// уходило на скрытую вторую строку («Я тебя люб▏» → «Я тебя» → «Я тебя
/// люблю.»): напечатанный кусок с курсором раскладывался заново и
/// переносился иначе, чем вся фраза. Решение заказчика — облачко сразу под
/// всю фразу. Теперь раскладывается всегда вся фраза: ещё не напечатанное —
/// прозрачным, поэтому строки, переносы и размер облачка с первой буквы
/// такие же, как у готовой реплики, и слово с места не прыгает. Курсор не
/// буква в тексте (буква сдвигала бы строку), а черта, нарисованная поверх
/// в точке после последней напечатанной буквы.
class TypedText extends StatelessWidget {
  const TypedText({
    super.key,
    required this.text,
    required this.shown,
    required this.style,
    this.caret = false,
    this.textAlign = TextAlign.center,
  });

  final String text;

  /// Сколько букв уже напечатано.
  final int shown;
  final TextStyle style;

  /// Показывать ли курсор — пока печатается.
  final bool caret;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final count = shown.clamp(0, text.length);
    final span = TextSpan(
      children: [
        TextSpan(text: text.substring(0, count)),
        TextSpan(
          text: text.substring(count),
          style: const TextStyle(color: Color(0x00000000)),
        ),
      ],
    );
    final body = Text.rich(span, style: style, textAlign: textAlign);
    if (!caret) return body;
    final effective = DefaultTextStyle.of(context).style.merge(style);
    return CustomPaint(
      foregroundPainter: _CaretPainter(
        text: TextSpan(style: effective, text: text),
        offset: count,
        textAlign: textAlign,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        color: effective.color ?? AppColors.textPrimary,
      ),
      child: body,
    );
  }
}

/// Курсор печати: тонкая черта высотой в строку там, где кончается
/// напечатанное. Положение — по раскладке той же фразы целиком.
class _CaretPainter extends CustomPainter {
  _CaretPainter({
    required this.text,
    required this.offset,
    required this.textAlign,
    required this.textDirection,
    required this.textScaler,
    required this.color,
  });

  final TextSpan text;
  final int offset;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: text,
      textAlign: textAlign,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(minWidth: size.width, maxWidth: size.width);
    final position = TextPosition(offset: offset);
    final at = painter.getOffsetForCaret(position, Rect.zero);
    final height = painter.getFullHeightForCaret(position, Rect.zero);
    painter.dispose();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx, at.dy + height * 0.12, 1.6, height * 0.76),
        const Radius.circular(0.8),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_CaretPainter old) =>
      old.offset != offset || old.text != text || old.color != color;
}

/// Облачко: округлая середина в бугорках, мягкая тень, тонкая кромка и
/// хвостик из трёх кружков, тающих к голове мишки.
class _CloudPainter extends CustomPainter {
  _CloudPainter({this.tailTo});

  final Offset? tailTo;

  static const double _bump = 9;

  /// Контуры по размеру: облако перерисовывается каждый кадр печати, а
  /// собирать его из двух десятков кругов каждый раз незачем.
  static final Map<Size, Path> _cache = {};

  static Path _cloud(Size size) {
    final hit = _cache[size];
    if (hit != null) return hit;
    if (_cache.length > 16) _cache.clear();
    return _cache[size] = _build(size);
  }

  /// Контур облака под размер: объединение середины и бугорков по краю.
  static Path _build(Size size) {
    final r = math.min(_bump, size.shortestSide / 4);
    final core = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height).deflate(r * 0.9),
      Radius.circular(size.height / 2.6),
    );
    var path = Path()..addRRect(core);
    // Бугорки — по контуру середины, через равные промежутки.
    final metric = (Path()..addRRect(core)).computeMetrics().first;
    final count = math.max(8, (metric.length / (r * 1.55)).round());
    for (var i = 0; i < count; i++) {
      final at = metric.getTangentForOffset(metric.length * i / count);
      if (at == null) continue;
      // Чуть разные размеры — облако живое, а не гофрированное.
      final k = 1 + 0.18 * math.sin(i * 2.3);
      path = Path.combine(
        PathOperation.union,
        path,
        Path()..addOval(Rect.fromCircle(center: at.position, radius: r * k)),
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = AppColors.surface;
    final edge = Paint()
      ..color = AppColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final shadow = Paint()
      ..color = const Color(0x26000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    final cloud = _cloud(size);

    // Хвостик: три кружка от низа облака к голове, всё мельче.
    final from = Offset(size.width * 0.84, size.height * 0.84);
    final to = tailTo == null
        ? from + const Offset(22, 26)
        : Offset(size.width, 0) + tailTo!;
    final dots = <(Offset, double)>[
      for (final (t, r) in const [(0.30, 6.0), (0.62, 4.2), (0.92, 2.8)])
        (Offset.lerp(from, to, t)!, r),
    ];

    canvas.drawPath(cloud.shift(const Offset(0, 3)), shadow);
    for (final (c, r) in dots) {
      canvas.drawCircle(c + const Offset(0, 2), r, shadow);
    }
    canvas.drawPath(cloud, fill);
    canvas.drawPath(cloud, edge);
    for (final (c, r) in dots) {
      canvas.drawCircle(c, r, fill);
      canvas.drawCircle(c, r, edge);
    }
  }

  @override
  bool shouldRepaint(_CloudPainter old) => old.tailTo != tailTo;
}
