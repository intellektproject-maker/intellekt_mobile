import 'dart:math' as math;

import 'engine.dart';

/// The app's 3D objects.
enum Object3DKind {
  logo,
}

/// What an object needs to know to draw one frame.
class Pose {
  const Pose(this.time, {this.action = 0, this.intro = 1, this.live = true});

  /// Seconds since the object appeared. Drives the small idle movements.
  final double time;

  /// 1 just after a tap, falling back to 0. Rings the bell, hits the target...
  final double action;

  /// 0 to 1 while the object appears. The logo builds itself with it.
  final double intro;

  /// False for the small icons, which are kept as a picture. The clock then
  /// shows ten past ten instead of the real time.
  final bool live;

  /// Like [action], but starts from 0 too, so that nothing jumps on a tap.
  double get burst => action * math.min(1, (1 - action) * 8);
}

/// Colours: the app's navy, the logo's blue, the soft lilacs already used on
/// its pages, and the brand yellow.
class Mats {
  /// Set while drawing on a navy background: navy parts turn lilac there, so
  /// that they stay visible.
  static bool onDark = false;

  static Mat get navy => onDark ? _navyNight : _navyDay;
  static Mat get indigo => onDark ? _indigoNight : _indigoDay;

  static final _navyDay =
      Mat(0x00002E, 0x0A0C78, 0x5A6BEA, gloss: .75, shine: 34, rim: .55);
  static final _navyNight =
      Mat(0x2F36B8, 0x7480F4, 0xD5DBFF, gloss: .6, shine: 30, rim: .3);
  static final _indigoDay =
      Mat(0x0A0C5C, 0x2A2FA8, 0x7C86F0, gloss: .6, shine: 30, rim: .45);
  static final _indigoNight =
      Mat(0x4A52D0, 0x98A3FA, 0xE4E8FF, gloss: .5, shine: 28, rim: .25);
  static final blue =
      Mat(0x1A3BB8, 0x4280FF, 0xB4CDFF, gloss: .7, shine: 34, rim: .4);
  static final lilac =
      Mat(0x5560C8, 0x8F9BF5, 0xD8DEFF, gloss: .5, shine: 26, rim: .35);
  static final mist =
      Mat(0x8C98DC, 0xCCD4FA, 0xF6F8FF, gloss: .4, shine: 24, rim: .2);
  static final white =
      Mat(0xA9B4E6, 0xEEF1FF, 0xFFFFFF, gloss: .4, shine: 24, rim: .15);
  static final gold =
      Mat(0xB86A00, 0xFFC107, 0xFFF1A8, gloss: .85, shine: 30, rim: .12);
  static final amber =
      Mat(0x8A4B00, 0xE79A00, 0xFFD54F, gloss: .6, shine: 24, rim: .1);
  static final flame =
      Mat(0xFF8F00, 0xFFC107, 0xFFF8D6, gloss: 0, rim: 0, alpha: .92);
}

typedef Draw = void Function(Stage s, Pose p);

class Object3DModel {
  const Object3DModel(this.draw,
      {this.pitch = .30,
      this.yaw = -.45,
      this.lean = 0,
      this.sway = .34,
      this.fit = 1});

  final Draw draw;

  /// How far the object leans towards the viewer, and which way it faces.
  final double pitch, yaw;

  /// How far it leans to the side. It keeps that lean while it turns.
  final double lean;

  /// How far it turns left and right by itself. 0 means it keeps turning
  /// round, for objects that look good from every side.
  final double sway;

  /// Size correction so that every object fills the same space.
  final double fit;
}

final Map<Object3DKind, Object3DModel> objectModels = {
  Object3DKind.logo: const Object3DModel(_logo, pitch: .14, yaw: 0, sway: .42),
};

double _back(double v) {
  final u = v.clamp(0.0, 1.0) - 1;
  return 1 + 2.7 * u * u * u + 1.7 * u * u;
}

double _ease(double v) {
  final u = 1 - v.clamp(0.0, 1.0);
  return 1 - u * u * u;
}

// ----------------------------------------------------------------------- logo

/// The Intellekt app icon, measured from Icon_mobile.png.
final _logoRing = extrude([
  .275, .888, ...arc(-.555, .553, .335, 90, 180), //
  ...arc(-.555, -.553, .335, 180, 270), ...arc(.555, -.553, .335, 270, 360),
  .89, .245, .418, .245, .418, -.425, -.438, -.425, -.438, .425, .275, .425,
], .32, bevel: .035);

final _logoCorner = extrude([
  .418, .380, .890, .380, ...arc(.548, .546, .342, 0, 90), .418, .888, //
], .32, bevel: .035);

void _logo(Stage s, Pose p) {
  final a = _ease(p.intro / .62);
  final b = _back((p.intro - .42) / .58);
  final ringAt = Xf.move(0, 0, -1.6 * (1 - a)) *
      Xf.ry(-2.6 * (1 - a)) *
      Xf.scale(.55 + .45 * a);
  final hop = p.action * (1 - p.action) * 4;
  final out = (1 - b) * 1.1 + hop * .16;
  final cornerAt = Xf.move(out * .8, out, 0) *
      Xf.move(.65, .63, 0) *
      Xf.rz((1 - b) * 2.4 + hop * .25) *
      Xf.scale(b.clamp(.001, 1.2)) *
      Xf.move(-.65, -.63, 0);
  s.addSlabs([
    (_logoRing, Mats.navy, ringAt),
    if (p.intro > .42) (_logoCorner, Mats.blue, cornerAt),
  ]);
}
