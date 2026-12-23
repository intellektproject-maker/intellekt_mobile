import 'dart:math' as math;

import 'engine.dart';

/// The app's 3D objects.
enum Object3DKind {
  logo,
  cap,
  atom,
  books,
  trophy,
  bell,
  calendar,
  clock,
  clipboard,
  pencil,
  people,
  coins,
  bars,
  envelope,
  bulb,
  target,
  gears,
  idCard,
  rocket,
  check,
  lock,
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
  Object3DKind.cap: const Object3DModel(_cap, pitch: .42, yaw: 0, sway: 0, fit: .92),
  Object3DKind.atom: const Object3DModel(_atom, pitch: .25, yaw: 0, sway: 0),
  Object3DKind.books: const Object3DModel(_books, pitch: .42, yaw: .5, fit: 1.05),
  Object3DKind.trophy: const Object3DModel(_trophy, pitch: .22, yaw: -.35),
  Object3DKind.bell: const Object3DModel(_bell, pitch: .12, yaw: -.4, fit: 1.12),
  Object3DKind.calendar: const Object3DModel(_calendar, pitch: .18, fit: 1.14),
  Object3DKind.clock: const Object3DModel(_clock, pitch: .16, fit: 1.05),
  Object3DKind.clipboard: const Object3DModel(_clipboard, pitch: .16, fit: 1.08),
  Object3DKind.pencil: const Object3DModel(_pencil, pitch: .1, yaw: -.2),
  Object3DKind.people: const Object3DModel(_people, pitch: .2, yaw: -.3, fit: 1.05),
  Object3DKind.coins: const Object3DModel(_coins, pitch: .34, yaw: -.3, fit: 1.02),
  Object3DKind.bars: const Object3DModel(_bars, pitch: .3, yaw: -.5, fit: 1.08),
  Object3DKind.envelope: const Object3DModel(_envelope, pitch: .16, fit: 1.12),
  Object3DKind.bulb: const Object3DModel(_bulb, pitch: .1, yaw: -.3, fit: .9),
  Object3DKind.target: const Object3DModel(_target, pitch: .14, yaw: -.55),
  Object3DKind.gears: const Object3DModel(_gears, pitch: .18, yaw: -.5),
  Object3DKind.idCard: const Object3DModel(_idCard, pitch: .16, fit: 1.2),
  Object3DKind.rocket: const Object3DModel(_rocket, pitch: .1, yaw: -.3),
  Object3DKind.check: const Object3DModel(_check, pitch: .14, fit: 1.1),
  Object3DKind.lock: const Object3DModel(_lock, pitch: .2, yaw: -.4, fit: 1.05),
};

double _wave(double t, double speed, [double phase = 0]) =>
    math.sin(t * speed + phase);

double _back(double v) {
  final u = v.clamp(0.0, 1.0) - 1;
  return 1 + 2.7 * u * u * u + 1.7 * u * u;
}

double _ease(double v) {
  final u = 1 - v.clamp(0.0, 1.0);
  return 1 - u * u * u;
}

// ---------------------------------------------------------------- shared bits

final _tick = extrude(
    const [-.08, -.24, .36, .20, .24, .32, -.08, 0, -.22, .14, -.34, .02],
    .10,
    bevel: .03);

final _star = extrude([
  for (var i = 0; i < 10; i++) ...[
    (i.isEven ? 1 : .46) * .19 * math.cos(math.pi / 2 + i * math.pi / 5),
    (i.isEven ? 1 : .46) * .19 * math.sin(math.pi / 2 + i * math.pi / 5),
  ]
], .06, bevel: .02);

final _badge = lathe([
  [0, -.05, .25, -.05],
  [.25, -.05, .28, -.02, .28, .02, .25, .05],
  [.25, .05, 0, .05],
], seg: 24);

final _facing = Xf.rx(math.pi / 2);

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

// ------------------------------------------------------------- graduation cap

final _skull = lathe([
  [0, -.44, .56, -.44],
  [.56, -.44, .60, -.42, .59, -.20, .55, .06],
], seg: 32);
final _board = roundBox(1.46, .10, 1.46, r: .045);
final _button = ball(.10, seg: 16, squash: .6);
final _cord = tube(const [
  0, .175, 0, .25, .172, .25, .5, .17, .5, .70, .16, .70, //
  .765, .12, .765, .785, .04, .785, .79, -.18, .79,
], .024, side: 6);
final _knot = ball(.062, seg: 12);
final _fringe = lathe([
  [0, -.34, .085, -.34],
  [.085, -.34, .07, -.16, .045, 0, 0, .02],
], seg: 12);

void _cap(Stage s, Pose p) {
  final flip = Xf.rx(-.10 * _wave(p.time, 1.3)) *
      Xf.ry(p.action * p.action * 2 * math.pi);
  final swing = .10 * _wave(p.time, 2.1) + .5 * p.burst * _wave(p.time, 9);
  final tassel = flip *
      Xf.move(.79, .02, .79) *
      Xf.ry(-math.pi / 4) *
      Xf.rx(swing) *
      Xf.move(0, -.24, 0);
  s.split(flip, .7071, 0, .7071, 1.02, () {
    s.split(flip, 0, 1, 0, .06, () => s.add(_skull, Mats.indigo, flip), () {
      s.split(flip, 0, 1, 0, .15,
          () => s.add(_board, Mats.navy, flip * Xf.move(0, .10, 0)), () {
        s.add(_cord, Mats.gold, flip);
        s.add(_button, Mats.gold, flip * Xf.move(0, .17, 0));
      });
    });
  }, () {
    s.add(_fringe, Mats.gold, tassel);
    s.add(_knot, Mats.amber, tassel);
  });
}

// ----------------------------------------------------------------------- atom

final _orbit = ring(.92, .021, seg: 56, side: 5);
final _core = ball(.20, seg: 14);
final _electron = ball(.085, seg: 12);

void _atom(Stage s, Pose p) {
  final t = p.time, turn = p.action * p.action * 2 * math.pi;
  final beat = 1 + .04 * _wave(p.time, 2.4) + .15 * p.burst;
  const spots = [
    [0.0, .0, .0], [.17, .12, .06], [-.16, .13, -.04], [.02, -.18, .08], //
    [.10, .02, -.18], [-.12, -.07, .15],
  ];
  final mats = [Mats.blue, Mats.gold, Mats.navy, Mats.gold, Mats.blue, Mats.navy];
  s.addSorted([
    for (var i = 0; i < spots.length; i++)
      Part(
          _core,
          mats[i],
          Xf.ry(t * .5 + turn) *
              Xf.scale(beat) *
              Xf.move(spots[i][0], spots[i][1], spots[i][2])),
    for (var i = 0; i < 3; i++) ...[
      Part(_orbit, i == 1 ? Mats.lilac : Mats.indigo, _orbitAt(i)),
      Part(
          _electron,
          i == 1 ? Mats.gold : Mats.blue,
          _orbitAt(i) *
              Xf.rz(t * (1.6 + .35 * i) + i * 2.1 + turn) *
              Xf.move(.92, 0, 0)),
    ],
  ]);
}

Xf _orbitAt(int i) => Xf.rz(i * math.pi / 3) * Xf.rx(1.18);

// ---------------------------------------------------------------------- books

final _cover = roundBox(1.36, .045, 1.0, r: .02, s: 1);
final _spine = roundBox(.10, .27, 1.0, r: .048);
final _pages = roundBox(1.26, .175, .90, r: .01, s: 1);
final _leaf = roundBox(1.262, .012, .902, r: .004, s: 1);
final _ribbon = roundBox(.09, .012, .30, r: .004, s: 1);

void _book(Stage s, Mat cover, Xf at) {
  s.split(at, 1, 0, 0, -.68, () {
    s.add(_spine, cover, at * Xf.move(-.685, 0, 0));
  }, () {
    s.split(at, 0, 1, 0, -.09,
        () => s.add(_cover, cover, at * Xf.move(0, -.112, 0)), () {
      s.split(at, 0, 1, 0, .09, () {
        s.add(_pages, Mats.white, at);
        for (final y in [-.045, 0.0, .045]) {
          s.add(_leaf, Mats.mist, at * Xf.move(0, y, 0));
        }
      }, () => s.add(_cover, cover, at * Xf.move(0, .112, 0)));
    });
  });
}

void _books(Stage s, Pose p) {
  final open = _back(p.intro);
  final lift = .10 * p.burst;
  final spin = _wave(p.time, .9) * .05;
  Xf at(int i, double turn) =>
      Xf.move(0, -.30 + i * (.285 + lift) + (1 - open) * (i + 1) * .5, 0) *
      Xf.ry(turn + spin * i);
  s.split(Xf.id, 0, 1, 0, -.30 + .5 * (.285 + lift), () {
    _book(s, Mats.navy, at(0, .14));
  }, () {
    s.split(Xf.id, 0, 1, 0, -.30 + 1.5 * (.285 + lift), () {
      _book(s, Mats.gold, at(1, -.30));
    }, () {
      final top = at(2, .12);
      _book(s, Mats.blue, top);
      s.add(_ribbon, Mats.white, top * Xf.move(.34, .14, .32));
    });
  });
}

// --------------------------------------------------------------------- trophy

final _cup = lathe([
  smooth(const [.10, -.20, .18, -.17, .37, -.04, .49, .20, .54, .50, .56, .74], n: 2),
  [.56, .74, .585, .77, .56, .80, .52, .77],
  [.52, .77, .49, .50, .43, .20, .28, .02, 0, -.04],
], seg: 30);
final _stem = lathe([
  [0, -.60, .27, -.60],
  [.27, -.60, .27, -.55, .13, -.48, .075, -.36, .09, -.24, .15, -.17],
], seg: 24);
final _handle = ring(.235, .042,
    seg: 18, side: 8, from: -math.pi * .62, to: math.pi * .60);
final _foot = roundBox(.74, .24, .74, r: .05);
final _plate = roundBox(.40, .12, .03, r: .012, s: 1);

void _trophy(Stage s, Pose p) {
  final hop = Xf.move(0, .12 * math.sin(p.action * math.pi), 0);
  s.split(hop, 0, 1, 0, -.60, () {
    final foot = hop * Xf.move(0, -.73, 0);
    s.split(foot, 0, 0, 1, .37, () => s.add(_foot, Mats.navy, foot),
        () => s.add(_plate, Mats.gold, foot * Xf.move(0, 0, .385)));
  }, () {
    s.split(hop, 0, 1, 0, -.19, () => s.add(_stem, Mats.gold, hop), () {
      s.split(hop, 0, 0, 1, .50, () {
        s.addSorted([
          Part(_cup, Mats.gold, hop),
          Part(_handle, Mats.amber, hop * Xf.move(.60, .36, 0)),
          Part(_handle, Mats.amber,
              hop * Xf.move(-.60, .36, 0) * Xf.ry(math.pi)),
        ]);
      },
          () => s.addSlab(
              _star,
              Mats.navy,
              hop *
                  Xf.move(0, .36, .535) *
                  Xf.rx(-.10) *
                  Xf.scale(1 + .3 * p.burst)));
    });
  });
}

// ----------------------------------------------------------------------- bell

final _dome = lathe([
  [0, -.38, .60, -.43, .66, -.45],
  smooth(const [
    .66, -.45, .695, -.41, .66, -.35, .53, -.19, .465, .06, .41, .30, //
    .29, .48, .13, .56, 0, .575,
  ], n: 2),
], seg: 32);
final _band = lathe([
  [.560, -.245, .600, -.235, .545, -.115, .500, -.105],
], seg: 32);
final _clapper = ball(.15, seg: 16);
final _loop = ring(.095, .038, seg: 18, side: 8);

void _bell(Stage s, Pose p) {
  final a = .07 * _wave(p.time, 1.8) + .55 * p.burst * _wave(p.time, 14);
  final at = Xf.move(0, .55, 0) * Xf.rz(a) * Xf.move(0, -.60, 0);
  final late = Xf.move(0, .55, 0) * Xf.rz(-a * .9) * Xf.move(0, -.60, 0);
  s.split(at, 0, 1, 0, -.44,
      () => s.add(_clapper, Mats.navy, late * Xf.move(0, -.50, 0)), () {
    s.split(at, 0, 1, 0, .57, () {
      s.add(_dome, Mats.gold, at);
      s.add(_band, Mats.navy, at);
    }, () => s.addSorted([Part(_loop, Mats.navy, at * Xf.move(0, .65, 0))]));
  });
}

// ------------------------------------------------------------------- calendar

final _page = extrude(roundRect(1.36, .96, 0, bottom: .15), .24, bevel: .04);
final _head = extrude(roundRect(1.36, .34, .15, bottom: 0), .24, bevel: .04);
final _day = roundBox(.18, .15, .05, r: .024, s: 1);
final _peg = lathe([
  [.055, 0, .055, .10, .035, .145, 0, .155],
], seg: 12);

void _calendar(Stage s, Pose p) {
  s.split(Xf.id, 0, 1, 0, .62, () {
    s.split(Xf.id, 0, 0, 1, .12, () {
      s.split(
          Xf.id, 0, 1, 0, .28, () => s.addSlab(_page, Mats.white, Xf.move(0, -.20, 0)),
          () => s.addSlab(_head, Mats.navy, Xf.move(0, .45, 0)));
    }, () {
      final hot = (p.time * .8).floor() % 9;
      for (var i = 0; i < 12; i++) {
        final up = _back((p.intro * 2.2 - i * .1).clamp(0.0, 1.0));
        final on = i == hot;
        s.add(
            _day,
            on ? Mats.gold : (i % 5 == 1 ? Mats.blue : Mats.lilac),
            Xf.move(-.45 + (i % 4) * .30, .10 - (i ~/ 4) * .25,
                    .14 + (on ? .035 : 0)) *
                Xf.scale(math.max(.001, up)));
      }
      final spin = Xf.move(.46, -.48, .24) * Xf.ry(p.action * 2 * math.pi);
      s.split(spin, 0, 0, 1, .05, () => s.add(_badge, Mats.blue, spin * _facing),
          () => s.addSlab(_tick, Mats.white, spin * Xf.move(0, -.012, .07) * Xf.scale(.48)));
    });
  }, () {
    s.add(_peg, Mats.gold, Xf.move(-.36, .62, 0));
    s.add(_peg, Mats.gold, Xf.move(.36, .62, 0));
  });
}

// ---------------------------------------------------------------------- clock

final _case = lathe([
  [0, -.16, .74, -.16],
  [.74, -.16, .82, -.12, .85, 0, .82, .12, .76, .16],
], seg: 44);
final _dial = lathe([
  [.70, .09, 0, .09],
], seg: 40);
final _lip = lathe([
  [.76, .16, .72, .15, .69, .09],
], seg: 44);
final _mark = roundBox(.035, .09, .02, r: .008, s: 1);
final _bigMark = roundBox(.06, .14, .03, r: .012, s: 1);
final _hand = roundBox(.075, .40, .035, r: .016, s: 1);
final _longHand = roundBox(.055, .56, .035, r: .016, s: 1);
final _thinHand = roundBox(.022, .62, .02, r: .008, s: 1);
final _pin = lathe([
  [.07, -.03, .07, .02, .04, .045, 0, .05],
], seg: 14);

/// Shows the real time. A tap makes the hands run round once.
void _clock(Stage s, Pose p) {
  final now = p.live ? DateTime.now() : DateTime(2000, 1, 1, 10, 9, 36);
  final sec = now.second + now.millisecond / 1000;
  final min = now.minute + sec / 60;
  final run = p.action * p.action;
  final h = (now.hour % 12 + min / 60) / 12 + run;
  final m = min / 60 + run * 3;
  Xf at(double turn, double out, double z) =>
      Xf.rz(-turn * 2 * math.pi) * Xf.move(0, out, z);
  s.split(Xf.id, 0, 0, 1, .09, () => s.add(_case, Mats.navy, _facing), () {
    s.add(_case, Mats.navy, _facing);
    s.add(_dial, Mats.white, _facing);
    for (var i = 0; i < 12; i++) {
      s.add(i % 3 == 0 ? _bigMark : _mark, i % 3 == 0 ? Mats.navy : Mats.lilac,
          at(i / 12, i % 3 == 0 ? .56 : .59, .10));
    }
    s.add(_hand, Mats.navy, at(h, .16, .125));
    s.add(_longHand, Mats.blue, at(m, .24, .16));
    s.add(_thinHand, Mats.gold, at(sec / 60, .22, .185));
    s.add(_pin, Mats.gold, Xf.move(0, 0, .20) * _facing);
    s.add(_lip, Mats.navy, _facing);
  });
}

// ------------------------------------------------------------------ clipboard

final _backing = extrude(roundRect(1.16, 1.50, .14), .13, bevel: .04);
final _paper = extrude(roundRect(.94, 1.22, .06), .05, bevel: .015);
final _clip = roundBox(.50, .19, .16, r: .06);
final _clipTop = roundBox(.20, .14, .12, r: .055);
final _line = roundBox(.44, .06, .03, r: .013, s: 1);

void _clipboard(Stage s, Pose p) {
  s.split(Xf.id, 0, 0, 1, .065, () => s.addSlab(_backing, Mats.navy, Xf.move(0, -.05, 0)), () {
    s.addSlab(_paper, Mats.white, Xf.move(0, -.10, .09));
    for (var i = 0; i < 3; i++) {
      final up = _back((p.intro * 2.4 - .5 - i * .35).clamp(0.0, 1.0)) +
          .35 * math.max(0, math.sin((p.action * 1.6 - i * .3) * math.pi));
      final y = .20 - i * .32;
      s.addSlab(_tick, i == 1 ? Mats.gold : Mats.blue,
          Xf.move(-.27, y, .135) * Xf.scale(math.max(.001, .42 * up)));
      s.add(_line, Mats.lilac, Xf.move(.12, y + .045, .125));
      s.add(_line, Mats.mist,
          Xf.move(.04, y - .055, .125) * Xf.scale(.64, 1, 1));
    }
    s.add(_clipTop, Mats.amber, Xf.move(0, .72, .08));
    s.add(_clip, Mats.gold, Xf.move(0, .60, .14));
  });
}

// --------------------------------------------------------------------- pencil

Mesh _hexBar(double r0, double y0, double r1, double y1) => solid([
      for (var i = 0; i < 6; i++) ...[
        r0 * math.cos(i * math.pi / 3), y0, -r0 * math.sin(i * math.pi / 3), //
      ],
      for (var i = 0; i < 6; i++) ...[
        r1 * math.cos(i * math.pi / 3), y1, -r1 * math.sin(i * math.pi / 3), //
      ],
    ], [
      for (var i = 0; i < 6; i++) [i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i],
    ]);

final _lead = lathe([
  [0, -1.06, .065, -.86],
], seg: 16);
final _wood = lathe([
  [.065, -.86, .19, -.52],
], seg: 18);
final _barrel = _hexBar(.21, -.55, .21, .52);
final _ferrule = lathe([
  [.205, .52, .215, .55, .205, .59, .215, .63, .205, .67, .20, .70],
], seg: 20);
final _rubber = lathe([
  [.195, .70, .20, .86, .16, .95, .08, .985, 0, .99],
], seg: 20);

void _pencil(Stage s, Pose p) {
  final w = p.burst;
  final at = Xf.move(.10 * w * _wave(p.time, 11), .05 * w * _wave(p.time, 17), 0) *
      Xf.rz(-.62 + .05 * _wave(p.time, 1.4)) *
      Xf.ry(p.time * .5) *
      Xf.scale(.98);
  void part(double y, void Function() low, void Function() high) =>
      s.split(at, 0, 1, 0, y, low, high);
  part(-.86, () => s.add(_lead, Mats.navy, at), () {
    part(-.53, () => s.add(_wood, Mats.white, at), () {
      part(.52, () => s.add(_barrel, Mats.gold, at), () {
        part(.70, () => s.add(_ferrule, Mats.lilac, at),
            () => s.add(_rubber, Mats.blue, at));
      });
    });
  });
}

// --------------------------------------------------------------------- people

final _headBall = ball(.25, seg: 20);
final _body = lathe([
  [0, -.62, .42, -.62],
  smooth(const [.42, -.62, .46, -.57, .45, -.36, .36, -.10, .20, .05, 0, .09],
      n: 2),
], seg: 26);

void _person(Stage s, Mat mat, Xf at) {
  s.split(at, 0, 1, 0, .10, () => s.add(_body, mat, at),
      () => s.add(_headBall, mat, at * Xf.move(0, .37, 0)));
}

void _people(Stage s, Pose p) {
  Xf at(int i, double x, double y, double z, double size) =>
      Xf.move(
          x,
          y +
              .03 * _wave(p.time, 2, i * 1.3) +
              .22 * math.max(0, math.sin((p.action * 1.5 - i * .22) * math.pi)),
          z) *
      Xf.scale(size * math.max(.001, _back(p.intro * 1.6 - i * .25)));
  final a = at(0, 0, -.10, .34, 1), b = at(1, -.60, .10, -.22, .86);
  final c = at(2, .60, .10, -.22, .86);
  s.byDepth([
    (a, () => _person(s, Mats.blue, a)),
    (b, () => _person(s, Mats.navy, b)),
    (c, () => _person(s, Mats.gold, c)),
  ]);
}

// ---------------------------------------------------------------------- coins

Mesh _stack(int n, double r) => lathe([
      for (var i = 0; i < n; i++)
        [
          r - .035, i * .115, r, i * .115 + .025, //
          r, i * .115 + .09, r - .035, i * .115 + .115,
        ],
      [r - .035, n * .115, r - .09, n * .115],
      [r - .09, n * .115, r - .11, n * .115 - .018],
      [r - .11, n * .115 - .018, 0, n * .115 - .018],
    ], seg: 26);

final _tall = _stack(7, .38), _short = _stack(4, .36);
final _coin = lathe([
  [0, -.07, .50, -.07],
  [.50, -.07, .54, -.04, .54, .04, .50, .07],
  [.50, .07, .43, .07],
  [.43, .07, .41, .045],
  [.41, .045, 0, .045],
], seg: 36);
final _rupeeBar = roundBox(.42, .06, .05, r: .015, s: 1);
final _rupeeLeg = roundBox(.40, .065, .05, r: .015, s: 1);
final _rupeeBow = ring(.115, .034,
    seg: 14, side: 6, from: -math.pi / 2, to: math.pi / 2);

void _coins(Stage s, Pose p) {
  final a = Xf.move(-.42, -.62, -.16), b = Xf.move(.40, -.62, -.34);
  final c = Xf.move(.22, -.10 + .30 * math.sin(p.action * math.pi), .42) *
      Xf.ry(.12 * _wave(p.time, 1.1) + p.action * 2 * math.pi) *
      Xf.rx(-.10);
  s.byDepth([
    (a, () => s.add(_tall, Mats.gold, a)),
    (b, () => s.add(_short, Mats.amber, b)),
    (
      c,
      () => s.split(c, 0, 0, 1, .045, () => s.add(_coin, Mats.gold, c * _facing), () {
            s.add(_coin, Mats.gold, c * _facing);
            s.addSorted([
              Part(_rupeeBow, Mats.navy, c * Xf.move(.0, .115, .06)),
            ]);
            s.add(_rupeeBar, Mats.navy, c * Xf.move(0, .23, .07));
            s.add(_rupeeBar, Mats.navy, c * Xf.move(0, .115, .07));
            s.add(_rupeeBar, Mats.navy,
                c * Xf.move(-.08, 0, .07) * Xf.scale(.55, 1, 1));
            s.add(_rupeeLeg, Mats.navy,
                c * Xf.move(-.01, -.125, .07) * Xf.rz(-.86));
          })
    ),
  ]);
}

// ----------------------------------------------------------------- bar chart

final _plinth = roundBox(1.62, .10, .72, r: .045);
final _bar = roundBox(.27, 1, .27, r: .05);

void _bars(Stage s, Pose p) {
  const tall = [.42, .70, .58, 1.12];
  final mats = [Mats.lilac, Mats.blue, Mats.navy, Mats.gold];
  s.split(Xf.id, 0, 1, 0, -.60, () => s.add(_plinth, Mats.white, Xf.move(0, -.66, 0)), () {
    s.byDepth([
      for (var i = 0; i < 4; i++)
        () {
          final grow = _back(p.intro * 2 - i * .28) *
              (1 + .05 * _wave(p.time, 1.7, i * 1.1)) *
              (1 - .55 * math.sin(p.action * math.pi) * (i.isEven ? 1 : .6));
          final h = math.max(.02, tall[i] * grow);
          final at = Xf.move(-.57 + i * .38, -.60 + h / 2, 0) * Xf.scale(1, h, 1);
          return (at, () => s.add(_bar, mats[i], at));
        }(),
    ]);
  });
}

// ------------------------------------------------------------------- envelope

final _sleeve = extrude(roundRect(1.50, 1.02, .12), .20, bevel: .045);
final _flap = extrude(const [-.66, .44, 0, -.12, .66, .44], .05, bevel: .02);
final _fold = extrude(const [-.66, -.42, -.10, .0, .10, .0, .66, -.42], .03,
    bevel: .012);
final _dot = ball(.20, seg: 18);

void _envelope(Stage s, Pose p) {
  final lift = Xf.move(0, .03 * _wave(p.time, 1.6), 0);
  s.split(lift, 0, 0, 1, .10, () => s.addSlab(_sleeve, Mats.white, lift), () {
    s.addSlab(_fold, Mats.mist, lift * Xf.move(0, 0, .112));
    s.addSlab(_flap, Mats.lilac, lift * Xf.move(0, 0, .135));
    s.add(_badge, Mats.navy, lift * Xf.move(0, -.08, .17) * _facing * Xf.scale(.55));
    final pop = 1 + .10 * _wave(p.time, 3) + .5 * math.sin(p.action * math.pi);
    s.add(_dot, Mats.gold,
        lift * Xf.move(.68, .46, .16) * Xf.scale(math.max(.001, pop * _back(p.intro * 2 - 1))));
  });
}

// ----------------------------------------------------------------- light bulb

final _glass = lathe([
  smooth(const [
    .21, -.34, .27, -.20, .46, .02, .565, .26, .545, .52, .41, .74, //
    .21, .86, 0, .895,
  ]),
], seg: 32);
final _screw = lathe([
  [0, -.80, .08, -.80, .16, -.74, .20, -.66],
  [.20, -.66, .235, -.63, .235, -.59, .20, -.56],
  [.20, -.56, .235, -.53, .235, -.49, .20, -.46],
  [.20, -.46, .24, -.43, .24, -.37, .21, -.34],
], seg: 24);
final _ray = roundBox(.07, .20, .07, r: .033, s: 2);

void _bulb(Stage s, Pose p) {
  final glow = .5 + .5 * _wave(p.time, 2.6);
  s.byDepth([
    (
      Xf.id,
      () => s.split(Xf.id, 0, 1, 0, -.34, () => s.add(_screw, Mats.navy),
          () => s.add(_glass, Mats.gold))
    ),
    for (var i = 0; i < 5; i++)
      () {
        final turn = (i - 2) * .82;
        final at = Xf.move(0, .26, 0) *
            Xf.rz(-turn) *
            Xf.move(0, .84 + .05 * glow + .10 * p.burst, 0) *
            Xf.scale(.8 + .25 * glow + .3 * p.burst);
        return (at, () => s.add(_ray, Mats.blue, at));
      }(),
  ]);
}

// --------------------------------------------------------------------- target

Mesh _disc(double r, double front) => lathe([
      [r - .03, front - .10, r, front - .07, r, front - .03, r - .03, front],
      [r - .03, front, 0, front],
    ], seg: 40);
final _discBack = lathe([
  [0, -.12, .83, -.12],
  [.83, -.12, .86, -.08, .86, .03, .83, .06],
  [.83, .06, .60, .06],
], seg: 40);
final _d2 = _disc(.64, .085), _d3 = _disc(.42, .11);
final _d4 = _disc(.19, .14);
final _shaft = tube(const [0, 0, 0, 0, 0, .95], .032, side: 8);
final _vane = roundBox(.17, .015, .26, r: .006, s: 1);

void _target(Stage s, Pose p) {
  s.split(Xf.id, 0, 0, 1, .14, () {
    s.split(Xf.id, 0, 0, 1, .05, () => s.add(_discBack, Mats.navy, _facing), () {
      s.add(_d2, Mats.white, _facing);
      s.add(_d3, Mats.blue, _facing);
      s.add(_d4, Mats.gold, _facing);
    });
  }, () {
    // The arrow comes in from the front, hits the middle and shakes.
    final fly = p.action > 0 ? _ease((1 - p.action) * 2.6) : _ease(p.intro * 1.8 - .6);
    final shake = .05 * _wave(p.time, 26) * math.max(0, p.action - .25);
    final at = Xf.ry(.62 + shake) * Xf.rx(-.50 + shake) * Xf.move(0, 0, .12 + 1.4 * (1 - fly));
    s.addSorted([
      Part(_shaft, Mats.indigo, at),
      for (var i = 0; i < 3; i++)
        Part(_vane, i == 0 ? Mats.gold : Mats.blue,
            at * Xf.rz(i * 2 * math.pi / 3 + .5) * Xf.move(.10, 0, .84)),
    ]);
  });
}

// ---------------------------------------------------------------------- gears

Slab _gear(int teeth, double root, double tip, double hole, double depth) {
  final out = <double>[], inn = <double>[];
  for (var i = 0; i < teeth; i++) {
    for (final (k, r) in [(.0, root), (.24, root), (.34, tip), (.66, tip), (.76, root)]) {
      final a = (i + k) / teeth * 2 * math.pi;
      out.addAll([r * math.cos(a), r * math.sin(a)]);
      inn.addAll([hole * math.cos(a), hole * math.sin(a)]);
    }
  }
  return extrude(out, depth, bevel: .03, hole: inn);
}

final _bigGear = _gear(9, .56, .72, .27, .30), _smallGear = _gear(6, .30, .44, .14, .30);

void _gears(Stage s, Pose p) {
  // A tap turns both gears by exactly four teeth.
  final t = p.time * .5 + p.action * p.action * 8 * math.pi / 9;
  s.addSlabs([
    (_bigGear, Mats.navy, Xf.move(-.26, -.20, 0) * Xf.rz(t)),
    (_smallGear, Mats.gold, Xf.move(.555, .50, 0) * Xf.rz(-t * 1.5 + .30)),
  ]);
}

// -------------------------------------------------------------------- ID card

final _card = extrude(roundRect(1.50, 1.02, .14), .12, bevel: .04);
final _cardHead = extrude(roundRect(1.38, .22, .09, bottom: .02), .04, bevel: .015);
final _photo = extrude(roundRect(.42, .48, .07), .04, bevel: .015);
final _faceBall = ball(.095, seg: 14, squash: 1);
final _shoulders = extrude([-.15, -.10, .15, -.10, ...arc(0, -.10, .15, 0, 180, n: 8).sublist(2, 16)], .05, bevel: .015);
final _slot = roundBox(.26, .055, .03, r: .013, s: 1);

void _idCard(Stage s, Pose p) {
  final at = Xf.ry(p.action * p.action * 2 * math.pi);
  s.split(at, 0, 0, 1, .06, () => s.addSlab(_card, Mats.white, at), () {
    s.addSlab(_cardHead, Mats.navy, at * Xf.move(0, .34, .075));
    s.add(_slot, Mats.gold, at * Xf.move(0, .34, .105));
    s.addSlab(_photo, Mats.mist, at * Xf.move(-.42, -.12, .075));
    s.addSlab(_shoulders, Mats.blue, at * Xf.move(-.42, -.20, .115));
    s.add(_faceBall, Mats.blue, at * Xf.move(-.42, .02, .115));
    for (var i = 0; i < 3; i++) {
      s.add(_line, i == 0 ? Mats.indigo : Mats.lilac,
          at * Xf.move(.24 - i * .05, .05 - i * .17, .08) * Xf.scale(1.45 - i * .24, 1.2, 1));
    }
  });
}

// --------------------------------------------------------------------- rocket

final _hull = lathe([
  [0, -.50, .20, -.50],
  smooth(const [.20, -.50, .31, -.34, .37, -.06, .355, .20, .28, .46], n: 2),
], seg: 28);
final _nose = lathe([
  smooth(const [.28, .46, .20, .68, .10, .85, 0, .95], n: 2),
], seg: 28);
final _nozzle = lathe([
  [0, -.64, .20, -.64],
  [.20, -.64, .15, -.50],
], seg: 20);
final _fin = extrude(const [.28, -.10, .30, -.42, .60, -.66, .62, -.44, .50, -.22], .07, bevel: .025);
final _portRing = lathe([
  [.18, -.05, .18, .03, .15, .06],
  [.15, .06, 0, .06],
], seg: 24);
final _portGlass = lathe([
  [.12, 0, .12, .025, .07, .05, 0, .055],
], seg: 20);
final _flameOut = lathe([
  [0, -.62, .08, -.34, .135, -.12, .12, 0],
], seg: 14);

void _rocket(Stage s, Pose p) {
  final lift = p.action * (1 - p.action) * 4;
  final at = Xf.move(.18 * lift, .28 * lift + .03 * _wave(p.time, 2.2), 0) *
      Xf.rz(-.50) *
      Xf.ry(p.time * .35 + p.action * p.action * 2 * math.pi) *
      Xf.move(0, .06, 0) *
      Xf.scale(.92);
  final burn = .85 + .12 * _wave(p.time, 21) + .08 * _wave(p.time, 33) + .6 * lift;
  s.split(at, 0, 1, 0, -.64, () {
    s.add(_flameOut, Mats.flame, at * Xf.move(0, -.62, 0) * Xf.scale(1, burn, 1));
  }, () {
    void hull() => s.addSorted([
          Part(_nozzle, Mats.indigo, at),
          Part(_hull, Mats.white, at),
          Part(_nose, Mats.blue, at),
          for (var i = 0; i < 3; i++) ...[
            Part(_fin.edges, Mats.navy, at * Xf.ry(.5 + i * 2 * math.pi / 3)),
            Part(_fin.faces, Mats.navy, at * Xf.ry(.5 + i * 2 * math.pi / 3)),
          ],
        ]);
    void window(Xf side) {
      s.add(_portRing, Mats.navy, side * Xf.move(0, .17, .325) * _facing);
      s.add(_portGlass, Mats.blue, side * Xf.move(0, .17, .36) * _facing);
    }

    final other = at * Xf.ry(math.pi);
    s.split(at, 0, 0, 1, .33, () {
      s.split(other, 0, 0, 1, .33, hull, () => window(other));
    }, () => window(at));
  });
}

// ----------------------------------------------------------------- check mark

final _medal = lathe([
  [0, -.13, .78, -.13],
  [.78, -.13, .84, -.08, .84, .08, .78, .13],
  [.78, .13, .70, .13],
  [.70, .13, .67, .09],
  [.67, .09, 0, .09],
], seg: 44);

void _check(Stage s, Pose p) {
  final at = Xf.ry(p.action * p.action * 2 * math.pi);
  final up = _back(p.intro * 1.8 - .8) + .10 * math.sin(p.action * math.pi);
  s.split(at, 0, 0, 1, .09, () => s.add(_medal, Mats.blue, at * _facing), () {
    s.add(_medal, Mats.blue, at * _facing);
    s.addSlab(_tick, Mats.white,
        at * Xf.move(0, -.04, .15) * Xf.scale(math.max(.001, 1.35 * up)));
  });
}

// ----------------------------------------------------------------------- lock

final _case2 = roundBox(1.14, .90, .50, r: .15, s: 3);
final _shackle = ring(.33, .085, seg: 20, side: 10, from: 0, to: math.pi);
final _legs = lathe([
  [.085, -.34, .085, 0],
], seg: 10);
final _keyRing = lathe([
  [.17, 0, .17, .03, .14, .05, 0, .05],
], seg: 24);
final _keySlot = roundBox(.10, .26, .05, r: .024, s: 1);

void _lock(Stage s, Pose p) {
  final open = .16 * math.sin(p.action * math.pi);
  final up = Xf.move(0, .42 + open, 0);
  s.split(Xf.id, 0, 1, 0, .14, () {
    s.split(Xf.id, 0, 0, 1, .25, () => s.add(_case2, Mats.navy, Xf.move(0, -.31, 0)), () {
      s.add(_keySlot, Mats.gold, Xf.move(0, -.41, .26));
      s.add(_keyRing, Mats.gold, Xf.move(0, -.24, .25) * _facing);
    });
  }, () {
    s.addSorted([
      Part(_shackle, Mats.lilac, up),
      Part(_legs, Mats.lilac, up * Xf.move(.33, 0, 0)),
      Part(_legs, Mats.lilac, up * Xf.move(-.33, 0, 0)),
    ]);
  });
}
