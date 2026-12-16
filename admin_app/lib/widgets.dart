import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

/// Заголовок экрана как в макете: крупно, слева, справа — кнопки.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.trailing = const [], this.info});
  final String title;
  final List<Widget> trailing;
  final bool? info;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
    child: Row(children: [
      Flexible(
        child: Text(title,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
      ),
      const Spacer(),
      ...trailing,
    ]),
  );
}

/// Плитка с крупным числом.
class NumTile extends StatelessWidget {
  const NumTile(this.value, this.label, {super.key, this.color, this.highlight = false, this.badge});
  final String value, label;
  final Color? color;
  final bool highlight;
  final String? badge;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 10, 8, 9),
    constraints: const BoxConstraints(minHeight: 70),
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: highlight ? C.honey : C.line, width: highlight ? 2 : 1),
    ),
    child: Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color ?? C.text)),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11.5, color: C.muted, height: 1.2)),
      ]),
      if (badge != null) Positioned(right: 0, top: 0, child: Text(badge!, style: const TextStyle(fontSize: 14))),
    ]),
  );
}

class TileRow extends StatelessWidget {
  const TileRow(this.tiles, {super.key});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    child: IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 7),
          Expanded(child: tiles[i]),
        ],
      ]),
    ),
  );
}

/// Чипс-фильтр.
class FilterChipX extends StatelessWidget {
  const FilterChipX(this.label, {super.key, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: on ? C.text : C.card2,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? const Color(0xFF111111) : C.text)),
    ),
  );
}

class ChipStrip extends StatelessWidget {
  const ChipStrip(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 7),
      itemBuilder: (_, i) => Center(child: children[i]),
    ),
  );
}

enum TagTone { plain, pink, blue, honey, green, red, yellow }

/// Маленькая метка в карточке.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.tone = TagTone.plain, this.size = 11.5});
  final String text;
  final TagTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      TagTone.plain => (C.card2, const Color(0xFFCFD0D8)),
      TagTone.pink => (C.pink, Colors.white),
      TagTone.blue => (C.blueBg, C.blue),
      TagTone.honey => (C.honeyBg, C.honey),
      TagTone.green => (C.greenBg, C.green),
      TagTone.red => (C.redBg, C.red),
      TagTone.yellow => (C.yellowBg, C.yellow),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// Раздел карточки: заголовок капслоком и строки.
class Section extends StatelessWidget {
  const Section(this.title, this.children, {super.key, this.padBottom = 6});
  final String? title;
  final List<Widget> children;
  final double padBottom;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(14, 0, 14, 9),
    padding: EdgeInsets.fromLTRB(14, 12, 14, padBottom),
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: C.line),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(title!.toUpperCase(),
              style: const TextStyle(fontSize: 12, letterSpacing: 1.3, color: C.muted, fontWeight: FontWeight.w600)),
        ),
      ...children,
    ]),
  );
}

/// Строка со значком: «📱 iPhone 15 Pro · iOS 18.2», справа — метка.
class IconLine extends StatelessWidget {
  const IconLine(this.icon, this.title, {super.key, this.sub, this.trailing, this.onTap});
  final String icon, title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        SizedBox(width: 26, child: Text(icon, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.25)),
            if (sub != null)
              Text(sub!, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.3)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ]),
    ),
  );
}

/// Строка «Ключ — значение».
class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.vColor, this.onTap});
  final String k;
  final String v;
  final Color? vColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: const TextStyle(fontSize: 14, color: C.muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(v,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: vColor ?? C.text)),
        ),
      ]),
    ),
  );
}

/// Аватар — мишка игрока (мальчик или девочка) с флагом страны.
class BearAvatar extends StatelessWidget {
  const BearAvatar({super.key, required this.skin, this.country, this.size = 52});
  final String? skin;
  final String? country;
  final double size;

  @override
  Widget build(BuildContext context) {
    final girl = skin == 'girl';
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: girl ? const Color(0xFF4B2C3A) : const Color(0xFF2C3A52),
          ),
          clipBehavior: Clip.antiAlias,
          child: skin == null
              ? Center(child: Text('?', style: TextStyle(fontSize: size * 0.4, color: C.muted)))
              : Image.asset(girl ? 'assets/avatars/av_girl.png' : 'assets/avatars/av_boy.png',
                  fit: BoxFit.cover),
        ),
        if (country != null)
          Positioned(
            right: -4,
            bottom: -3,
            child: Text(flagOf(country), style: TextStyle(fontSize: size * 0.32, height: 1)),
          ),
      ]),
    );
  }
}

/// Кольцо показателя ухода (0–100).
class StatRing extends StatelessWidget {
  const StatRing(this.label, this.value, this.color, {super.key});
  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(children: [
    SizedBox(
      width: 52,
      height: 52,
      child: CustomPaint(
        painter: _RingPainter((value ?? 0) / 100, color),
        child: Center(
          child: Text(value == null ? '—' : '${value!.round()}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ),
      ),
    ),
    const SizedBox(height: 4),
    Text(label, style: const TextStyle(fontSize: 11.5, color: C.muted)),
  ]);
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f, this.color);
  final double f;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(3, 3, size.width - 6, size.height - 6);
    final track = Paint()
      ..color = const Color(0xFF2C2D36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawArc(r, 0, 2 * math.pi, false, track);
    if (f > 0) {
      canvas.drawArc(
        r,
        -math.pi / 2,
        2 * math.pi * f.clamp(0, 1),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.f != f || old.color != color;
}

/// Что показать, пока грузится, при ошибке и когда пусто.
class StateView extends StatelessWidget {
  const StateView.loading({super.key}) : message = null, retry = null, icon = null;
  const StateView.error(this.message, {super.key, this.retry}) : icon = '⚠️';
  const StateView.empty(this.message, {super.key, this.icon = '🧸'}) : retry = null;

  final String? message;
  final VoidCallback? retry;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    if (message == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Text(icon!, style: const TextStyle(fontSize: 34)),
        const SizedBox(height: 10),
        Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 14.5, height: 1.4)),
        if (retry != null) ...[
          const SizedBox(height: 14),
          TextButton(onPressed: retry, child: const Text('Повторить')),
        ],
      ]),
    );
  }
}

/// Большая кнопка: градиентная (главное действие) или серая.
class BigButton extends StatelessWidget {
  const BigButton(this.label, {super.key, this.onTap, this.primary = false});
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: primary ? null : C.card2,
            gradient: primary ? C.gradient : null,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: primary ? Colors.white : C.text)),
        ),
      ),
    );
  }
}

/// Пилюля в заголовке («Пекин · UTC+8 ▾»).
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.onTap, this.color, this.bg});
  final String text;
  final VoidCallback? onTap;
  final Color? color, bg;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bg ?? C.card2, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color ?? C.muted)),
    ),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
