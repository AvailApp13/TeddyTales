import 'package:flutter/material.dart';

import '../bear/bear.dart';
import '../bear/rive_bear_trial.dart' show BearFaceCue, RiveBearTrial;
import '../theme/app_colors.dart';

/// Портрет героя игрока в профиле (заказчик 06.12, тест U-18: «портрет
/// своего героя из игрового мишки»): живой Rive-мишка из комнаты — голова в
/// капюшоне и плечи в круге. Дышит и моргает, своих разбивок и эмоций не
/// начинает ([RiveBearTrial.holdStill]) — голова не уходит из круга.
/// Касания не ловит: это портрет, а не мишка для игры.
///
/// Герой — настоящий, с сервера (КП 2.4): проверочная плитка «Мальчик /
/// Девочка» его не меняет ([RiveBearTrial.keepSkin]), как и строку
/// «SLOW · мех Milk Tea» под портретом.
class HeroPortrait extends StatefulWidget {
  const HeroPortrait({
    super.key,
    required this.skin,
    this.trait = BearTrait.active,
    this.size = 96,
  });

  final BearSkin skin;

  /// Характер — портрет дышит и моргает в его покое, как мишка в комнате.
  final BearTrait trait;

  /// Диаметр круга.
  final double size;

  /// Что попадает в круг — в точках артборда рига 1024 × 1024: центр
  /// между ушами и плечами и радиус (замер 06.12 по кадрам игровой: уши и
  /// бант ~ 180–300, рот 504, плечи ~ 560–620).
  static const Offset center = Offset(516, 400);
  static const double radius = 268;

  /// Где в круге диаметра [size] стоит артборд целиком: левый верхний угол
  /// и сторона.
  static Rect boardIn(double size) {
    final k = size / (2 * radius);
    return Rect.fromLTWH(
      size / 2 - center.dx * k,
      size / 2 - center.dy * k,
      1024 * k,
      1024 * k,
    );
  }

  @override
  State<HeroPortrait> createState() => _HeroPortraitState();
}

class _HeroPortraitState extends State<HeroPortrait> {
  /// Своя «подсказка» выражений: эмоции главного экрана в портрет не идут.
  final BearFaceCue _cue = BearFaceCue();

  @override
  void dispose() {
    _cue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.size;
    final board = HeroPortrait.boardIn(d);
    return Container(
      key: const ValueKey('profile-portrait'),
      width: d,
      height: d,
      // Тёплый фон, как стены комнаты, — мишка не висит в пустоте.
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: Alignment(0, -0.2),
          colors: [Color(0xFFFFF3E6), Color(0xFFF3DCC8)],
        ),
      ),
      // Кайма поверх мишка: под ней не видно его края у круга.
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.sageSoft, width: 2),
      ),
      child: ClipOval(
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: board,
              child: IgnorePointer(
                child: RiveBearTrial(
                  cue: _cue,
                  skin: widget.skin,
                  keepSkin: true,
                  trait: widget.trait,
                  holdStill: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
