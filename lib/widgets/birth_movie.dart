import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../bear/bear_rig_spec.dart' show BearSkin;
import '../bear/birth_scene_script.dart';
import '../l10n/birth_l10n.dart';
import '../l10n/l10n.dart';
import 'glass_panel.dart' show glassText;

/// Ролик рождения «Луна-колыбель» на весь экран (КП 2.1, 4.10; раскадровка
/// утверждена заказчиком 12.12) — перед карточкой «Родился малыш!».
///
/// Вертикальный ролик 9:16 на весь экран (`BoxFit.cover`), без звука, по
/// файлу на героя ([birthMovies]). Поверх — субтитры на языке игрока по
/// тактам [BirthSceneScript] (род — по герою) и «Пропустить» с 5-й секунды.
/// Ролик кончается на золоте ([kBirthGold]); на нём проявляется карточка
/// (`showBirthIntro`, [BirthGoldMelt]).
///
/// Файла ещё нет — честная заглушка: ночное небо со звёздами и месяцем
/// рожками вверх, надпись «Видео рождения · скоро здесь», те же субтитры,
/// «Пропустить» и золото по тем же таймингам. Файл не открылся (нет в
/// сборке, плеер не поднялся) — та же заглушка, без падения. Как положить
/// готовые ролики — `docs/birth-scene.md`.
///
/// «Уменьшить движение» (системная настройка): звёзды не мерцают, месяц не
/// качается, золото набирается вдвое-втрое дольше — без вспышек.
class BirthMovie extends StatefulWidget {
  const BirthMovie({
    super.key,
    required this.asset,
    required this.onEnded,
    this.girl = false,
    this.script = const BirthSceneScript(),
    this.hasAsset = bundledAsset,
    this.openVideo = openAssetVideo,
  });

  /// Файл ролика в сборке; `null` — сразу заглушка.
  final String? asset;

  /// Ролик доиграл или его пропустили — экран уже залит золотом.
  final VoidCallback onEnded;

  /// Героиня JOY: субтитры в женском роде («она зовёт вас», «малышка»).
  final bool girl;

  final BirthSceneScript script;

  /// Есть ли файл в сборке. По умолчанию — по списку ассетов приложения.
  final Future<bool> Function(String asset) hasAsset;

  /// Чем открыть ролик. Подменяется в тестах.
  final VideoPlayerController Function(String asset) openVideo;

  /// Сколько ждать, пока плеер откроет файл, прежде чем показать заглушку.
  static const Duration openTimeout = Duration(seconds: 4);

  /// За сколько экран заливает золото после «Пропустить».
  static const Duration goldIn = Duration(milliseconds: 300);

  /// То же при «Уменьшить движение»: мягко, без вспышки.
  static const Duration goldInStill = Duration(milliseconds: 800);

  /// Золото заглушки в конце: при «Уменьшить движение» — за секунду
  /// (обычно — за полсекунды, как в ролике).
  static const Duration goldRampStill = Duration(seconds: 1);

  @override
  State<BirthMovie> createState() => _BirthMovieState();
}

/// Ролики рождения по героям. Готовые файлы кладутся по этим путям — больше
/// ничего менять не нужно (`docs/birth-scene.md`). Пока файла нет —
/// заглушка.
const Map<BearSkin, String> birthMovies = {
  BearSkin.boy: 'assets/video/birth_slow.mp4',
  BearSkin.girl: 'assets/video/birth_joy.mp4',
};

/// Золото, которым кончается ролик (кадр 11 раскадровки). Последний кадр
/// склейки — сплошной этот цвет (#F6C96F): тогда стык с карточкой не виден.
const Color kBirthGold = Color(0xFFF6C96F);

/// Есть ли файл в сборке — по списку ассетов приложения.
Future<bool> bundledAsset(String asset) async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return manifest.listAssets().contains(asset);
}

/// Открыть ролик из сборки.
VideoPlayerController openAssetVideo(String asset) =>
    VideoPlayerController.asset(asset);

/// Экран ролика отдельным маршрутом на весь экран: появляется за 300 мс.
/// [onEnded] — ролик кончился на золоте; маршрут не закрывается сам —
/// его убирает `showBirthIntro`, когда над золотом уже стоит карточка.
Route<void> birthMovieRoute({
  required BearSkin skin,
  required VoidCallback onEnded,
  String? asset,
}) => PageRouteBuilder<void>(
  settings: const RouteSettings(name: 'birth-movie'),
  transitionDuration: const Duration(milliseconds: 300),
  reverseTransitionDuration: const Duration(milliseconds: 300),
  pageBuilder: (context, _, _) => BirthMovie(
    asset: asset ?? birthMovies[skin],
    girl: skin == BearSkin.girl,
    onEnded: onEnded,
  ),
  transitionsBuilder: (context, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  ),
);

/// Откуда идёт время ролика.
enum _Source {
  /// Ищем и открываем файл — экран тёмный, без надписей.
  loading,

  /// Играет ролик: время — позиция плеера.
  video,

  /// Заглушка: время — свои часы.
  stub,
}

class _BirthMovieState extends State<BirthMovie> with TickerProviderStateMixin {
  _Source _source = _Source.loading;
  VideoPlayerController? _video;

  /// Часы заглушки. У ролика время берётся из плеера.
  late final Ticker _clock = createTicker(_onClock);

  /// Позиция в ролике. Обновляет только субтитры, кнопку и небо заглушки —
  /// не весь экран с плеером.
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);

  /// Золото поверх всего: 0 — нет, 1 — экран залит.
  late final AnimationController _gold = AnimationController(vsync: this);

  bool _ending = false;
  bool _ended = false;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  Future<void> _open() async {
    final asset = widget.asset;
    var found = false;
    if (asset != null) {
      try {
        found = await widget.hasAsset(asset);
      } on Object catch (error) {
        debugPrint('[TeddyTales] ролик рождения: список файлов — $error');
      }
    }
    if (!mounted) return;
    if (!found) {
      _startStub();
      return;
    }
    final video = widget.openVideo(asset!);
    _video = video;
    try {
      await video.initialize().timeout(BirthMovie.openTimeout);
      if (!mounted) return;
      if (!video.value.isInitialized) throw StateError('ролик не открылся');
      video.addListener(_onVideo);
      setState(() => _source = _Source.video);
      await video.setVolume(0);
      await video.play();
    } on Object catch (error) {
      debugPrint('[TeddyTales] ролик рождения не открылся: $error');
      video.removeListener(_onVideo);
      if (identical(_video, video)) _video = null;
      // Плеер, который не создался, закрывается бесконечно (ждёт своего
      // создания) — не ждём его.
      unawaited(video.dispose().catchError((Object _) {}));
      if (mounted && !_ending) _startStub();
    }
  }

  void _startStub() {
    setState(() => _source = _Source.stub);
    _clock.start();
  }

  void _onClock(Duration elapsed) {
    if (_ending) return;
    _position.value = elapsed;
    _gold.value = widget.script.goldAtPosition(
      elapsed,
      ramp: _still ? BirthMovie.goldRampStill : null,
    );
    if (widget.script.isFinishedAt(elapsed)) _end();
  }

  void _onVideo() {
    final video = _video;
    if (video == null || _ending) return;
    final value = video.value;
    _position.value = value.position;
    final atEnd =
        value.duration > Duration.zero && value.position >= value.duration;
    if (value.hasError || value.isCompleted || atEnd) _end();
  }

  void _skip() {
    if (_ending || _source == _Source.loading) return;
    if (!widget.script.canSkipAt(_position.value)) return;
    _end();
  }

  /// Конец ролика: экран заливает золото, затем [BirthMovie.onEnded]. Ролик
  /// и так кончается на золоте того же цвета — стык не виден.
  void _end() {
    if (_ending) return;
    _ending = true;
    _clock.stop();
    final video = _video;
    if (video != null) unawaited(video.pause().catchError((Object _) {}));
    setState(() {});
    _gold.duration = _still ? BirthMovie.goldInStill : BirthMovie.goldIn;
    _gold.forward().then((_) {
      if (!mounted || _ended) return;
      _ended = true;
      widget.onEnded();
    });
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideo);
    final video = _video;
    if (video != null) unawaited(video.dispose().catchError((Object _) {}));
    _clock.dispose();
    _gold.dispose();
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final video = _video;
    return PopScope(
      // «Назад» на Android — как «Пропустить»: раньше 5 с не уводит.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _skip();
      },
      child: ColoredBox(
        key: const ValueKey('birth-movie'),
        color: const Color(0xFF0B1433),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_source == _Source.video && video != null)
              _VideoLayer(video: video)
            else
              _NightSky(
                position: _position,
                stub: _source == _Source.stub,
                still: _still,
              ),
            Positioned(
              left: 24,
              right: 24,
              bottom: padding.bottom + 56,
              child: _Subtitles(
                position: _position,
                script: widget.script,
                girl: widget.girl,
                hidden: _ending || _source == _Source.loading,
              ),
            ),
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _gold,
                builder: (context, _) => _gold.value == 0
                    ? const SizedBox.shrink()
                    : ColoredBox(
                        key: const ValueKey('birth-movie-gold'),
                        color: kBirthGold.withValues(alpha: _gold.value),
                      ),
              ),
            ),
            Positioned(
              top: padding.top + 12,
              right: 16,
              child: ValueListenableBuilder<Duration>(
                valueListenable: _position,
                builder: (context, position, _) {
                  final shown =
                      !_ending &&
                      _source != _Source.loading &&
                      widget.script.canSkipAt(position);
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: shown
                        ? _SkipButton(onTap: _skip)
                        : const SizedBox.shrink(),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ролик на весь экран: 9:16, обрезается по краям (`BoxFit.cover`).
class _VideoLayer extends StatelessWidget {
  const _VideoLayer({required this.video});

  final VideoPlayerController video;

  @override
  Widget build(BuildContext context) {
    final size = video.value.size;
    final frame = size.isEmpty ? const Size(720, 1280) : size;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: frame.width,
          height: frame.height,
          child: VideoPlayer(video),
        ),
      ),
    );
  }
}

/// Субтитр текущего такта. Смена — растворением 300 мс; в конце, когда
/// экран заливает золото, субтитр гаснет вместе с ним (кадр 11 — без
/// текста).
class _Subtitles extends StatelessWidget {
  const _Subtitles({
    required this.position,
    required this.script,
    required this.girl,
    required this.hidden,
  });

  final ValueListenable<Duration> position;
  final BirthSceneScript script;
  final bool girl;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ValueListenableBuilder<Duration>(
          valueListenable: position,
          builder: (context, at, _) {
            final cue = hidden ? null : script.cueAt(at);
            return Opacity(
              opacity: 1 - script.goldAtPosition(at),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: cue == null
                    ? const SizedBox.shrink()
                    : Text(
                        birthCueText(l10n, cue.id, girl: girl),
                        key: ValueKey('birth-cue-${cue.id.name}'),
                        textAlign: TextAlign.center,
                        style: glassText(19, 800).copyWith(
                          height: 1.35,
                          shadows: const [
                            Shadow(color: Color(0xCC000000), blurRadius: 8),
                            Shadow(color: Color(0x66000000), blurRadius: 2),
                          ],
                        ),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// «Пропустить» — тёмная полупрозрачная капсула в правом верхнем углу.
class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        key: const ValueKey('birth-movie-skip'),
        color: Colors.black.withValues(alpha: 0.32),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(context.l10n.birthSkip, style: glassText(14, 800)),
          ),
        ),
      ),
    );
  }
}

/// Ночное небо заглушки: тёмно-синий, звёзды мерцают, месяц рожками вверх
/// качается, как колыбелька (кадры 1–2 раскадровки). Пока файл ищется —
/// только небо, без месяца и надписи.
class _NightSky extends StatelessWidget {
  const _NightSky({
    required this.position,
    required this.stub,
    required this.still,
  });

  final ValueListenable<Duration> position;
  final bool stub;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B1433), Color(0xFF1B2A5E), Color(0xFF34407E)],
          stops: [0, 0.6, 1],
        ),
      ),
      child: !stub
          ? const SizedBox.expand()
          : Stack(
              key: const ValueKey('birth-movie-stub'),
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _SkyPainter(position: position, still: still),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, 0.18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.birthIntroVideo, style: glassText(17, 850)),
                      const SizedBox(height: 2),
                      Text(
                        l10n.birthIntroVideoSoon,
                        style: glassText(
                          13,
                          650,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Звёзды и месяц заглушки — кодом, без картинок. Перерисовывается от
/// позиции ролика, сам экран не перестраивается.
class _SkyPainter extends CustomPainter {
  _SkyPainter({required this.position, required this.still})
    : super(repaint: position);

  final ValueListenable<Duration> position;
  final bool still;

  /// Звёзды: место в долях экрана, размер, фаза мерцания. Одинаковы при
  /// каждом показе.
  static final List<(Offset, double, double)> _stars = () {
    final dice = math.Random(12);
    return [
      for (var i = 0; i < 56; i++)
        (
          Offset(dice.nextDouble(), dice.nextDouble() * 0.82),
          0.6 + dice.nextDouble() * 1.4,
          dice.nextDouble() * math.pi * 2,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = still ? 0.0 : position.value.inMicroseconds / 1e6;
    final star = Paint()..color = Colors.white;
    for (final (at, r, phase) in _stars) {
      final twinkle = still ? 0.75 : 0.55 + 0.4 * math.sin(t * 1.7 + phase);
      star.color = Colors.white.withValues(alpha: twinkle.clamp(0.15, 1.0));
      canvas.drawCircle(
        Offset(at.dx * size.width, at.dy * size.height),
        r,
        star,
      );
    }

    // Месяц рожками вверх, качается, как колыбелька (±4°, 3,2 с).
    final radius = size.shortestSide * 0.17;
    final center = Offset(size.width / 2, size.height * 0.36);
    final swing = still ? 0.0 : 0.07 * math.sin(t * 2 * math.pi / 3.2);
    canvas
      ..save()
      ..translate(center.dx, center.dy - radius * 1.6)
      ..rotate(swing)
      ..translate(-center.dx, -(center.dy - radius * 1.6));
    final outer = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    final inner = Path()
      ..addOval(
        Rect.fromCircle(
          center: center.translate(0, -radius * 0.42),
          radius: radius * 0.94,
        ),
      );
    final crescent = Path.combine(PathOperation.difference, outer, inner);
    canvas
      ..drawPath(
        crescent,
        Paint()
          ..color = const Color(0x66FFD98A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      )
      ..drawPath(crescent, Paint()..color = const Color(0xFFFFE6A8))
      ..restore();
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.still != still || old.position != position;
}

/// Золото, которым кончился ролик, под карточкой «Родился малыш!»: держится,
/// пока карточка проявляется ([cardIn], 0,4 с), затем тает ([melt], 0,6 с)
/// — за ним игровая (раскадровка 12.12, «Что игрок видит после ролика»).
class BirthGoldMelt extends StatefulWidget {
  const BirthGoldMelt({super.key});

  /// За сколько карточка проявляется поверх золота.
  static const Duration cardIn = Duration(milliseconds: 400);

  /// За сколько золото тает после этого.
  static const Duration melt = Duration(milliseconds: 600);

  @override
  State<BirthGoldMelt> createState() => _BirthGoldMeltState();
}

class _BirthGoldMeltState extends State<BirthGoldMelt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: BirthGoldMelt.cardIn + BirthGoldMelt.melt,
  )..forward();

  late final Animation<double> _opacity = Tween<double>(begin: 1, end: 0)
      .animate(
        CurvedAnimation(
          parent: _t,
          curve: Interval(
            BirthGoldMelt.cardIn.inMilliseconds /
                (BirthGoldMelt.cardIn + BirthGoldMelt.melt).inMilliseconds,
            1,
            curve: Curves.easeInOut,
          ),
        ),
      );

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (context, _) => _opacity.value == 0
          ? const SizedBox.shrink()
          : ColoredBox(
              key: const ValueKey('birth-gold-melt'),
              color: kBirthGold.withValues(alpha: _opacity.value),
            ),
    );
  }
}
