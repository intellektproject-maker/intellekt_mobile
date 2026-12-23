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
