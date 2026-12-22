import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'festive_settings.dart';

/// Light falling-snow layer drawn above every screen.
///
/// It never takes touches (IgnorePointer), draws a small fixed number of
/// flakes with one CustomPainter, and stops its ticker when switched off.
class SnowfallOverlay extends StatelessWidget {
  final Widget child;

  /// Only true when an admin is signed in.
  final bool enabled;

  const SnowfallOverlay({super.key, required this.child, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    if (!enabled || !FestiveSettings.inSeason()) return child;
    return Stack(
      children: [
        child,
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(child: RepaintBoundary(child: _StringLights())),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: FestiveSettings.snowEnabled,
          builder: (context, enabled, _) => enabled
              ? const Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(child: _Snowfall()),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _Snowfall extends StatefulWidget {
  const _Snowfall();

  @override
  State<_Snowfall> createState() => _SnowfallState();
}

class _Flake {
  double x; // 0..1 of width
  double y; // 0..1 of height
  final double radius;
  final double speed; // fraction of height per second
  final double drift; // sway amplitude (fraction of width)
  final double phase;
  final double opacity;

  _Flake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.phase,
    required this.opacity,
  });
}

class _SnowfallState extends State<_Snowfall>
    with SingleTickerProviderStateMixin {
  static const int _flakeCount = 38;
  final math.Random _random = math.Random();
  late final List<_Flake> _flakes;
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _flakes = List.generate(_flakeCount, (_) => _newFlake(randomY: true));
    _ticker = createTicker(_tick)..start();
  }

  _Flake _newFlake({bool randomY = false}) => _Flake(
    x: _random.nextDouble(),
    y: randomY ? _random.nextDouble() : -0.05,
    radius: 1.2 + _random.nextDouble() * 2.6,
    speed: 0.035 + _random.nextDouble() * 0.06,
    drift: 0.004 + _random.nextDouble() * 0.012,
    phase: _random.nextDouble() * math.pi * 2,
    opacity: 0.45 + _random.nextDouble() * 0.45,
  );

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt <= 0 || dt > 0.5) return;
    for (var i = 0; i < _flakes.length; i++) {
      final f = _flakes[i];
      f.y += f.speed * dt;
      if (f.y > 1.05) _flakes[i] = _newFlake();
    }
    _time.value = elapsed.inMicroseconds / 1e6;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SnowPainter(_flakes, _time),
      size: Size.infinite,
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Flake> flakes;
  final ValueNotifier<double> time;
  final Paint _paint = Paint()..isAntiAlias = true;

  _SnowPainter(this.flakes, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    for (final f in flakes) {
      final dx = math.sin(t * 1.3 + f.phase) * f.drift * size.width;
      final center = Offset(f.x * size.width + dx, f.y * size.height);
      if (f.radius > 2.9) {
        // Bigger flakes: a six-armed crystal that slowly turns.
        _drawCrystal(canvas, center, f.radius * 2.2, t * 0.6 + f.phase, f.opacity);
      } else {
        // Small flakes: soft icy-blue dots, visible on white and on colour.
        _paint
          ..style = PaintingStyle.fill
          ..color = const Color(0xFFB9D3EA).withValues(alpha: f.opacity * 0.9);
        canvas.drawCircle(center, f.radius, _paint);
        _paint.color = Colors.white.withValues(alpha: f.opacity);
        canvas.drawCircle(center, f.radius * 0.55, _paint);
      }
    }
  }

  void _drawCrystal(Canvas canvas, Offset c, double r, double rot, double o) {
    _paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4
      ..color = const Color(0xFF8FB8DC).withValues(alpha: o);
    for (var i = 0; i < 6; i++) {
      final a = rot + i * math.pi / 3;
      final dir = Offset(math.cos(a), math.sin(a));
      final tip = c + dir * r;
      canvas.drawLine(c, tip, _paint);
      // Little side branches
      final mid = c + dir * (r * 0.55);
      final b1 = Offset(math.cos(a + 0.7), math.sin(a + 0.7)) * (r * 0.3);
      final b2 = Offset(math.cos(a - 0.7), math.sin(a - 0.7)) * (r * 0.3);
      canvas.drawLine(mid, mid + b1, _paint);
      canvas.drawLine(mid, mid + b2, _paint);
    }
    _paint.style = PaintingStyle.fill;
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => false;
}

/// Twinkling string of coloured bulbs along the top of every screen.
class _StringLights extends StatefulWidget {
  const _StringLights();

  @override
  State<_StringLights> createState() => _StringLightsState();
}

class _StringLightsState extends State<_StringLights>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 22,
      child: CustomPaint(painter: _LightsPainter(_c, top)),
    );
  }
}

class _LightsPainter extends CustomPainter {
  final Animation<double> anim;
  final double top;

  _LightsPainter(this.anim, this.top) : super(repaint: anim);

  static const _bulbColors = [
    Color(0xFFFF5252),
    Color(0xFFFFD740),
    Color(0xFF69F0AE),
    Color(0xFF40C4FF),
    Color(0xFFFF80AB),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 34.0;
    final count = (size.width / spacing).ceil() + 1;
    final wire = Paint()
      ..color = const Color(0xFF1B3D2B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()..moveTo(0, top + 3);
    for (var i = 0; i < count; i++) {
      final x0 = i * spacing;
      path.quadraticBezierTo(x0 + spacing / 2, top + 11, x0 + spacing, top + 3);
    }
    canvas.drawPath(path, wire);

    final t = anim.value;
    final bulb = Paint();
    for (var i = 0; i < count; i++) {
      final x = i * spacing + spacing / 2;
      final y = top + 9.5;
      final on = ((t * 3 + i * 0.4) % 1.0) < 0.55;
      final color = _bulbColors[i % _bulbColors.length];
      if (on) {
        bulb.color = color.withValues(alpha: 0.35);
        canvas.drawCircle(Offset(x, y + 4), 7, bulb);
      }
      bulb.color = on ? color : color.withValues(alpha: 0.45);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y + 4), width: 6, height: 9),
        bulb,
      );
      bulb.color = const Color(0xFF455A64);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, y - 0.5), width: 4, height: 3),
        bulb,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LightsPainter oldDelegate) => false;
}
