import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'engine.dart';
import 'objects.dart';

export 'objects.dart' show Object3DKind;

/// How far the phone is tilted, from -1 to 1 each way. Objects and floating
/// shapes lean with it. The app fills it from the motion sensor; without a
/// sensor it stays at zero.
final ValueNotifier<Offset> deviceTilt = ValueNotifier(Offset.zero);

/// Everything is drawn on the UI thread, one object after the other, so all
/// objects can share one set of buffers.
final Stage _stage = Stage();

/// The viewer stands far away, so that the near side of an object does not look
/// stretched while it turns.
const double _distance = 12;

class _Redraw extends ChangeNotifier {
  void now() => notifyListeners();
}

/// A live 3D object. It floats, turns with the finger, keeps turning after a
/// flick and does its own little trick on a tap.
class Object3D extends StatefulWidget {
  const Object3D(
    this.kind, {
    super.key,
    this.size = 200,
    this.drag = true,
    this.bothWays = false,
    this.intro = true,
    this.shadow = true,
    this.onDark = false,
    this.spin,
    this.turn,
    this.onTap,
    this.semanticLabel,
  });

  final Object3DKind kind;
  final double size;

  /// Turns with a sideways drag. Scrolling up and down still works.
  final bool drag;

  /// Also turns with an up/down drag. Only for pages that don't scroll.
  final bool bothWays;

  /// Plays the entrance the first time.
  final bool intro;
  final bool shadow;

  /// Lighter colours, for a navy background.
  final bool onDark;

  /// Keeps turning round and round at about this speed, in radians a second.
  /// Without it, every object moves in its own way.
  final double? spin;

  /// Extra turn in radians, for example from a swipe between two pages.
  final ValueListenable<double>? turn;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<Object3D> createState() => _Object3DState();
}

class _Object3DState extends State<Object3D>
    with SingleTickerProviderStateMixin {
  static const _introTime = 1.25;
  static const _actionTime = 1.1;

  late final Ticker _ticker = createTicker(_tick);
  final _redraw = _Redraw();

  Duration _last = Duration.zero;
  double _time = 0, _action = 0, _yaw = 0, _pitch = 0, _speed = 0;
  double _untouched = 0;
  int _frame = 0;
  bool _dragging = false, _still = false, _visible = true;

  @override
  void initState() {
    super.initState();
    if (!widget.intro) _time = _introTime;
    widget.turn?.addListener(_redraw.now);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _ticker.stop();
      _time = _introTime;
      _action = 0;
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(Object3D old) {
    super.didUpdateWidget(old);
    if (old.turn != widget.turn) {
      old.turn?.removeListener(_redraw.now);
      widget.turn?.addListener(_redraw.now);
    }
  }

  @override
  void dispose() {
    widget.turn?.removeListener(_redraw.now);
    _ticker.dispose();
    _redraw.dispose();
    super.dispose();
  }

  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final screen = MediaQuery.sizeOf(context);
    final at = box.localToGlobal(Offset.zero) & box.size;
    return at.overlaps(Offset.zero & screen);
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = now;
    _time += dt;
    _untouched = _dragging ? 0 : _untouched + dt;
    _action = math.max(0, _action - dt / _actionTime);

    final m = objectModels[widget.kind]!;
    final spin = widget.spin;
    if (!_dragging) {
      if (spin != null || m.sway == 0) {
        // A bit slower while it faces the viewer, quicker with its back to us.
        final speed =
            spin == null ? .55 : spin * (1 - .45 * math.cos(m.yaw + _yaw));
        _speed += (speed - _speed) * (1 - math.exp(-1.6 * dt));
      } else {
        // Once it is slow enough, it comes to rest facing forward.
        final front = (_yaw / (2 * math.pi)).roundToDouble() * 2 * math.pi;
        final pull = 16 * (1 - math.min(1, _speed.abs() / 7));
        _speed += (pull * (front - _yaw) - 1.9 * _speed) * dt;
      }
      _yaw += _speed * dt;
      _pitch *= math.exp(-3 * dt);
    }

    _frame++;
    if (_frame % 12 == 0) _visible = _onScreen();
    // Saves battery: half the frames once nobody has touched it for a while.
    final rest = spin == null && _untouched > 15 && _frame.isOdd;
    if (!_visible || rest) return;
    _redraw.now();
  }

  void _down() {
    _dragging = true;
    _speed = 0;
  }

  void _move(Offset delta) {
    final k = 3.4 / widget.size;
    _yaw += delta.dx * k;
    _pitch = (_pitch + delta.dy * k * .7).clamp(-1.0, 1.0);
    if (_still) _redraw.now();
  }

  void _up(Velocity v) {
    _dragging = false;
    _speed = (v.pixelsPerSecond.dx * 3.4 / widget.size).clamp(-14.0, 14.0);
    if (_still) {
      _yaw = 0;
      _pitch = 0;
      _redraw.now();
    }
  }

  void _tap() {
    HapticFeedback.lightImpact();
    if (!_still) {
      _action = 1;
      _untouched = 0;
    }
    widget.onTap?.call();
  }

  void _draw(Canvas canvas, Size size) {
    final m = objectModels[widget.kind]!;
    final side = size.shortestSide;
    final tilt = deviceTilt.value;
    final intro = (_time / _introTime).clamp(0.0, 1.0);
    final isLogo = widget.kind == Object3DKind.logo;
    final enter = isLogo ? 1.0 : _pop(intro);
    final lift = math.sin(_time * 1.5) * .02 * side;
    final idle = widget.spin == null ? m.sway * math.sin(_time * .8) : 0.0;
    if (widget.shadow) {
      _paintShadow(canvas, Offset(size.width / 2, size.height / 2 + side * .47),
          side * .30 * intro, .20 - lift / side * 2);
    }
    _stage.start(
      Xf.rz(m.lean) *
          Xf.rx(m.pitch + _pitch + tilt.dy * .22) *
          Xf.ry(m.yaw +
              idle +
              _yaw +
              tilt.dx * .40 +
              (widget.turn?.value ?? 0) +
              (isLogo ? 0 : (1 - intro) * (1 - intro) * -3)),
      cx: size.width / 2,
      cy: size.height / 2 - lift - side * .02,
      scale: side * .39 * m.fit * math.max(.001, enter),
      cam: _distance,
    );
    Mats.onDark = widget.onDark;
    m.draw(_stage, Pose(_time, action: _action, intro: intro));
    Mats.onDark = false;
    _stage.paint(canvas);
  }

  @override
  Widget build(BuildContext context) {
    Widget child = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _DrawWith(_draw, _redraw),
      ),
    );
    final turns = widget.drag;
    child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      onHorizontalDragStart:
          turns && !widget.bothWays ? (_) => _down() : null,
      onHorizontalDragUpdate:
          turns && !widget.bothWays ? (d) => _move(d.delta) : null,
      onHorizontalDragEnd:
          turns && !widget.bothWays ? (d) => _up(d.velocity) : null,
      onHorizontalDragCancel: turns && !widget.bothWays
          ? () => _up(Velocity.zero)
          : null,
      onPanStart: turns && widget.bothWays ? (_) => _down() : null,
      onPanUpdate: turns && widget.bothWays ? (d) => _move(d.delta) : null,
      onPanEnd: turns && widget.bothWays ? (d) => _up(d.velocity) : null,
      onPanCancel: turns && widget.bothWays ? () => _up(Velocity.zero) : null,
      child: child,
    );
    return widget.semanticLabel == null
        ? ExcludeSemantics(child: child)
        : Semantics(image: true, label: widget.semanticLabel, child: child);
  }
}

double _pop(double v) {
  final u = v.clamp(0.0, 1.0) - 1;
  return 1 + 2.7 * u * u * u + 1.7 * u * u;
}

void _paintShadow(Canvas canvas, Offset at, double r, double strength) {
  if (r <= 0) return;
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..scale(1, .17)
    ..drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, r, [
          Color.fromRGBO(0, 1, 83, strength.clamp(0.0, 1.0)),
          const Color(0x00000153),
        ]),
    )
    ..restore();
}

class _DrawWith extends CustomPainter {
  _DrawWith(this.draw, Listenable repaint) : super(repaint: repaint);

  final void Function(Canvas, Size) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_DrawWith old) => true;
}

/// A small 3D object for cards and lists.
///
/// It is drawn once and kept as a picture, so a page full of them costs almost
/// nothing. It moves for about a second when [active] turns true (for example
/// while its card is pressed), and now and then by itself.
class Object3DIcon extends StatefulWidget {
  const Object3DIcon(
    this.kind, {
    super.key,
    this.size = 48,
    this.active = false,
    this.lively = true,
    this.onDark = false,
  });

  final Object3DKind kind;
  final double size;
  final bool active;
  final bool lively;
  final bool onDark;

  @override
  State<Object3DIcon> createState() => _Object3DIconState();
}

class _Object3DIconState extends State<Object3DIcon>
    with SingleTickerProviderStateMixin {
  static final Map<(Object3DKind, int, bool), ui.Image> _pictures = {};
  static final math.Random _random = math.Random();

  late final AnimationController _play = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _next;

  @override
  void initState() {
    super.initState();
    if (widget.active) _play.forward(from: 0);
    _plan();
  }

  @override
  void didUpdateWidget(Object3DIcon old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _play.forward(from: 0);
    if (widget.lively != old.lively) _plan();
  }

  void _plan() {
    _next?.cancel();
    if (!widget.lively) return;
    _next = Timer(Duration(milliseconds: 3500 + _random.nextInt(9000)), () {
      if (!mounted) return;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (!still && !_play.isAnimating && TickerMode.valuesOf(context).enabled) {
        _play.forward(from: 0);
      }
      _plan();
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _play.dispose();
    super.dispose();
  }

  void _object(Canvas canvas, double side, double v) {
    final m = objectModels[widget.kind]!;
    final moving = v > 0 && v < 1;
    final hop = moving ? math.sin(v * math.pi) : 0.0;
    _stage.start(
      Xf.rz(m.lean) *
          Xf.rx(m.pitch) *
          Xf.ry(m.yaw + .5 * math.sin(v * 2 * math.pi)),
      cx: side / 2,
      cy: side / 2 - hop * side * .05,
      scale: side * .43 * m.fit * (1 + .06 * hop),
      cam: _distance,
    );
    Mats.onDark = widget.onDark;
    m.draw(_stage,
        Pose(1.3 + .8 * hop, action: moving ? 1 - v : 0, live: false));
    Mats.onDark = false;
    _stage.paint(canvas);
  }

  void _draw(Canvas canvas, Size size) {
    if (_play.isAnimating) {
      _object(canvas, size.width, _play.value);
      return;
    }
    // Twice the size and scaled down, for smooth edges.
    final px = (size.width * _ratio * 2).ceil();
    final picture = _pictures.putIfAbsent((widget.kind, px, widget.onDark), () {
      final rec = ui.PictureRecorder();
      _object(Canvas(rec), px.toDouble(), 0);
      final drawn = rec.endRecording();
      final image = drawn.toImageSync(px, px);
      drawn.dispose();
      return image;
    });
    canvas.drawImageRect(
      picture,
      Offset.zero & Size.square(px.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  double _ratio = 1;

  @override
  Widget build(BuildContext context) {
    _ratio = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _DrawWith(_draw, _play),
        ),
      ),
    );
  }
}

/// Solid shapes from maths class that float behind a page. They drift, lean
/// with the phone and move out of the way of the finger.
///
/// Wrap the page with it: it only listens to touches and never takes them away
/// from the page.
class Shapes3DField extends StatefulWidget {
  const Shapes3DField({
    super.key,
    required this.child,
    this.onDark = false,
    this.scroll,
    this.strength = 1,
  });

  final Widget child;

  /// Colours for a navy background instead of a light one.
  final bool onDark;

  /// Scroll position of the page. Near shapes move more than far ones.
  final ValueListenable<double>? scroll;

  /// 0 to 1. How big and strong the shapes are.
  final double strength;

  @override
  State<Shapes3DField> createState() => _Shapes3DFieldState();
}

class _Floating {
  _Floating(this.shape, this.x, this.y, this.depth, this.size, this.phase);

  /// Which shape, where it lives (0 to 1 of the page), and how far away it is
  /// (0 near, 1 far).
  final int shape;
  final double x, y, depth, size, phase;

  double dx = 0, dy = 0, vx = 0, vy = 0, spin = 0, spinSpeed = 0;
}

class _Shapes3DFieldState extends State<Shapes3DField>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _redraw = _Redraw();
  final List<_Floating> _all = [
    _Floating(0, .10, .13, .55, 25, 0),
    _Floating(1, .88, .09, .30, 30, 1.7),
    _Floating(2, .80, .31, .75, 17, 3.1),
    _Floating(3, .07, .39, .35, 26, 4.4),
    _Floating(4, .94, .53, .45, 23, 5.2),
    _Floating(5, .12, .64, .80, 16, .8),
    _Floating(6, .84, .75, .25, 30, 2.4),
    _Floating(7, .16, .88, .40, 26, 3.9),
    _Floating(8, .55, .95, .70, 18, 5.9),
    _Floating(9, .44, .05, .85, 14, 2.9),
  ]..sort((a, b) => b.depth.compareTo(a.depth));

  Duration _last = Duration.zero;
  double _time = 0;
  Offset? _finger;
  Size _area = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _redraw.dispose();
    super.dispose();
  }

  Offset _home(_Floating f) => Offset(
        f.x * _area.width + 9 * math.sin(_time * .5 + f.phase),
        f.y * _area.height + 11 * math.cos(_time * .43 + f.phase * 1.3),
      );

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = now;
    _time += dt;
    for (final f in _all) {
      var ax = -7 * f.dx - 3 * f.vx, ay = -7 * f.dy - 3 * f.vy;
      final finger = _finger;
      if (finger != null) {
        final away = _home(f) + Offset(f.dx, f.dy) - finger;
        final d = math.max(1.0, away.distance);
        const reach = 150.0;
        if (d < reach) {
          final push = 2600 * (1 - d / reach) * (1.2 - f.depth * .7);
          ax += away.dx / d * push;
          ay += away.dy / d * push;
          f.spinSpeed += 14 * dt * (1 - d / reach);
        }
      }
      f.vx += ax * dt;
      f.vy += ay * dt;
      f.dx += f.vx * dt;
      f.dy += f.vy * dt;
      f.spinSpeed *= math.exp(-1.2 * dt);
      f.spin += (.35 + f.spinSpeed) * dt;
    }
    _redraw.now();
  }

  void _draw(Canvas canvas, Size size) {
    _area = size;
    final tilt = deviceTilt.value;
    final scroll = widget.scroll?.value ?? 0;
    _stage.start(Xf.id);
    for (final f in _all) {
      final near = 1 - f.depth;
      final at = _home(f) +
          Offset(f.dx, f.dy) +
          Offset(tilt.dx * 30 * near, tilt.dy * 24 * near - scroll * .22 * near);
      if (at.dy < -60 || at.dy > size.height + 60) continue;
      _stage.aim(
        Xf.rx(.5 + f.spin * .6 + f.phase) * Xf.ry(f.spin + f.phase),
        cx: at.dx,
        cy: at.dy,
        scale: f.size * (.55 + .45 * widget.strength),
      );
      _shapeOf(f.shape)(_stage, _matFor(f));
    }
    _stage.paint(canvas);
  }

  Mat _matFor(_Floating f) {
    if (widget.onDark) {
      return f.depth > .6 ? _FieldMats.deep : _FieldMats.glow[f.shape % 3];
    }
    return f.depth > .6 ? _FieldMats.pale : _FieldMats.soft[f.shape % 4];
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) => _finger = e.localPosition,
      onPointerMove: (e) => _finger = e.localPosition,
      onPointerUp: (_) => _finger = null,
      onPointerCancel: (_) => _finger = null,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _DrawWith(_draw, _redraw)),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _FieldMats {
  static final pale =
      Mat(0xC3CCF4, 0xE3E8FE, 0xFFFFFF, gloss: .2, shine: 20, rim: .1);
  static final soft = [
    Mat(0x9AA6EE, 0xC4CDFB, 0xF4F6FF, gloss: .4, shine: 24, rim: .15),
    Mat(0x7FA5F5, 0xAFC9FF, 0xEEF4FF, gloss: .45, shine: 26, rim: .15),
    Mat(0xE9B949, 0xFFDC7A, 0xFFF7DC, gloss: .5, shine: 26, rim: .05),
    Mat(0x7C86F0, 0xA9B2FA, 0xE4E8FF, gloss: .45, shine: 26, rim: .15),
  ];
  static final deep =
      Mat(0x0A0C5C, 0x23289A, 0x4B55CE, gloss: .2, shine: 20, rim: .2);
  static final glow = [
    Mat(0x1B1F8A, 0x4650D6, 0xA5AFFF, gloss: .5, shine: 26, rim: .35),
    Mat(0x1A3BB8, 0x4280FF, 0xB4CDFF, gloss: .5, shine: 26, rim: .35),
    Mat(0xB86A00, 0xFFC107, 0xFFF1A8, gloss: .6, shine: 28, rim: .1),
  ];
}

typedef _Shape = void Function(Stage s, Mat m);

_Shape _shapeOf(int i) => _shapes[i % _shapes.length];

final List<_Shape> _shapes = () {
  final cube = roundBox(1.3, 1.3, 1.3, r: .12);
  final donut = ring(.72, .28, seg: 28, side: 12);
  final ballMesh = ball(.86, seg: 20);
  final cone = lathe([
    [0, -.7, .78, -.7],
    [.78, -.7, .80, -.64, .06, .82, 0, .86],
  ], seg: 24);
  final plus = extrude(const [
    -.26, -.82, .26, -.82, .26, -.26, .82, -.26, .82, .26, .26, .26, //
    .26, .82, -.26, .82, -.26, .26, -.82, .26, -.82, -.26, -.26, -.26,
  ], .5, bevel: .08);
  final pi = extrude(const [
    -.62, -.72, -.30, -.72, -.22, .40, .22, .40, .22, -.42, .32, -.68, //
    .62, -.74, .78, -.52, .60, -.44, .54, -.34, .54, .40, .84, .40, //
    .84, .70, -.70, .70, -.86, .40, -.52, .40,
  ], .42, bevel: .07);
  const p = .62;
  final pyramid = solid(const [
    -.8, -p, .8, .8, -p, .8, .8, -p, -.8, -.8, -p, -.8, 0, .82, 0, //
  ], const [
    [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [3, 2, 1, 0], //
  ]);
  final octa = solid(const [
    1, 0, 0, -1, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, 1, 0, 0, -1, //
  ], const [
    [0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], //
    [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5],
  ]);
  return <_Shape>[
    (s, m) => s.add(cube, m),
    (s, m) => s.addSorted([Part(donut, m)]),
    (s, m) => s.add(octa, m),
    (s, m) => s.addSlab(pi, m),
    (s, m) => s.add(pyramid, m),
    (s, m) => s.add(ballMesh, m),
    (s, m) => s.addSlab(plus, m),
    (s, m) => s.add(cone, m),
    (s, m) => s.add(cube, m),
    (s, m) => s.addSorted([Part(donut, m)]),
  ];
}();
