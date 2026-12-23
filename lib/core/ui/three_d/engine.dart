import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Small 3D engine for the app's 3D objects. No packages and no image files:
/// shapes are built in code, lit on the CPU and drawn in one
/// [ui.Canvas.drawVertices] call.
///
/// Axes: x to the right, y up, z towards the viewer.

/// A turn/scale followed by a move.
class Xf {
  const Xf(this.a, this.b, this.c, this.d, this.e, this.f, this.g, this.h,
      this.i, this.x, this.y, this.z);

  final double a, b, c, d, e, f, g, h, i, x, y, z;

  static const Xf id = Xf(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0);

  static Xf move(double x, double y, double z) =>
      Xf(1, 0, 0, 0, 1, 0, 0, 0, 1, x, y, z);

  static Xf scale(double s, [double? sy, double? sz]) =>
      Xf(s, 0, 0, 0, sy ?? s, 0, 0, 0, sz ?? s, 0, 0, 0);

  static Xf rx(double r) {
    final k = math.cos(r), s = math.sin(r);
    return Xf(1, 0, 0, 0, k, -s, 0, s, k, 0, 0, 0);
  }

  static Xf ry(double r) {
    final k = math.cos(r), s = math.sin(r);
    return Xf(k, 0, s, 0, 1, 0, -s, 0, k, 0, 0, 0);
  }

  static Xf rz(double r) {
    final k = math.cos(r), s = math.sin(r);
    return Xf(k, -s, 0, s, k, 0, 0, 0, 1, 0, 0, 0);
  }

  Xf operator *(Xf o) => Xf(
        a * o.a + b * o.d + c * o.g,
        a * o.b + b * o.e + c * o.h,
        a * o.c + b * o.f + c * o.i,
        d * o.a + e * o.d + f * o.g,
        d * o.b + e * o.e + f * o.h,
        d * o.c + e * o.f + f * o.i,
        g * o.a + h * o.d + i * o.g,
        g * o.b + h * o.e + i * o.h,
        g * o.c + h * o.f + i * o.i,
        a * o.x + b * o.y + c * o.z + x,
        d * o.x + e * o.y + f * o.z + y,
        g * o.x + h * o.y + i * o.z + z,
      );
}

/// How a surface looks: dark side, own colour, lit side, and how shiny it is.
class Mat {
  Mat(this.dark, this.mid, this.light,
      {this.gloss = .45, double shine = 28, this.rim = .35, this.alpha = 1})
      : spec = Float32List.fromList([
          for (var i = 0; i < 256; i++) math.pow(i / 255, shine).toDouble()
        ]);

  final int dark, mid, light;
  final double gloss, rim, alpha;
  final Float32List spec;
}

class Mesh {
  Mesh(this.pos, this.nor, this.tris);
  final Float32List pos, nor;
  final Uint16List tris;
}

/// One thing to draw: a shape, its surface and where it is.
class Part {
  const Part(this.mesh, this.mat, [this.xf = Xf.id]);
  final Mesh mesh;
  final Mat mat;
  final Xf xf;
}

/// An outline pushed out in depth. The flat faces are kept apart from the
/// edges, because the face that looks at the viewer must be drawn last.
class Slab {
  Slab(this.edges, this.faces);
  final Mesh edges, faces;
}

class _Build {
  final List<double> p = [], n = [];
  final List<int> t = [];

  int v(double x, double y, double z, double nx, double ny, double nz) {
    p
      ..add(x)
      ..add(y)
      ..add(z);
    n
      ..add(nx)
      ..add(ny)
      ..add(nz);
    return p.length ~/ 3 - 1;
  }

  void tri(int a, int b, int c) => t
    ..add(a)
    ..add(b)
    ..add(c);

  void quad(int a, int b, int c, int d) {
    tri(a, b, c);
    tri(a, c, d);
  }

  Mesh get mesh => Mesh(
      Float32List.fromList(p), Float32List.fromList(n), Uint16List.fromList(t));
}

/// Box with rounded edges.
Mesh roundBox(double w, double h, double d, {double r = .05, int s = 2}) {
  final b = _Build();
  final hx = w / 2, hy = h / 2, hz = d / 2;
  r = math.min(r, math.min(hx, math.min(hy, hz)) * .999);
  final ix = hx - r, iy = hy - r, iz = hz - r;

  List<double> steps(double inner) => [
        for (var k = s; k >= 0; k--) -inner - r * math.tan(k / s * math.pi / 4),
        for (var k = 0; k <= s; k++) inner + r * math.tan(k / s * math.pi / 4),
      ];
  final xs = steps(ix), ys = steps(iy), zs = steps(iz);

  void face(List<double> us, List<double> vs,
      (double, double, double) Function(double, double) at) {
    final base = b.p.length ~/ 3;
    for (final v in vs) {
      for (final u in us) {
        final (x, y, z) = at(u, v);
        final cx = x.clamp(-ix, ix), cy = y.clamp(-iy, iy);
        final cz = z.clamp(-iz, iz);
        final nx = x - cx, ny = y - cy, nz = z - cz;
        final l = 1 / math.sqrt(nx * nx + ny * ny + nz * nz);
        b.v(cx + nx * l * r, cy + ny * l * r, cz + nz * l * r, nx * l, ny * l,
            nz * l);
      }
    }
    final m = us.length;
    for (var j = 0; j < vs.length - 1; j++) {
      for (var i = 0; i < m - 1; i++) {
        final o = base + j * m + i;
        b.quad(o, o + 1, o + m + 1, o + m);
      }
    }
  }

  face(xs, ys, (u, v) => (u, v, hz));
  face(xs, ys, (u, v) => (-u, v, -hz));
  face(zs, ys, (u, v) => (hx, v, -u));
  face(zs, ys, (u, v) => (-hx, v, u));
  face(xs, zs, (u, v) => (u, hy, -v));
  face(xs, zs, (u, v) => (u, -hy, v));
  return b.mesh;
}

/// Adds points between the given ones, so that a turned shape has a soft
/// outline. [pts] is `[x, y, ...]`.
List<double> smooth(List<double> pts, {int n = 3}) {
  final last = pts.length ~/ 2 - 1;
  double at(int i, int c) => pts[2 * i.clamp(0, last) + c];
  return [
    for (var i = 0; i < last; i++)
      for (var k = 0; k < n; k++)
        for (var c = 0; c < 2; c++)
          () {
            final t = k / n;
            final p0 = at(i - 1, c), p1 = at(i, c);
            final p2 = at(i + 1, c), p3 = at(i + 2, c);
            return .5 *
                (2 * p1 +
                    (p2 - p0) * t +
                    (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                    (3 * p1 - p0 - 3 * p2 + p3) * t * t * t);
          }(),
    pts[2 * last],
    pts[2 * last + 1],
  ];
}

/// Shape turned around the y axis. Each run is `[radius, height, ...]` going
/// up the outside. A run is smooth; a sharp edge falls between two runs.
Mesh lathe(List<List<double>> runs, {int seg = 28}) {
  final b = _Build();
  for (final run in runs) {
    final n = run.length ~/ 2;
    final nr = List<double>.filled(n, 0), ny = List<double>.filled(n, 0);
    for (var k = 0; k < n - 1; k++) {
      final dr = run[2 * k + 2] - run[2 * k];
      final dy = run[2 * k + 3] - run[2 * k + 1];
      final l = math.max(1e-9, math.sqrt(dr * dr + dy * dy));
      nr[k] += dy / l;
      ny[k] -= dr / l;
      nr[k + 1] += dy / l;
      ny[k + 1] -= dr / l;
    }
    final base = b.p.length ~/ 3;
    for (var k = 0; k < n; k++) {
      final l = math.max(1e-9, math.sqrt(nr[k] * nr[k] + ny[k] * ny[k]));
      for (var i = 0; i <= seg; i++) {
        final u = i / seg * 2 * math.pi;
        final co = math.cos(u), si = math.sin(u);
        b.v(run[2 * k] * co, run[2 * k + 1], -run[2 * k] * si, nr[k] / l * co,
            ny[k] / l, -nr[k] / l * si);
      }
    }
    for (var k = 0; k < n - 1; k++) {
      for (var i = 0; i < seg; i++) {
        final o = base + k * (seg + 1) + i;
        b.quad(o, o + 1, o + seg + 2, o + seg + 1);
      }
    }
  }
  return b.mesh;
}

Mesh ball(double r, {int seg = 20, double squash = 1}) => lathe([
      [
        for (var k = 0; k <= seg ~/ 2; k++) ...[
          r * math.cos(-math.pi / 2 + math.pi * k / (seg ~/ 2)),
          r * squash * math.sin(-math.pi / 2 + math.pi * k / (seg ~/ 2)),
        ]
      ]
    ], seg: seg);

/// Ring lying in the x/y plane, or part of one ([from] to [to], in radians).
Mesh ring(double big, double r,
    {int seg = 40, int side = 8, double from = 0, double to = 2 * math.pi}) {
  final b = _Build();
  for (var i = 0; i <= seg; i++) {
    final u = from + (to - from) * i / seg;
    final cu = math.cos(u), su = math.sin(u);
    for (var j = 0; j <= side; j++) {
      final v = j / side * 2 * math.pi;
      final cv = math.cos(v), sv = math.sin(v);
      b.v((big + r * cv) * cu, (big + r * cv) * su, r * sv, cv * cu, cv * su,
          sv);
    }
  }
  for (var i = 0; i < seg; i++) {
    for (var j = 0; j < side; j++) {
      final o = i * (side + 1) + j;
      b.quad(o, o + side + 1, o + side + 2, o + 1);
    }
  }
  return b.mesh;
}

/// Round bar that follows [path] (`[x, y, z, ...]`), closed at both ends.
Mesh tube(List<double> path, double r, {int side = 8}) {
  final b = _Build();
  final n = path.length ~/ 3;
  var nx = 0.0, ny = 0.0, nz = 0.0;
  for (var k = 0; k < n; k++) {
    final p = math.max(0, k - 1) * 3, q = math.min(n - 1, k + 1) * 3;
    var tx = path[q] - path[p];
    var ty = path[q + 1] - path[p + 1];
    var tz = path[q + 2] - path[p + 2];
    final l = 1 / math.sqrt(tx * tx + ty * ty + tz * tz);
    tx *= l;
    ty *= l;
    tz *= l;
    if (k == 0) {
      if (ty.abs() < .9) {
        ny = 1;
      } else {
        nx = 1;
      }
    }
    final dot = nx * tx + ny * ty + nz * tz;
    nx -= dot * tx;
    ny -= dot * ty;
    nz -= dot * tz;
    final m = 1 / math.sqrt(nx * nx + ny * ny + nz * nz);
    nx *= m;
    ny *= m;
    nz *= m;
    final bx = ty * nz - tz * ny, by = tz * nx - tx * nz;
    final bz = tx * ny - ty * nx;
    final cx = path[3 * k], cy = path[3 * k + 1], cz = path[3 * k + 2];
    for (var j = 0; j <= side; j++) {
      final v = j / side * 2 * math.pi;
      final co = math.cos(v), si = math.sin(v);
      final ox = nx * co + bx * si, oy = ny * co + by * si;
      final oz = nz * co + bz * si;
      b.v(cx + ox * r, cy + oy * r, cz + oz * r, ox, oy, oz);
    }
    if (k == 0 || k == n - 1) {
      final e = k == 0 ? -1.0 : 1.0;
      final o = b.p.length ~/ 3 - side - 1;
      final c = b.v(cx + tx * r * .6 * e, cy + ty * r * .6 * e,
          cz + tz * r * .6 * e, tx * e, ty * e, tz * e);
      for (var j = 0; j < side; j++) {
        k == 0 ? b.tri(c, o + j + 1, o + j) : b.tri(c, o + j, o + j + 1);
      }
      if (k == 0) {
        // Keep the rings evenly spaced in the vertex list.
        for (var j = 0; j < side; j++) {
          b.v(cx, cy, cz, tx, ty, tz);
        }
      }
    }
  }
  final step = side + 1;
  int at(int k) => k == 0 ? 0 : 2 * step + (k - 1) * step;
  for (var k = 0; k < n - 1; k++) {
    for (var j = 0; j < side; j++) {
      b.quad(at(k) + j, at(k) + j + 1, at(k + 1) + j + 1, at(k + 1) + j);
    }
  }
  return b.mesh;
}

/// Solid with flat sides. [faces] are corner numbers, counter-clockwise.
Mesh solid(List<double> pts, List<List<int>> faces) {
  final b = _Build();
  for (final f in faces) {
    final p = [for (final i in f) pts.sublist(3 * i, 3 * i + 3)];
    final ux = p[1][0] - p[0][0], uy = p[1][1] - p[0][1];
    final uz = p[1][2] - p[0][2];
    final vx = p[2][0] - p[0][0], vy = p[2][1] - p[0][1];
    final vz = p[2][2] - p[0][2];
    var nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    final l = 1 / math.sqrt(nx * nx + ny * ny + nz * nz);
    nx *= l;
    ny *= l;
    nz *= l;
    final o = [for (final q in p) b.v(q[0], q[1], q[2], nx, ny, nz)];
    for (var i = 1; i < o.length - 1; i++) {
      b.tri(o[0], o[i], o[i + 1]);
    }
  }
  return b.mesh;
}

/// Pushes a closed outline (`[x, y, ...]`, counter-clockwise) out in depth.
/// [hole] is an optional inner outline with the same number of points.
Slab extrude(List<double> outline, double depth,
    {double bevel = .03, int s = 2, List<double>? hole}) {
  final e = _Build(), f = _Build();
  final hz = depth / 2;
  bevel = math.min(bevel, hz * .99);

  // Returns the outline moved in by the bevel, for the flat faces.
  List<double> edge(List<double> q) {
    final n = q.length ~/ 2;
    final ex = List<double>.filled(n, 0), ey = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final dx = q[2 * j] - q[2 * i], dy = q[2 * j + 1] - q[2 * i + 1];
      final l = 1 / math.max(1e-9, math.sqrt(dx * dx + dy * dy));
      ex[i] = dy * l;
      ey[i] = -dx * l;
    }
    final inset = List<double>.filled(2 * n, 0);
    final mx = List<double>.filled(n, 0), my = List<double>.filled(n, 0);
    final soft = List<bool>.filled(n, false);
    for (var i = 0; i < n; i++) {
      final h = (i + n - 1) % n;
      final dot = ex[h] * ex[i] + ey[h] * ey[i];
      final k = 1 / math.max(.35, 1 + dot);
      mx[i] = (ex[h] + ex[i]) * k;
      my[i] = (ey[h] + ey[i]) * k;
      soft[i] = dot > .8;
      inset[2 * i] = q[2 * i] - mx[i] * bevel;
      inset[2 * i + 1] = q[2 * i + 1] - my[i] * bevel;
    }
    final rows = 2 * (s + 1);
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final base = e.p.length ~/ 3;
      for (final v in [i, j]) {
        var nx = ex[i], ny = ey[i];
        if (soft[v]) {
          final l = 1 / math.sqrt(mx[v] * mx[v] + my[v] * my[v]);
          nx = mx[v] * l;
          ny = my[v] * l;
        }
        for (var r = 0; r < rows; r++) {
          final back = r <= s;
          final a = (back ? r : rows - 1 - r) / s * math.pi / 2;
          final si = math.sin(a), co = math.cos(a);
          final z = (hz - bevel + bevel * co) * (back ? -1 : 1);
          e.v(
              q[2 * v] - mx[v] * bevel * (1 - si),
              q[2 * v + 1] - my[v] * bevel * (1 - si),
              z,
              nx * si,
              ny * si,
              back ? -co : co);
        }
      }
      for (var r = 0; r < rows - 1; r++) {
        e.quad(base + r, base + rows + r, base + rows + r + 1, base + r + 1);
      }
    }
    return inset;
  }

  final o = edge(outline);
  final n = o.length ~/ 2;
  if (hole != null) {
    final reversed = [
      for (var i = n - 1; i >= 0; i--) ...[hole[2 * i], hole[2 * i + 1]]
    ];
    final h = edge(reversed);
    for (final z in [hz, -hz]) {
      final nz = z > 0 ? 1.0 : -1.0;
      final base = f.p.length ~/ 3;
      for (var i = 0; i < n; i++) {
        f.v(o[2 * i], o[2 * i + 1], z, 0, 0, nz);
        final k = n - 1 - i;
        f.v(h[2 * k], h[2 * k + 1], z, 0, 0, nz);
      }
      for (var i = 0; i < n; i++) {
        final a = base + 2 * i, b = base + 2 * ((i + 1) % n);
        z > 0 ? f.quad(a, b, b + 1, a + 1) : f.quad(a, a + 1, b + 1, b);
      }
    }
  } else {
    final cut = _cutPolygon(o);
    for (final z in [hz, -hz]) {
      final base = f.p.length ~/ 3;
      for (var i = 0; i < n; i++) {
        f.v(o[2 * i], o[2 * i + 1], z, 0, 0, z > 0 ? 1 : -1);
      }
      for (var i = 0; i < cut.length; i += 3) {
        z > 0
            ? f.tri(base + cut[i], base + cut[i + 1], base + cut[i + 2])
            : f.tri(base + cut[i], base + cut[i + 2], base + cut[i + 1]);
      }
    }
  }
  return Slab(e.mesh, f.mesh);
}

/// Cuts a simple polygon into triangles by taking its corners off one by one.
List<int> _cutPolygon(List<double> q) {
  final v = [for (var i = 0; i < q.length ~/ 2; i++) i];
  final out = <int>[];
  double cross(int a, int b, int c) =>
      (q[2 * b] - q[2 * a]) * (q[2 * c + 1] - q[2 * a + 1]) -
      (q[2 * c] - q[2 * a]) * (q[2 * b + 1] - q[2 * a + 1]);
  while (v.length > 3) {
    var done = false;
    for (var i = 0; i < v.length && !done; i++) {
      final a = v[(i + v.length - 1) % v.length], b = v[i];
      final c = v[(i + 1) % v.length];
      if (cross(a, b, c) <= 1e-12) continue;
      final clear = v.every((p) =>
          p == a ||
          p == b ||
          p == c ||
          cross(a, b, p) < 0 ||
          cross(b, c, p) < 0 ||
          cross(c, a, p) < 0);
      if (!clear) continue;
      out.addAll([a, b, c]);
      v.removeAt(i);
      done = true;
    }
    if (!done) break;
  }
  if (v.length == 3) out.addAll(v);
  return out;
}

/// Points along an arc, for outlines.
List<double> arc(double cx, double cy, double r, double from, double to,
        {int n = 7}) =>
    [
      for (var i = 0; i <= n; i++) ...[
        cx + r * math.cos((from + (to - from) * i / n) * math.pi / 180),
        cy + r * math.sin((from + (to - from) * i / n) * math.pi / 180),
      ]
    ];

/// Outline of a rectangle. [r] is the corner radius: one for all, or top and
/// bottom apart.
List<double> roundRect(double w, double h, double r, {double? bottom}) {
  final x = w / 2, y = h / 2, t = r, b = bottom ?? r;
  return [
    if (b > 0) ...arc(-x + b, -y + b, b, 180, 270) else ...[-x, -y],
    if (b > 0) ...arc(x - b, -y + b, b, 270, 360) else ...[x, -y],
    if (t > 0) ...arc(x - t, y - t, t, 0, 90) else ...[x, y],
    if (t > 0) ...arc(-x + t, y - t, t, 90, 180) else ...[-x, y],
  ];
}

/// Collects shapes from back to front and draws them in one go.
///
/// Shapes are drawn in the order they are added, so an object adds its far
/// parts first. [split] works out that order for two groups of parts.
class Stage {
  Float32List _xy = Float32List(2 * 6000), _z = Float32List(6000);
  Int32List _argb = Int32List(6000);
  Uint16List _idx = Uint16List(3 * 9000);
  int _v = 0, _i = 0;

  Xf _view = Xf.id;
  double _cam = 5, _cx = 0, _cy = 0, _scale = 1;

  // Light from the top left, and the direction halfway to the viewer.
  static const _lx = -.42, _ly = .70, _lz = .58;
  static const _hx = -.236, _hy = .394, _hz = .888;

  int get triangles => _i ~/ 3;

  /// Starts a new picture.
  void start(Xf view,
      {double cx = 0, double cy = 0, double scale = 1, double cam = 5}) {
    _v = 0;
    _i = 0;
    aim(view, cx: cx, cy: cy, scale: scale, cam: cam);
  }

  /// Points the view somewhere else in the same picture.
  void aim(Xf view,
      {double cx = 0, double cy = 0, double scale = 1, double cam = 5}) {
    _view = view;
    _cx = cx;
    _cy = cy;
    _scale = scale;
    _cam = cam;
  }

  void _room(int verts, int idx) {
    if (_v + verts > _z.length) {
      final n = math.max(_z.length * 2, _v + verts);
      _xy = Float32List(2 * n)..setAll(0, _xy);
      _z = Float32List(n)..setAll(0, _z);
      _argb = Int32List(n)..setAll(0, _argb);
    }
    if (_i + idx > _idx.length) {
      _idx = Uint16List(math.max(_idx.length * 2, _i + idx))..setAll(0, _idx);
    }
  }

  /// Places and lights the points of one shape. Returns its first point.
  int _place(Part part) {
    final m = part.mesh, mat = part.mat, w = _view * part.xf;
    final pos = m.pos, nor = m.nor, n = pos.length;
    _room(n ~/ 3, m.tris.length);
    final first = _v;
    final dr = (mat.dark >> 16 & 255).toDouble();
    final dg = (mat.dark >> 8 & 255).toDouble();
    final db = (mat.dark & 255).toDouble();
    final mr = (mat.mid >> 16 & 255).toDouble();
    final mg = (mat.mid >> 8 & 255).toDouble();
    final mb = (mat.mid & 255).toDouble();
    final lr = (mat.light >> 16 & 255).toDouble();
    final lg = (mat.light >> 8 & 255).toDouble();
    final lb = (mat.light & 255).toDouble();
    final alpha = (mat.alpha * 255).round() << 24;
    for (var k = 0; k < n; k += 3) {
      final px = pos[k], py = pos[k + 1], pz = pos[k + 2];
      final x = w.a * px + w.b * py + w.c * pz + w.x;
      final y = w.d * px + w.e * py + w.f * pz + w.y;
      final z = w.g * px + w.h * py + w.i * pz + w.z;
      final ax = nor[k], ay = nor[k + 1], az = nor[k + 2];
      var nx = w.a * ax + w.b * ay + w.c * az;
      var ny = w.d * ax + w.e * ay + w.f * az;
      var nz = w.g * ax + w.h * ay + w.i * az;
      final l = 1 / math.sqrt(nx * nx + ny * ny + nz * nz + 1e-12);
      nx *= l;
      ny *= l;
      nz *= l;
      final p = _scale * _cam / (_cam - z);
      _xy[2 * _v] = _cx + x * p;
      _xy[2 * _v + 1] = _cy - y * p;
      _z[_v] = z;

      final key = nx * _lx + ny * _ly + nz * _lz;
      final side = nx * .8 + nz * .6;
      var s = .16 +
          .20 * (ny * .5 + .5) +
          .56 * (key > 0 ? key : 0) +
          .10 * (side > 0 ? side : 0) +
          .07 * y -
          .05 * x;
      if (s < 0) s = 0;
      if (s > 1) s = 1;
      double r, g, b;
      if (s < .5) {
        final u = s * 2;
        r = dr + (mr - dr) * u;
        g = dg + (mg - dg) * u;
        b = db + (mb - db) * u;
      } else {
        final u = s * 2 - 1;
        r = mr + (lr - mr) * u;
        g = mg + (lg - mg) * u;
        b = mb + (lb - mb) * u;
      }
      final h = nx * _hx + ny * _hy + nz * _hz;
      if (h > 0) {
        final sp = mat.spec[(h * 255).toInt() & 255] * mat.gloss;
        r += (255 - r) * sp;
        g += (255 - g) * sp;
        b += (255 - b) * sp;
      }
      final edge = 1 - (nz > 0 ? nz : 0);
      final rim = edge * edge * edge * mat.rim;
      r += (168 - r) * rim;
      g += (186 - g) * rim;
      b += (255 - b) * rim;
      _argb[_v] = alpha |
          (r > 255 ? 255 : r.toInt()) << 16 |
          (g > 255 ? 255 : g.toInt()) << 8 |
          (b > 255 ? 255 : b.toInt());
      _v++;
    }
    return first;
  }

  bool _faces(int a, int b, int c) =>
      (_xy[2 * b] - _xy[2 * a]) * (_xy[2 * c + 1] - _xy[2 * a + 1]) <
      (_xy[2 * c] - _xy[2 * a]) * (_xy[2 * b + 1] - _xy[2 * a + 1]);

  /// Adds a shape that never hides part of itself (box, ball, coin).
  void add(Mesh mesh, Mat mat, [Xf xf = Xf.id]) {
    final o = _place(Part(mesh, mat, xf));
    final t = mesh.tris;
    for (var k = 0; k < t.length; k += 3) {
      final a = o + t[k], b = o + t[k + 1], c = o + t[k + 2];
      if (!_faces(a, b, c)) continue;
      _idx[_i++] = a;
      _idx[_i++] = b;
      _idx[_i++] = c;
    }
  }

  static final Int32List _count = Int32List(513);

  /// Adds shapes that can hide each other. Their triangles are put in order
  /// of distance.
  void addSorted(List<Part> parts) {
    final tri = <int>[];
    final far = <double>[];
    var lo = double.infinity, hi = double.negativeInfinity;
    for (final p in parts) {
      final o = _place(p);
      final t = p.mesh.tris;
      for (var k = 0; k < t.length; k += 3) {
        final a = o + t[k], b = o + t[k + 1], c = o + t[k + 2];
        if (!_faces(a, b, c)) continue;
        tri
          ..add(a)
          ..add(b)
          ..add(c);
        final z = _z[a] + _z[b] + _z[c];
        far.add(z);
        if (z < lo) lo = z;
        if (z > hi) hi = z;
      }
    }
    if (far.isEmpty) return;
    _room(0, tri.length);
    final k = 511.99 / math.max(1e-6, hi - lo);
    _count.fillRange(0, 513, 0);
    for (final z in far) {
      _count[((z - lo) * k).toInt() + 1]++;
    }
    for (var i = 1; i < 513; i++) {
      _count[i] += _count[i - 1];
    }
    for (var i = 0; i < far.length; i++) {
      final slot = _i + 3 * _count[((far[i] - lo) * k).toInt()]++;
      _idx[slot] = tri[3 * i];
      _idx[slot + 1] = tri[3 * i + 1];
      _idx[slot + 2] = tri[3 * i + 2];
    }
    _i += tri.length;
  }

  /// Adds slabs that lie side by side in the same depth.
  void addSlabs(List<(Slab, Mat, Xf)> slabs) {
    addSorted([for (final (s, m, x) in slabs) Part(s.edges, m, x)]);
    for (final (s, m, x) in slabs) {
      add(s.faces, m, x);
    }
  }

  void addSlab(Slab slab, Mat mat, [Xf xf = Xf.id]) =>
      addSlabs([(slab, mat, xf)]);

  /// Draws [behind] and [front] in the right order. They lie on either side of
  /// the plane at distance [d] along the direction ([nx], [ny], [nz]).
  void split(Xf xf, double nx, double ny, double nz, double d,
      void Function() behind, void Function() front) {
    final w = _view * xf;
    final ax = w.a * nx + w.b * ny + w.c * nz;
    final ay = w.d * nx + w.e * ny + w.f * nz;
    final az = w.g * nx + w.h * ny + w.i * nz;
    final side = -ax * (ax * d + w.x) -
        ay * (ay * d + w.y) +
        az * (_cam - az * d - w.z);
    if (side > 0) {
      behind();
      front();
    } else {
      front();
      behind();
    }
  }

  /// Draws separate things from far to near, by the distance of their centre.
  void byDepth(List<(Xf, void Function())> items) {
    double z(Xf m) => _view.g * m.x + _view.h * m.y + _view.i * m.z;
    items.sort((a, b) => z(a.$1).compareTo(z(b.$1)));
    for (final (_, draw) in items) {
      draw();
    }
  }

  void paint(ui.Canvas canvas) {
    if (_i == 0) return;
    final v = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(_xy, 0, 2 * _v),
      colors: Int32List.sublistView(_argb, 0, _v),
      indices: Uint16List.sublistView(_idx, 0, _i),
    );
    canvas.drawVertices(v, ui.BlendMode.dst, ui.Paint());
    v.dispose();
  }
}
