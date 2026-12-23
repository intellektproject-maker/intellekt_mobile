import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'three_d/widgets.dart' as three_d;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:intellekt_mobile/core/constants/colors.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';

/// ===========================================================
/// INTELLEKT DEPTH KIT
/// ===========================================================
/// Real-perspective effects in the brand navy: tilt cards with a moving
/// shine, 3D flip cards, a 3D carousel, deep press buttons, parallax
/// backgrounds driven by scroll and the phone's tilt, and a slot for the
/// 3D scenes. Everything respects the phone's "Remove animations" setting
/// and stops when its page is hidden.
/// ===========================================================

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Matrix4 _perspective([double p = 0.0012]) => Matrix4.identity()..setEntry(3, 2, p);

// ---------------------------------------------------------------------------
// Phone tilt (EventChannel from MainActivity.kt, no package, no permission)
// ---------------------------------------------------------------------------

class DeviceTilt {
  DeviceTilt._();
  static final DeviceTilt instance = DeviceTilt._();

  static const _channel = EventChannel('intellekt/tilt');

  /// Smoothed tilt, each axis about -1..1. Zero on phones with no sensor.
  final ValueNotifier<Offset> tilt = ValueNotifier(Offset.zero);

  StreamSubscription<dynamic>? _sub;
  int _users = 0;
  bool _unavailable = false;

  void acquire() {
    _users++;
    if (_sub != null || _unavailable) return;
    try {
      _sub = _channel.receiveBroadcastStream().listen(
        (event) {
          if (event is List && event.length >= 2) {
            final x = (event[0] as num).toDouble().clamp(-1.0, 1.0);
            final y = (event[1] as num).toDouble().clamp(-1.0, 1.0);
            final t = tilt.value;
            // Low-pass filter so the background glides instead of jittering.
            tilt.value = Offset(t.dx + (x - t.dx) * 0.18, t.dy + (y - t.dy) * 0.18);
            three_d.deviceTilt.value = tilt.value;
          }
        },
        onError: (_) => _stop(unavailable: true),
        onDone: () => _stop(unavailable: true),
        cancelOnError: true,
      );
    } catch (_) {
      _unavailable = true;
    }
  }

  void release() {
    _users = math.max(0, _users - 1);
    if (_users == 0) _stop();
  }

  void _stop({bool unavailable = false}) {
    _sub?.cancel();
    _sub = null;
    if (unavailable) _unavailable = true;
  }
}

// ---------------------------------------------------------------------------
// Parallax background: brand layers that move with scroll and tilt
// ---------------------------------------------------------------------------

/// Layered brand background. Layers drift at different speeds when the
/// child scrolls and when the phone is tilted. The sensor is switched off
/// while the page is hidden.
class ParallaxBackground extends StatefulWidget {
  final Widget child;
  final bool dark;

  const ParallaxBackground({super.key, required this.child, this.dark = false});

  @override
  State<ParallaxBackground> createState() => _ParallaxBackgroundState();
}

class _ParallaxBackgroundState extends State<ParallaxBackground> {
  final ValueNotifier<double> _scroll = ValueNotifier(0);
  ValueListenable<bool>? _ticker;
  bool _listening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticker?.removeListener(_sync);
    _ticker = TickerMode.getNotifier(context)..addListener(_sync);
    _sync();
  }

  void _sync() {
    final want = (_ticker?.value ?? true) && !reduceMotion(context);
    if (want == _listening) return;
    _listening = want;
    want ? DeviceTilt.instance.acquire() : DeviceTilt.instance.release();
  }

  @override
  void dispose() {
    _ticker?.removeListener(_sync);
    if (_listening) DeviceTilt.instance.release();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
          _scroll.value = n.metrics.pixels;
        }
        return false;
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _ParallaxPainter(
                _scroll,
                DeviceTilt.instance.tilt,
                widget.dark,
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _ParallaxPainter extends CustomPainter {
  final ValueListenable<double> scroll;
  final ValueListenable<Offset> tilt;
  final bool dark;

  _ParallaxPainter(this.scroll, this.tilt, this.dark)
      : super(repaint: Listenable.merge([scroll, tilt]));

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = (dark
                ? AppTones.header
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFF2F4FF), AppColors.background],
                  ))
            .createShader(rect),
    );
    final s = scroll.value;
    final t = tilt.value;
    // (relative x, relative y, radius factor, colour, alpha, depth)
    final layers = <(double, double, double, Color, double, double)>[
      (0.10, 0.06, 0.55, AppTones.mist, dark ? 0.18 : 0.75, 0.15),
      (0.95, 0.30, 0.42, AppTones.periwinkle, dark ? 0.35 : 0.22, 0.35),
      (0.20, 0.62, 0.38, const Color(0xFFB9E3FF), dark ? 0.22 : 0.40, 0.55),
      (0.85, 0.92, 0.50, AppTones.royal, dark ? 0.40 : 0.10, 0.80),
    ];
    final base = math.max(size.width, size.height);
    for (final (x, y, r, c, a, d) in layers) {
      final center = Offset(
        size.width * x - t.dx * 26 * d,
        size.height * y - s * 0.35 * d + t.dy * 18 * d,
      );
      final radius = base * r * 0.6;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [c.withValues(alpha: a), c.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    // Fine dotted grid on the nearest layer, for depth.
    final dot = Paint()
      ..color = (dark ? Colors.white : AppTones.royal)
          .withValues(alpha: dark ? 0.07 : 0.05);
    const gap = 26.0;
    final ox = (-t.dx * 30) % gap;
    final oy = (-s * 0.9 + t.dy * 20) % gap;
    for (var y = oy - gap; y < size.height; y += gap) {
      for (var x = ox - gap; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 1.1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_ParallaxPainter old) => old.dark != dark;
}

// ---------------------------------------------------------------------------
// Tilt card: leans towards the finger, moving shine, shifting shadow
// ---------------------------------------------------------------------------

/// Current tilt of the nearest [TiltCard], for children that float above it.
class TiltScope extends InheritedNotifier<ValueNotifier<Offset>> {
  const TiltScope({super.key, required ValueNotifier<Offset> super.notifier, required super.child});

  static ValueListenable<Offset>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TiltScope>()?.notifier;
}

class TiltCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final double maxTilt; // radians
  final bool shine;
  final bool shadow;
  final bool haptic;

  const TiltCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.maxTilt = 0.16,
    this.shine = true,
    this.shadow = true,
    this.haptic = true,
  });

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> with TickerProviderStateMixin {
  final ValueNotifier<Offset> _tilt = ValueNotifier(Offset.zero); // -1..1
  final ValueNotifier<Offset?> _light = ValueNotifier(null); // 0..1 in card
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    reverseDuration: const Duration(milliseconds: 320),
  );
  AnimationController? _spring;
  Size _size = Size.zero;

  @override
  void dispose() {
    _spring?.dispose();
    _press.dispose();
    _tilt.dispose();
    _light.dispose();
    super.dispose();
  }

  void _track(Offset local) {
    if (_size.isEmpty) return;
    final nx = (local.dx / _size.width).clamp(0.0, 1.0);
    final ny = (local.dy / _size.height).clamp(0.0, 1.0);
    _spring?.stop();
    _tilt.value = Offset(nx * 2 - 1, ny * 2 - 1);
    _light.value = Offset(nx, ny);
  }

  void _release() {
    _press.reverse();
    final from = _tilt.value;
    _spring?.dispose();
    final c = AnimationController.unbounded(vsync: this);
    _spring = c;
    c.addListener(() {
      final k = c.value.clamp(-0.3, 1.3);
      _tilt.value = Offset.lerp(from, Offset.zero, k)!;
      if (k > 0.7) _light.value = null;
    });
    c.animateWith(SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 260, damping: 14),
      0,
      1,
      0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final radius = widget.borderRadius;
    Widget card = LayoutBuilder(builder: (context, constraints) {
      _size = constraints.biggest.isFinite ? constraints.biggest : Size.zero;
      return TiltScope(notifier: _tilt, child: widget.child);
    });
    card = Stack(
      children: [
        card,
        if (widget.shine && !still)
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: radius,
                child: ValueListenableBuilder<Offset?>(
                  valueListenable: _light,
                  builder: (_, light, __) => AnimatedOpacity(
                    opacity: light == null ? 0 : 1,
                    duration: AppMotion.fast,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(
                            ((light?.dx ?? 0.5) * 2 - 1),
                            ((light?.dy ?? 0.5) * 2 - 1),
                          ),
                          radius: 0.9,
                          colors: [
                            Colors.white.withValues(alpha: 0.38),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    if (!still) {
      card = AnimatedBuilder(
        animation: Listenable.merge([_tilt, _press]),
        child: card,
        builder: (context, child) {
          final t = _tilt.value;
          final p = _press.value;
          final m = _perspective()
            ..rotateX(-t.dy * widget.maxTilt)
            ..rotateY(t.dx * widget.maxTilt)
            ..scaleByDouble(1 - 0.035 * p, 1 - 0.035 * p, 1, 1);
          return Transform(
            alignment: Alignment.center,
            transform: m,
            child: widget.shadow
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      boxShadow: [
                        BoxShadow(
                          color: AppTones.navy.withValues(alpha: 0.10 + 0.06 * p),
                          blurRadius: 22 - 8 * p,
                          offset: Offset(-t.dx * 10, 12 - t.dy * 8 - 6 * p),
                        ),
                      ],
                    ),
                    child: child,
                  )
                : child,
          );
        },
      );
    }
    return RepaintBoundary(
      child: Listener(
        onPointerDown: (e) {
          if (widget.haptic) HapticFeedback.selectionClick();
          _press.forward();
          _track(e.localPosition);
        },
        onPointerMove: (e) => _track(e.localPosition),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: widget.onTap,
          child: card,
        ),
      ),
    );
  }
}

/// Floats its child above the nearest [TiltCard]: it moves against the tilt
/// so it looks raised off the surface.
class FloatAbove extends StatelessWidget {
  final Widget child;
  final double lift;

  const FloatAbove({super.key, required this.child, this.lift = 8});

  @override
  Widget build(BuildContext context) {
    final tilt = TiltScope.of(context);
    if (tilt == null) return child;
    return ValueListenableBuilder<Offset>(
      valueListenable: tilt,
      child: child,
      builder: (_, t, c) => Transform.translate(
        offset: Offset(t.dx * lift, t.dy * lift),
        child: Transform.scale(scale: 1 + 0.06 * t.distance.clamp(0, 1), child: c),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D flip card
// ---------------------------------------------------------------------------

class FlipCard extends StatefulWidget {
  final Widget front;
  final Widget back;

  const FlipCard({super.key, required this.front, required this.back});

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _flip() {
    HapticFeedback.lightImpact();
    if (reduceMotion(context)) {
      _c.value = _c.value > 0.5 ? 0 : 1;
    } else {
      _c.value > 0.5 ? _c.reverse() : _c.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      hint: 'Tap to flip',
      child: GestureDetector(
        onTap: _flip,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final v = Curves.easeInOutCubic.transform(_c.value);
              final angle = v * math.pi;
              final showBack = v > 0.5;
              return Transform(
                alignment: Alignment.center,
                transform: _perspective(0.0016)..rotateY(angle),
                child: Stack(
                  children: [
                    Visibility(
                      visible: !showBack,
                      maintainState: true,
                      maintainAnimation: true,
                      maintainSize: true,
                      child: widget.front,
                    ),
                    if (showBack)
                      Positioned.fill(
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()..rotateY(math.pi),
                          child: widget.back,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D carousel: side cards turn away
// ---------------------------------------------------------------------------

class Carousel3D extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double height;
  final double viewportFraction;

  const Carousel3D({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.height = 170,
    this.viewportFraction = 0.82,
  });

  @override
  State<Carousel3D> createState() => _Carousel3DState();
}

class _Carousel3DState extends State<Carousel3D> {
  late final PageController _pc = PageController(viewportFraction: widget.viewportFraction);
  int _page = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: widget.height,
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.itemCount,
            onPageChanged: (i) {
              HapticFeedback.selectionClick();
              setState(() => _page = i);
            },
            itemBuilder: (context, i) => AnimatedBuilder(
              animation: _pc,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: widget.itemBuilder(context, i),
              ),
              builder: (context, child) {
                double d = 0;
                if (_pc.hasClients && _pc.position.haveDimensions) {
                  d = (_pc.page ?? 0) - i;
                } else {
                  d = (_page - i).toDouble();
                }
                d = d.clamp(-1.0, 1.0);
                return Transform(
                  alignment: d > 0 ? Alignment.centerRight : Alignment.centerLeft,
                  transform: _perspective(0.0015)
                    ..rotateY(d * 0.55)
                    ..scaleByDouble(1 - d.abs() * 0.12, 1 - d.abs() * 0.12, 1, 1),
                  child: Opacity(opacity: 1 - d.abs() * 0.35, child: child),
                );
              },
            ),
          ),
        ),
        if (widget.itemCount > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.itemCount; i++)
                  AnimatedContainer(
                    duration: AppMotion.medium,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page ? AppColors.primary : AppTones.mist,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Deep button: a raised slab that presses down onto its base
// ---------------------------------------------------------------------------

class DepthButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final Gradient? gradient;
  final Color? color;
  final BorderRadius borderRadius;
  final double depth;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool dimWhenDisabled;

  const DepthButton({
    super.key,
    required this.child,
    this.onPressed,
    this.gradient,
    this.color,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.depth = 6,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.dimWhenDisabled = true,
  });

  @override
  State<DepthButton> createState() => _DepthButtonState();
}

class _DepthButtonState extends State<DepthButton> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final g = widget.gradient ??
        (widget.color == null
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTones.royal, AppTones.navy],
              )
            : null);
    final base = Color.lerp(widget.color ?? AppTones.navy, Colors.black, 0.45)!;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Listener(
        onPointerDown: enabled
            ? (_) {
                HapticFeedback.lightImpact();
                _set(true);
              }
            : null,
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Opacity(
            opacity: enabled || !widget.dimWhenDisabled ? 1 : 0.6,
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.depth),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    top: widget.depth,
                    bottom: -widget.depth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: base,
                        borderRadius: widget.borderRadius,
                        boxShadow: [
                          BoxShadow(
                            color: AppTones.navy.withValues(alpha: _down ? 0.12 : 0.25),
                            blurRadius: _down ? 6 : 16,
                            offset: Offset(0, _down ? 3 : 8),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: _down ? const Duration(milliseconds: 70) : AppMotion.fast,
                    curve: Curves.easeOut,
                    transform: Matrix4.translationValues(0, _down ? widget.depth * 0.75 : 0, 0),
                    height: widget.height,
                    padding: widget.padding,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: g,
                      color: g == null ? widget.color : null,
                      borderRadius: widget.borderRadius,
                      border: Border(
                        top: BorderSide(color: Colors.white.withValues(alpha: 0.22), width: 1.2),
                      ),
                    ),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      child: IconTheme.merge(
                        data: const IconThemeData(color: Colors.white),
                        child: widget.child,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shake (wrong entry) and confetti (success)
// ---------------------------------------------------------------------------

/// Call `ShakeX.of(key).shake()` style via a GlobalKey, or set [trigger] to a
/// new value to play a gentle side-to-side shake.
class Shake extends StatefulWidget {
  final Widget child;
  final Object? trigger;
  const Shake({super.key, required this.child, this.trigger});

  @override
  State<Shake> createState() => ShakeState();
}

class ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  void shake() {
    if (reduceMotion(context)) return;
    HapticFeedback.heavyImpact();
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != null && widget.trigger != old.trigger) shake();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(math.sin(_c.value * math.pi * 5) * 9 * (1 - _c.value), 0),
          child: child,
        ),
      );
}

/// A short burst of brand-coloured confetti, then it disappears.
class ConfettiBurst extends StatefulWidget {
  final double size;
  const ConfettiBurst({super.key, this.size = 220});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  final _rnd = math.Random();
  late final List<(double, double, double, Color, double)> _bits = List.generate(26, (i) {
    const colors = [AppTones.royal, AppTones.periwinkle, AppTones.mist, Color(0xFFFFC107), Color(0xFF2E7D32)];
    return (
      _rnd.nextDouble() * 2 * math.pi, // direction
      0.55 + _rnd.nextDouble() * 0.45, // speed
      _rnd.nextDouble() * 2 * math.pi, // spin
      colors[i % colors.length],
      4 + _rnd.nextDouble() * 4, // size
    );
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(painter: _ConfettiPainter(_c, _bits)),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final Animation<double> t;
  final List<(double, double, double, Color, double)> bits;
  _ConfettiPainter(this.t, this.bits) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeOutCubic.transform(t.value);
    final c = size.center(Offset.zero);
    final fade = (1 - t.value).clamp(0.0, 1.0);
    for (final (dir, speed, spin, color, s) in bits) {
      final dist = size.width * 0.46 * speed * v;
      final p = c + Offset(math.cos(dir), math.sin(dir)) * dist + Offset(0, 40 * t.value * t.value);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(spin + t.value * 8);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: s, height: s * 0.55), const Radius.circular(1.5)),
        Paint()..color = color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}

// ---------------------------------------------------------------------------
// 3D scene slot (filled by the 3D engine; until then a floating emblem)
// ---------------------------------------------------------------------------

/// Kinds of scene a slot can show.
enum SceneKind { graduationCap, books, trophy, bell, calendar }

/// A reserved area for a live 3D scene. Install the engine once with
/// `Scene3DSlot.builder = (context, kind, height) => ...`. Until then the
/// slot shows a floating, tiltable brand emblem.
class Scene3DSlot extends StatelessWidget {
  final SceneKind kind;
  final double height;
  final IconData fallbackIcon;
  final bool onDark;

  static Widget Function(BuildContext context, SceneKind kind, double height)? builder;

  const Scene3DSlot({
    super.key,
    required this.kind,
    this.height = 200,
    this.fallbackIcon = Icons.school_rounded,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final b = builder;
    // NG asked to remove the moving emblem from the front pages: with no 3D
    // engine installed the slot takes no space at all.
    if (b == null) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      width: double.infinity,
      child: RepaintBoundary(
        child: b != null ? b(context, kind, height) : _FallbackEmblem(icon: fallbackIcon, size: height, onDark: onDark),
      ),
    );
  }
}

class _FallbackEmblem extends StatefulWidget {
  final IconData icon;
  final double size;
  final bool onDark;
  const _FallbackEmblem({required this.icon, required this.size, required this.onDark});

  @override
  State<_FallbackEmblem> createState() => _FallbackEmblemState();
}

class _FallbackEmblemState extends State<_FallbackEmblem> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  Offset _drag = Offset.zero;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final d = widget.size * 0.62;
    return GestureDetector(
      onPanUpdate: (e) => setState(() => _drag += e.delta),
      onPanEnd: (_) => setState(() => _drag = Offset.zero),
      onTap: () => HapticFeedback.lightImpact(),
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final a = still ? 0.0 : _c.value * 2 * math.pi;
            return Transform.translate(
              offset: Offset(0, math.sin(a) * 6),
              child: Transform(
                alignment: Alignment.center,
                transform: _perspective(0.002)
                  ..rotateY(math.sin(a) * 0.35 + _drag.dx * 0.01)
                  ..rotateX(-0.12 - _drag.dy * 0.01),
                child: Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      center: Alignment(-0.35, -0.4),
                      colors: [AppTones.periwinkle, AppTones.royal, AppTones.navy],
                      stops: [0, 0.55, 1],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTones.navy.withValues(alpha: widget.onDark ? 0.5 : 0.3),
                        blurRadius: 30,
                        offset: const Offset(0, 18),
                      ),
                    ],
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
                  ),
                  child: Icon(widget.icon, color: Colors.white, size: d * 0.46),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Page transition with depth: the new page opens out with perspective and
/// zoom; the old page sinks back. Back plays it in reverse.
class DepthPageTransitionsBuilder extends PageTransitionsBuilder {
  const DepthPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion(context)) return child;
    final enter = CurvedAnimation(parent: animation, curve: AppMotion.emphasized, reverseCurve: Curves.easeInCubic);
    final exit = CurvedAnimation(parent: secondaryAnimation, curve: AppMotion.emphasized);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, exit]),
      child: child,
      builder: (context, child) {
        final e = enter.value;
        final x = exit.value;
        final inM = _perspective(0.0013)
          ..translateByDouble(0, (1 - e) * 40, 0, 1)
          ..rotateX((1 - e) * 0.28)
          ..scaleByDouble(0.86 + 0.14 * e, 0.86 + 0.14 * e, 1, 1);
        final outM = _perspective(0.0013)
          ..scaleByDouble(1 - 0.06 * x, 1 - 0.06 * x, 1, 1)
          ..rotateX(-0.06 * x);
        return Transform(
          alignment: Alignment.center,
          transform: outM,
          child: Opacity(
            opacity: (1 - 0.35 * x).clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: inM,
              child: Opacity(opacity: e.clamp(0.0, 1.0), child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Theme-wide "deep" look for ElevatedButton and FilledButton: a raised
/// slab on a darker base that presses down. Brand-coloured buttons get the
/// navy gradient; buttons a screen colours itself keep their colour.
Widget depthButtonBackground(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) {
  final material = context.findAncestorWidgetOfExactType<Material>();
  final color = material?.color;
  final disabled = states.contains(WidgetState.disabled);
  final pressed = states.contains(WidgetState.pressed);
  if (disabled || color == null || color.a < 0.5 || color.computeLuminance() > 0.8) {
    return child ?? const SizedBox.shrink();
  }
  final radius = (material?.shape is RoundedRectangleBorder)
      ? ((material!.shape! as RoundedRectangleBorder).borderRadius.resolve(TextDirection.ltr))
      : BorderRadius.circular(16);
  final brand = color.toARGB32() == AppColors.primary.toARGB32();
  final base = Color.lerp(color, Colors.black, 0.45)!;
  return AnimatedContainer(
    duration: pressed ? const Duration(milliseconds: 60) : AppMotion.fast,
    curve: Curves.easeOut,
    transform: Matrix4.translationValues(0, pressed ? 2.5 : 0, 0),
    decoration: BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: brand ? const [AppTones.royal, AppTones.navy] : [Color.lerp(color, Colors.white, 0.12)!, color],
      ),
      boxShadow: [
        BoxShadow(color: base, offset: Offset(0, pressed ? 1 : 4)),
        BoxShadow(
          color: AppTones.navy.withValues(alpha: pressed ? 0.10 : 0.22),
          blurRadius: pressed ? 4 : 12,
          offset: Offset(0, pressed ? 2 : 8),
        ),
      ],
    ),
    child: child,
  );
}
