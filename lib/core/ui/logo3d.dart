import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'depth.dart';

/// The app's logo mark (navy frame with the bright blue corner block),
/// drawn as a solid 3D object in code. It turns slowly on its own, can be
/// spun with a finger (with momentum) and hops when tapped. No image files.
class Logo3D extends StatefulWidget {
  final double size;
  const Logo3D({super.key, this.size = 150});

  @override
  State<Logo3D> createState() => _Logo3DState();
}

class _Logo3DState extends State<Logo3D> with TickerProviderStateMixin {
  // Continuous turning angle (radians) driven by a ticker-based controller.
  late final AnimationController _spin = AnimationController.unbounded(vsync: this);
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  static const double _restTilt = -0.244; // 14 degrees
  double _tiltX = _restTilt;
  static const double _idleSpeed = 0.9; // radians per second

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _idle());
  }

  late final Ticker _idleTicker = createTicker(_tickIdle);
  Duration _last = Duration.zero;

  void _idle() {
    if (!mounted || reduceMotion(context)) return;
    _last = Duration.zero;
    if (!_idleTicker.isActive) _idleTicker.start();
  }

  // Slower while the logo faces the viewer, quicker past its thin side, so
  // it is seen from the front most of the time.
  void _tickIdle(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt <= 0 || dt > 0.1) return;
    final a = _spin.value;
    _spin.value = a + _idleSpeed * (1 - 0.45 * math.cos(a)) * dt;
  }

  void _fling(double velocity) {
    // Spin with the finger's speed, slow down, then go back to idle turning.
    _idleTicker.stop();
    final sim = FrictionSimulation(0.35, _spin.value, velocity);
    _spin.animateWith(sim).whenCompleteOrCancel(() {
      if (mounted && !_spin.isAnimating) _idle();
    });
  }

  @override
  void dispose() {
    _idleTicker.dispose();
    _spin.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Semantics(
      label: 'Intellekt logo',
      image: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          _hop.forward(from: 0);
          _fling(_spin.velocity.abs() < 4 ? 9 : _spin.velocity + 6);
        },
        onPanStart: (_) {
          _idleTicker.stop();
          _spin.stop();
        },
        onPanUpdate: (d) {
          _spin.value += d.delta.dx * 0.018;
          setState(() => _tiltX = (_tiltX - d.delta.dy * 0.01).clamp(-0.6, 0.4));
        },
        onPanEnd: (d) {
          HapticFeedback.selectionClick();
          _fling(d.velocity.pixelsPerSecond.dx * 0.018);
          setState(() => _tiltX = _restTilt);
        },
        child: SizedBox(
          width: s * 1.5,
          height: s * 1.35,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_spin, _hop]),
              builder: (context, _) {
                final h = _hop.value;
                final lift = math.sin(h * math.pi) * s * 0.16;
                return CustomPaint(
                  painter: _LogoPainter(
                    angle: _spin.value,
                    tiltX: _tiltX,
                    lift: lift,
                    squash: 1,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final double angle;
  final double tiltX;
  final double lift;
  final double squash;

  _LogoPainter({
    required this.angle,
    required this.tiltX,
    required this.lift,
    required this.squash,
  });

  static const navy = Color(0xFF070856);
  static const blue = Color(0xFF4682FF);

  // Shapes in a unit square (0..1), traced from the app icon.
  static Path _navy() {
    final outer = Path()
      ..addRRect(RRect.fromLTRBR(0, 0, 1, 1, const Radius.circular(0.2)));
    final cut = Path()
      ..addRect(const Rect.fromLTRB(0.257, 0.263, 0.734, 0.735))
      ..addRect(const Rect.fromLTRB(0.654, -0.1, 1.1, 0.364));
    return Path.combine(PathOperation.difference, outer, cut);
  }

  static Path _blue() {
    final outer = Path()
      ..addRRect(RRect.fromLTRBR(0, 0, 1, 1, const Radius.circular(0.2)));
    final block = Path()..addRect(const Rect.fromLTRB(0.737, 0, 1, 0.287));
    return Path.combine(PathOperation.intersect, outer, block);
  }

  static final Path _navyPath = _navy();
  static final Path _bluePath = _blue();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width / 1.5, size.height / 1.35);
    final center = Offset(size.width / 2, size.height / 2 - lift - unit * 0.05);

    // Ground shadow that shrinks as the logo hops.
    final shadowW = unit * (0.9 - lift / unit * 0.8) * (0.6 + 0.4 * math.cos(angle).abs());
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2 + unit * 0.58),
        width: shadowW,
        height: unit * 0.12,
      ),
      Paint()
        ..color = navy.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    const slices = 12;
    final depth = unit * 0.18;
    final facing = math.cos(angle) * math.cos(tiltX);
    // Draw the far side first so nearer slices cover it.
    final order = List<int>.generate(slices + 1, (i) => i);
    final frontIsPositive = facing >= 0;
    if (!frontIsPositive) order.setAll(0, order.reversed.toList());

    for (final i in order) {
      final z = -depth / 2 + depth * i / slices;
      final isFace = i == slices || i == 0;
      final isFront = (i == slices) == frontIsPositive;
      final m = Matrix4.translationValues(center.dx, center.dy, 0)
        ..multiply(Matrix4.identity()..setEntry(3, 2, 0.09 / unit))
        ..rotateZ(-0.21) // 12 degrees lean, like a globe
        ..rotateX(tiltX)
        ..rotateY(angle)
        ..translateByDouble(-unit / 2, -unit / 2, z, 1)
        ..scaleByDouble(unit, unit, 1, 1);
      canvas.save();
      canvas.transform(m.storage);

      // Light falls from the upper left: sides get darker as they turn away.
      final shade = isFace && isFront
          ? 0.0
          : (0.35 + 0.25 * (1 - facing.abs())).clamp(0.0, 0.6);
      final navyPaint = Paint()
        ..isAntiAlias = true
        ..color = Color.lerp(navy, Colors.black, isFace && isFront ? 0 : shade)!;
      final bluePaint = Paint()
        ..isAntiAlias = true
        ..color = Color.lerp(blue, const Color(0xFF0B2A8A), isFace && isFront ? 0 : shade + 0.1)!;

      if (isFace && isFront) {
        navyPaint.shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2EA8), navy, Color(0xFF03043A)],
          stops: [0, 0.55, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 1, 1));
        bluePaint.shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8DB2FF), blue],
        ).createShader(const Rect.fromLTWH(0.737, 0, 0.263, 0.287));
      }
      canvas.drawPath(_navyPath, navyPaint);
      canvas.drawPath(_bluePath, bluePaint);

      if (isFace && isFront) {
        // Moving glossy highlight across the front face.
        final sweep = ((math.sin(angle) + 1) / 2);
        canvas.save();
        canvas.clipPath(Path.combine(PathOperation.union, _navyPath, _bluePath));
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 1, 1),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment(-1 + sweep * 2.4 - 0.7, -1),
              end: Alignment(-1 + sweep * 2.4 + 0.1, 1),
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.28),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(const Rect.fromLTWH(0, 0, 1, 1)),
        );
        canvas.restore();
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.angle != angle || old.tiltX != tiltX || old.lift != lift || old.squash != squash;
}
