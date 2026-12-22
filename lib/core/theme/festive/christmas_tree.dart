import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'festive_settings.dart';

/// Painted Christmas tree with blinking ornaments and a glowing star.
class ChristmasTree extends StatefulWidget {
  final double size;

  const ChristmasTree({super.key, this.size = 56});

  @override
  State<ChristmasTree> createState() => _ChristmasTreeState();
}

class _ChristmasTreeState extends State<ChristmasTree>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _TreePainter(_c)),
      ),
    );
  }
}

class _TreePainter extends CustomPainter {
  final Animation<double> anim;

  _TreePainter(this.anim) : super(repaint: anim);

  static const _ornaments = [
    Offset(0.42, 0.40),
    Offset(0.58, 0.48),
    Offset(0.36, 0.60),
    Offset(0.62, 0.66),
    Offset(0.48, 0.72),
    Offset(0.30, 0.78),
    Offset(0.70, 0.80),
  ];

  static const _colors = [
    FestiveColors.red,
    FestiveColors.gold,
    Color(0xFF42A5F5),
    Color(0xFFEC407A),
  ];

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final t = anim.value;

    // Trunk
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.84, w * 0.12, h * 0.13),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF6D4C41),
    );

    // Three tiers of branches
    final green = Paint()..color = const Color(0xFF2E7D32);
    final dark = Paint()..color = const Color(0xFF1B5E20);
    void tier(double top, double bottom, double half, Paint p) {
      final path = Path()
        ..moveTo(w * 0.5, h * top)
        ..lineTo(w * (0.5 + half), h * bottom)
        ..quadraticBezierTo(
          w * 0.5,
          h * (bottom + 0.05),
          w * (0.5 - half),
          h * bottom,
        )
        ..close();
      canvas.drawPath(path, p);
    }

    tier(0.48, 0.88, 0.42, dark);
    tier(0.30, 0.70, 0.34, green);
    tier(0.12, 0.50, 0.25, green);

    // Garland
    final garland = Paint()
      ..color = FestiveColors.gold.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, w * 0.025);
    final g = Path()
      ..moveTo(w * 0.30, h * 0.46)
      ..quadraticBezierTo(w * 0.5, h * 0.56, w * 0.68, h * 0.44)
      ..moveTo(w * 0.22, h * 0.68)
      ..quadraticBezierTo(w * 0.5, h * 0.80, w * 0.80, h * 0.64);
    canvas.drawPath(g, garland);

    // Blinking ornaments
    final o = Paint();
    for (var i = 0; i < _ornaments.length; i++) {
      final blink =
          (math.sin((t + i / _ornaments.length) * math.pi * 2) + 1) / 2;
      final base = _colors[i % _colors.length];
      final c = Offset(_ornaments[i].dx * w, _ornaments[i].dy * h);
      o.color = base.withValues(alpha: 0.25 * blink);
      canvas.drawCircle(c, w * 0.07, o);
      o.color = Color.lerp(base.withValues(alpha: 0.55), base, blink)!;
      canvas.drawCircle(c, w * 0.04, o);
    }

    // Glowing star
    final pulse = (math.sin(t * math.pi * 2) + 1) / 2;
    final star = Offset(w * 0.5, h * 0.12);
    canvas.drawCircle(
      star,
      w * (0.10 + 0.05 * pulse),
      Paint()
        ..color = FestiveColors.gold.withValues(alpha: 0.25 + 0.2 * pulse),
    );
    canvas.drawPath(
      _starPath(star, w * 0.10, w * 0.045),
      Paint()..color = FestiveColors.gold,
    );
  }

  static Path _starPath(Offset c, double outer, double inner) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(covariant _TreePainter oldDelegate) => false;
}

/// Small painted Santa hat to sit on top of an avatar or icon.
class SantaHat extends StatelessWidget {
  final double width;

  const SantaHat({super.key, this.width = 34});

  @override
  Widget build(BuildContext context) {
    if (!FestiveSettings.inSeason()) return const SizedBox.shrink();
    return SizedBox(
      width: width,
      height: width * 0.8,
      child: const CustomPaint(painter: _HatPainter()),
    );
  }
}

class _HatPainter extends CustomPainter {
  const _HatPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final red = Paint()..color = FestiveColors.red;
    final white = Paint()..color = Colors.white;
    final hat = Path()
      ..moveTo(w * 0.12, h * 0.78)
      ..quadraticBezierTo(w * 0.30, h * 0.05, w * 0.78, h * 0.20)
      ..quadraticBezierTo(w * 0.70, h * 0.45, w * 0.90, h * 0.78)
      ..close();
    canvas.drawPath(hat, red);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.70, w * 0.92, h * 0.22),
        Radius.circular(h * 0.11),
      ),
      white,
    );
    canvas.drawCircle(Offset(w * 0.82, h * 0.20), w * 0.11, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Candy-cane striped progress bar (value 0..1), gently moving stripes.
class CandyCaneBar extends StatefulWidget {
  final double value;
  final double height;

  const CandyCaneBar({super.key, required this.value, this.height = 8});

  @override
  State<CandyCaneBar> createState() => _CandyCaneBarState();
}

class _CandyCaneBarState extends State<CandyCaneBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.height),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: CustomPaint(painter: _CanePainter(_c, widget.value.clamp(0, 1))),
      ),
    );
  }
}

class _CanePainter extends CustomPainter {
  final Animation<double> anim;
  final double value;

  _CanePainter(this.anim, this.value) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
      Offset.zero & s,
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    final filled = Rect.fromLTWH(0, 0, s.width * value, s.height);
    canvas.save();
    canvas.clipRect(filled);
    canvas.drawRect(filled, Paint()..color = Colors.white);
    final stripe = Paint()..color = FestiveColors.red;
    final step = s.height * 2;
    final shift = anim.value * step;
    for (double x = -step * 2 + shift; x < s.width + step; x += step) {
      final p = Path()
        ..moveTo(x, s.height)
        ..lineTo(x + s.height, 0)
        ..lineTo(x + s.height * 2, 0)
        ..lineTo(x + s.height, s.height)
        ..close();
      canvas.drawPath(p, stripe);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CanePainter oldDelegate) =>
      oldDelegate.value != value;
}
