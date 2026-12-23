import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/colors.dart';
import 'motion.dart';

/// A short "you're in" animation played once after a successful login.
///
/// The router leaves the login page as soon as the user is set, so the
/// animation lives above the router ([LoginWelcomeLayer] in main.dart's
/// builder) and the home page loads behind it.
class LoginWelcome {
  LoginWelcome._();

  static final ValueNotifier<LoginWelcomeRequest?> request =
      ValueNotifier(null);

  /// [origin] is the global centre of the LOGIN button (null = screen centre).
  static void play(String? name, Offset? origin) {
    request.value = LoginWelcomeRequest(name ?? '', origin);
  }
}

class LoginWelcomeRequest {
  final String name;
  final Offset? origin;
  LoginWelcomeRequest(this.name, this.origin);
}

/// First word of the name, capitalised; '' when there is none.
String loginWelcomeFirstName(String name) {
  final n = name.trim();
  if (n.isEmpty) return '';
  final first = n.split(RegExp(r'\s+')).first;
  return first[0].toUpperCase() + first.substring(1).toLowerCase();
}

class LoginWelcomeLayer extends StatefulWidget {
  const LoginWelcomeLayer({super.key});

  static const Duration duration = Duration(milliseconds: 1200);

  @override
  State<LoginWelcomeLayer> createState() => _LoginWelcomeLayerState();
}

class _LoginWelcomeLayerState extends State<LoginWelcomeLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: LoginWelcomeLayer.duration)
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && mounted) {
            setState(() => _current = null);
          }
        });

  LoginWelcomeRequest? _current;

  @override
  void initState() {
    super.initState();
    LoginWelcome.request.addListener(_onRequest);
  }

  void _onRequest() {
    final r = LoginWelcome.request.value;
    if (r == null || !mounted) return;
    LoginWelcome.request.value = null;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return;
    HapticFeedback.lightImpact();
    setState(() => _current = r);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    LoginWelcome.request.removeListener(_onRequest);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _current;
    if (r == null) return const SizedBox.shrink();
    final first = loginWelcomeFirstName(r.name);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        final grow = AppMotion.emphasized.transform((t / 0.28).clamp(0.0, 1.0));
        final tick =
            Curves.easeOut.transform(((t - 0.24) / 0.20).clamp(0.0, 1.0));
        final text =
            AppMotion.decelerate.transform(((t - 0.32) / 0.20).clamp(0.0, 1.0));
        final open =
            Curves.easeInCubic.transform(((t - 0.76) / 0.24).clamp(0.0, 1.0));
        return LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          final origin = r.origin ?? size.center(Offset.zero);
          // Tick and text fade out just before the hole opens.
          final contentOpacity =
              1 - Curves.easeIn.transform(((t - 0.66) / 0.12).clamp(0.0, 1.0));
          return Stack(
            fit: StackFit.expand,
            children: [
              // Blocks taps only while it plays (this widget exists only then).
              const ModalBarrier(dismissible: false, color: Colors.transparent),
              CustomPaint(
                painter: _WelcomePainter(
                  origin: origin,
                  grow: grow,
                  open: open,
                ),
              ),
              Opacity(
                opacity: contentOpacity,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 96,
                          height: 96,
                          child: CustomPaint(painter: _TickPainter(tick)),
                        ),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: text,
                          child: Transform.translate(
                            offset: Offset(0, 14 * (1 - text)),
                            child: DefaultTextStyle(
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.none,
                                letterSpacing: 0.2,
                              ),
                              child: Text(
                                first.isEmpty ? 'Welcome' : 'Welcome, $first',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        });
      },
    );
  }
}

class _WelcomePainter extends CustomPainter {
  final Offset origin;
  final double grow;
  final double open;
  _WelcomePainter({required this.origin, required this.grow, required this.open});

  double _farthest(Offset p, Size s) => [
        p,
        p - Offset(s.width, 0),
        p - Offset(0, s.height),
        p - Offset(s.width, s.height),
      ].map((o) => o.distance).reduce(math.max);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [AppTones.royal, AppColors.primary],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect);
    final fill = Path()
      ..addOval(Rect.fromCircle(
          center: origin, radius: _farthest(origin, size) * grow));
    var shape = Path.combine(PathOperation.intersect, fill, Path()..addRect(rect));
    if (open > 0) {
      final c = size.center(Offset.zero);
      final hole = Path()
        ..addOval(Rect.fromCircle(center: c, radius: _farthest(c, size) * open));
      shape = Path.combine(PathOperation.difference, shape, hole);
    }
    canvas.drawPath(shape, paint);
  }

  @override
  bool shouldRepaint(_WelcomePainter o) =>
      o.grow != grow || o.open != open || o.origin != origin;
}

class _TickPainter extends CustomPainter {
  final double draw;
  _TickPainter(this.draw);

  @override
  void paint(Canvas canvas, Size size) {
    if (draw <= 0) return;
    final w = size.width;
    final p1 = Offset(w * 0.18, w * 0.52);
    final p2 = Offset(w * 0.42, w * 0.75);
    final p3 = Offset(w * 0.84, w * 0.28);
    final a = (p2 - p1).distance;
    final total = a + (p3 - p2).distance;
    final len = total * draw;
    final path = Path()..moveTo(p1.dx, p1.dy);
    if (len <= a) {
      final q = Offset.lerp(p1, p2, len / a)!;
      path.lineTo(q.dx, q.dy);
    } else {
      path.lineTo(p2.dx, p2.dy);
      final q = Offset.lerp(p2, p3, (len - a) / (total - a))!;
      path.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.draw != draw;
}
