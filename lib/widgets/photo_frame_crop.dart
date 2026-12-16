import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../game/photo_frame.dart';
import '../l10n/l10n.dart';
import 'glass_panel.dart';
import 'top_toast.dart';

/// Откуда берётся фото для рамки.
enum PhotoFrameSource { camera, gallery }

/// Итог экрана подгонки: готовое фото окна или «переснять».
class PhotoCropResult {
  const PhotoCropResult.done(Uint8List this.bytes) : retake = false;
  const PhotoCropResult.retake() : bytes = null, retake = true;

  final Uint8List? bytes;
  final bool retake;
}

/// Снять фото камерой или выбрать из галереи, подогнать по сетке
/// ([PhotoFrameCropScreen]) и положить в рамку «мишка с сердцем»
/// ([PhotoFrame]). «Переснять» открывает камеру (галерею) снова; отмена на
/// любом шаге оставляет рамку как была. [nav], [toasts] и [l10n] берутся
/// заранее, до закрытия окна вещи: после него его контекста уже нет.
Future<void> pickPhotoForFrame({
  required NavigatorState nav,
  required TopToasts toasts,
  required AppLocalizations l10n,
  required PhotoFrameSource source,
  ImagePicker? picker,
}) async {
  final pick = picker ?? ImagePicker();
  while (true) {
    XFile? shot;
    try {
      shot = await pick.pickImage(
        source: source == PhotoFrameSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 92,
        preferredCameraDevice: CameraDevice.rear,
      );
    } on PlatformException {
      toasts.show(l10n.photoFrameError);
      return;
    }
    if (shot == null) return;
    final bytes = await shot.readAsBytes();
    if (!nav.mounted) return;
    final result = await nav.push<PhotoCropResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoFrameCropScreen(bytes: bytes),
      ),
    );
    if (result == null) return;
    if (result.retake) continue;
    try {
      await PhotoFrame.save(result.bytes!);
    } on Exception {
      toasts.show(l10n.photoFrameError);
      return;
    }
    toasts.show(l10n.photoFrameSaved);
    return;
  }
}

/// Подгонка фото по рамке (заказчик 16.12: «сетка, которая двигается и
/// показывает, какая часть сделанного фото становится в эту рамку»): фото
/// двигают и увеличивают пальцами, сверху — сама рамка и сетка 3 × 3 в её
/// окне, вне окна затемнение. В рамку попадает то, что внутри сетки.
class PhotoFrameCropScreen extends StatefulWidget {
  const PhotoFrameCropScreen({super.key, required this.bytes});

  final Uint8List bytes;

  /// Рамка на экране: ширина — доля ширины экрана (не больше [maxFrameWidth]),
  /// середина — на [centerY] высоты.
  static const double frameShare = 0.80;
  static const double maxFrameWidth = 420;
  static const double centerY = 0.47;

  /// Сильнее всего фото увеличивается во столько раз от «впритык».
  static const double maxZoom = 6;

  /// Рамка на экране размера [screen].
  static Rect frameRect(Size screen) {
    final w = math.min(screen.width * frameShare, maxFrameWidth);
    final h = w * 512 / 388;
    return Rect.fromCenter(
      center: Offset(screen.width / 2, screen.height * centerY),
      width: w,
      height: h,
    );
  }

  /// Окно рамки на экране размера [screen].
  static Rect windowRect(Size screen) {
    final f = frameRect(screen);
    const w = PhotoFrame.window;
    return Rect.fromLTRB(
      f.left + w.left * f.width,
      f.top + w.top * f.height,
      f.left + w.right * f.width,
      f.top + w.bottom * f.height,
    );
  }

  /// Наименьший масштаб фото [image]: окно [win] закрыто целиком.
  static double coverScale(Size image, Rect win) =>
      math.max(win.width / image.width, win.height / image.height);

  /// Сдвиг фото (левый верхний угол) при масштабе [scale], поправленный так,
  /// чтобы окно [win] было закрыто фото целиком — пустых краёв в рамке нет.
  static Offset clampOffset(
    Offset offset,
    double scale,
    Size image,
    Rect win,
  ) {
    final w = image.width * scale;
    final h = image.height * scale;
    return Offset(
      offset.dx.clamp(win.right - w, win.left),
      offset.dy.clamp(win.bottom - h, win.top),
    );
  }

  /// Какая часть фото (px фото) видна в окне [win] при [offset] и [scale].
  static Rect sourceRect(Offset offset, double scale, Rect win) =>
      Rect.fromLTRB(
        (win.left - offset.dx) / scale,
        (win.top - offset.dy) / scale,
        (win.right - offset.dx) / scale,
        (win.bottom - offset.dy) / scale,
      );

  @override
  State<PhotoFrameCropScreen> createState() => _PhotoFrameCropScreenState();
}

class _PhotoFrameCropScreenState extends State<PhotoFrameCropScreen> {
  ui.Image? _image;
  Rect? _win;
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _startScale = 1;
  Offset _startFocal = Offset.zero;
  Offset _startOffset = Offset.zero;
  bool _saving = false;

  static const Color _brown = Color(0xFF3B2A1E);

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    final codec = await ui.instantiateImageCodec(widget.bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => _image = frame.image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Size get _imageSize =>
      Size(_image!.width.toDouble(), _image!.height.toDouble());

  void _fit(Rect win) {
    if (_win == win) return;
    _win = win;
    _scale = PhotoFrameCropScreen.coverScale(_imageSize, win);
    _offset =
        win.center -
        Offset(_imageSize.width, _imageSize.height) * (_scale / 2);
  }

  void _onScaleStart(ScaleStartDetails d) {
    _startScale = _scale;
    _startFocal = d.focalPoint;
    _startOffset = _offset;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final win = _win;
    if (win == null || _image == null) return;
    final min = PhotoFrameCropScreen.coverScale(_imageSize, win);
    final scale = (_startScale * d.scale).clamp(
      min,
      min * PhotoFrameCropScreen.maxZoom,
    );
    // точка фото под пальцами остаётся под пальцами
    final point = (_startFocal - _startOffset) / _startScale;
    final offset = d.focalPoint - point * scale;
    setState(() {
      _scale = scale;
      _offset = PhotoFrameCropScreen.clampOffset(
        offset,
        scale,
        _imageSize,
        win,
      );
    });
  }

  Future<void> _done() async {
    final image = _image;
    final win = _win;
    if (image == null || win == null || _saving) return;
    setState(() => _saving = true);
    final nav = Navigator.of(context);
    const out = PhotoFrame.outputSize;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      PhotoFrameCropScreen.sourceRect(_offset, _scale, win),
      Offset.zero & out,
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final cut = await picture.toImage(out.width.round(), out.height.round());
    final data = await cut.toByteData(format: ui.ImageByteFormat.png);
    cut.dispose();
    picture.dispose();
    if (!mounted || data == null) return;
    nav.pop(PhotoCropResult.done(data.buffer.asUint8List()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF14120F),
      body: LayoutBuilder(
        builder: (context, c) {
          final screen = Size(c.maxWidth, c.maxHeight);
          final frame = PhotoFrameCropScreen.frameRect(screen);
          final win = PhotoFrameCropScreen.windowRect(screen);
          final image = _image;
          if (image != null) _fit(win);
          return Stack(
            children: [
              if (image != null)
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('photo-crop-area'),
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _onScaleStart,
                    onScaleUpdate: _onScaleUpdate,
                    child: CustomPaint(
                      painter: _CropPainter(
                        image: image,
                        offset: _offset,
                        scale: _scale,
                        window: win,
                        radius: PhotoFrame.windowRadius * frame.width,
                      ),
                    ),
                  ),
                )
              else
                const Center(child: CircularProgressIndicator()),
              Positioned.fromRect(
                rect: frame,
                child: IgnorePointer(
                  child: Image.asset(PhotoFrame.frameAsset, fit: BoxFit.fill),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                top: pad.top + 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.photoFrameHint,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _brown,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l10n.photoFrameHintSub,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _brown,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const GlassCloseButton(),
                  ],
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: pad.bottom + 24,
                child: Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        key: const ValueKey('photo-crop-retake'),
                        label: l10n.photoFrameRetake,
                        icon: Icons.refresh_rounded,
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(
                                context,
                              ).pop(const PhotoCropResult.retake()),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: GlassButton(
                        key: const ValueKey('photo-crop-done'),
                        label: l10n.photoFrameDone,
                        icon: Icons.check_rounded,
                        primary: true,
                        onPressed: image == null || _saving ? null : _done,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Фото, затемнение вне окна, сетка 3 × 3 и обводка окна.
class _CropPainter extends CustomPainter {
  const _CropPainter({
    required this.image,
    required this.offset,
    required this.scale,
    required this.window,
    required this.radius,
  });

  final ui.Image image;
  final Offset offset;
  final double scale;
  final Rect window;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dst = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      image.width * scale,
      image.height * scale,
    );
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final win = RRect.fromRectAndRadius(window, Radius.circular(radius));
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(win);
    canvas.drawPath(dim, Paint()..color = const Color(0xAA0F0C0A));
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 1;
    for (var k = 1; k < 3; k++) {
      final x = window.left + window.width * k / 3;
      final y = window.top + window.height * k / 3;
      canvas.drawLine(Offset(x, window.top), Offset(x, window.bottom), grid);
      canvas.drawLine(Offset(window.left, y), Offset(window.right, y), grid);
    }
    canvas.drawRRect(
      win,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image ||
      old.offset != offset ||
      old.scale != scale ||
      old.window != window;
}
