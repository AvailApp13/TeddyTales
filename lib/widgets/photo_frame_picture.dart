import 'dart:io';

import 'package:flutter/material.dart';

import '../game/photo_frame.dart';

/// Фото игрока в окне рамки «мишка с сердцем» ([PhotoFrame]): фильтр
/// «Тёплый пастельный», края уходят в кремовый, от рамки внутрь — мягкая
/// тень, как будто фото лежит за рамкой (макет `24-2-photo-filters.jpg`).
/// Занимает всё, что ему дали, и обрезается по скруглению [radius].
class PhotoFramePicture extends StatelessWidget {
  const PhotoFramePicture({super.key, required this.file, this.radius = 0});

  final File file;

  /// Скругление окна, логические точки.
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColorFiltered(
            colorFilter: const ColorFilter.matrix(PhotoFrame.warmPastel),
            child: Image.file(
              file,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
            ),
          ),
          // края — к кремовому цвету комнаты, не темнее
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.78,
                colors: [Color(0x00FBF3E7), Color(0x00FBF3E7), Color(0x59FBF3E7)],
                stops: [0, 0.62, 1],
              ),
            ),
          ),
          CustomPaint(painter: _InnerShade(radius)),
        ],
      ),
    );
  }
}

/// Мягкая тень от рамки внутрь окна.
class _InnerShade extends CustomPainter {
  const _InnerShade(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.shortestSide * 0.035;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 1.6
      ..color = const Color(0x593C2814)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_InnerShade old) => old.radius != radius;
}
