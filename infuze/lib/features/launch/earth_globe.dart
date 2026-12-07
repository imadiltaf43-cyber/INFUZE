import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// ---------------------------------------------------------------------------
// Illustration-only colours for the globe artwork (not UI tokens).
// ---------------------------------------------------------------------------
abstract final class _Palette {
  static const atmosphere = Color(0xFF63A4FF);
  static const hub = Color(0xFFFFD27A);
  static const homeHub = Color(0xFF7CF0C2);
  static const arc = Color(0xFF9FC2FF);
  static const pulse = Color(0xFFFFFFFF);
  static const fallbackLight = Color(0xFF3F7BE0);
  static const fallbackDark = Color(0xFF0B1E4A);
}

/// A creator hub on the globe (latitude / longitude in degrees).
class _Hub {
  const _Hub(this.lat, this.lon, {this.home = false});
  final double lat;
  final double lon;
  final bool home;
}

const _hubs = <String, _Hub>{
  'khi': _Hub(24.86, 67.00, home: true),
  'lhr': _Hub(31.52, 74.36, home: true),
  'isb': _Hub(33.68, 73.05, home: true),
  'dxb': _Hub(25.20, 55.27),
  'lon': _Hub(51.50, -0.12),
  'nyc': _Hub(40.71, -74.00),
  'la': _Hub(34.05, -118.24),
  'sao': _Hub(-23.55, -46.63),
  'lag': _Hub(6.52, 3.38),
  'sgp': _Hub(1.35, 103.82),
  'tyo': _Hub(35.68, 139.69),
  'syd': _Hub(-33.87, 151.21),
};

const _links = [
  ('khi', 'dxb'), ('lhr', 'lon'), ('isb', 'tyo'), ('khi', 'sgp'), ('dxb', 'lon'),
  ('lon', 'nyc'), ('nyc', 'la'), ('nyc', 'sao'), ('lon', 'lag'), ('sgp', 'syd'),
  ('lhr', 'nyc'), ('khi', 'lag'),
];

// ---------------------------------------------------------------------------
// Minimal 3x3 rotation maths (row-major). R maps world -> view.
// ---------------------------------------------------------------------------
typedef _M3 = List<double>;

_M3 _rotX(double a) {
  final c = math.cos(a), s = math.sin(a);
  return [1, 0, 0, 0, c, -s, 0, s, c];
}

_M3 _rotY(double a) {
  final c = math.cos(a), s = math.sin(a);
  return [c, 0, s, 0, 1, 0, -s, 0, c];
}

_M3 _mul(_M3 a, _M3 b) => [
  for (var r = 0; r < 3; r++)
    for (var c = 0; c < 3; c++)
      a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c],
];

/// Keeps the matrix a pure rotation despite floating-point drift (Gram–Schmidt on rows).
_M3 _orthonormalize(_M3 m) {
  var x = [m[0], m[1], m[2]];
  var y = [m[3], m[4], m[5]];
  double dot(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  List<double> norm(List<double> a) {
    final l = math.sqrt(dot(a, a));
    return [a[0] / l, a[1] / l, a[2] / l];
  }

  x = norm(x);
  final d = dot(x, y);
  y = norm([y[0] - d * x[0], y[1] - d * x[1], y[2] - d * x[2]]);
  final z = [
    x[1] * y[2] - x[2] * y[1],
    x[2] * y[0] - x[0] * y[2],
    x[0] * y[1] - x[1] * y[0],
  ];
  return [...x, ...y, ...z];
}

/// Unit vector for a latitude / longitude (matches the shader's texture mapping).
(double, double, double) _toWorld(double latDeg, double lonDeg) {
  final la = latDeg * math.pi / 180, lo = lonDeg * math.pi / 180;
  return (math.cos(la) * math.sin(lo), math.sin(la), math.cos(la) * math.cos(lo));
}

(double, double, double) _apply(_M3 m, (double, double, double) v) => (
  m[0] * v.$1 + m[1] * v.$2 + m[2] * v.$3,
  m[3] * v.$1 + m[4] * v.$2 + m[5] * v.$3,
  m[6] * v.$1 + m[7] * v.$2 + m[8] * v.$3,
);

/// Orientation + clock shared by the painters (repaints every frame).
class _GlobeState extends ChangeNotifier {
  // Start facing Pakistan, tilted so the northern hemisphere leans towards the viewer.
  _M3 rot = _mul(_rotX(0.38), _rotY(-70 * math.pi / 180));
  double time = 0;

  void tick() => notifyListeners();
}

/// Interactive, seamless 3D Earth. Drag in any direction to turn it (with inertia); when
/// left alone it spins slowly and sweeps its tilt so the poles come into view too.
class EarthGlobe extends StatefulWidget {
  const EarthGlobe({super.key, this.radiusFactor = 0.40});

  /// Globe radius as a fraction of the shorter side of the available space.
  final double radiusFactor;

  @override
  State<EarthGlobe> createState() => _EarthGlobeState();
}

class _EarthGlobeState extends State<EarthGlobe> with SingleTickerProviderStateMixin {
  static const _spin = 0.16; // rad/s around the Earth's own axis
  static const _tiltAmp = 0.55; // rad: how far the idle tilt sweep leans
  static const _tiltPeriod = 26.0; // s for one full sweep

  final _state = _GlobeState();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  ui.FragmentShader? _shader;
  ui.Image? _earth;

  bool _dragging = false;
  double _radius = 1;
  // Inertia after a fling, in rad/s around the view's x and y axes.
  double _vx = 0, _vy = 0;
  double _idle = 0; // seconds since the last touch (auto motion fades back in)

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _load();
  }

  Future<void> _load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/globe.frag');
      final data = await rootBundle.load('assets/images/earth_blue_marble.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 2048,
      );
      final image = (await codec.getNextFrame()).image;
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _shader = program.fragmentShader();
        _earth = image;
      });
    } catch (_) {
      // No shader support (e.g. some test environments): the shaded fallback sphere stays.
    }
  }

  void _onTick(Duration now) {
    final dt = _last == Duration.zero
        ? 0.0
        : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (dt == 0) return;
    _state.time += dt;

    var r = _state.rot;
    if (!_dragging) {
      _idle += dt;
      // Fling inertia (view-space rotation), decaying smoothly.
      if (_vx.abs() + _vy.abs() > 1e-4) {
        r = _mul(_mul(_rotY(_vy * dt), _rotX(_vx * dt)), r);
        final decay = math.exp(-2.2 * dt);
        _vx *= decay;
        _vy *= decay;
      }
      // Idle motion fades back in after a touch: spin about the Earth's axis plus a slow
      // tilt sweep (view x-axis) that reveals both poles over time.
      final ease = (_idle / 1.5).clamp(0.0, 1.0);
      final t = _state.time;
      final w = 2 * math.pi / _tiltPeriod;
      final tiltRate = _tiltAmp * w * math.cos(w * t);
      r = _mul(_rotX(tiltRate * dt * ease), _mul(r, _rotY(_spin * dt * ease)));
    }
    _state.rot = _orthonormalize(r);
    _state.tick();
  }

  void _onPanStart(DragStartDetails _) {
    _dragging = true;
    _vx = _vy = 0;
  }

  void _onPanUpdate(DragUpdateDetails d) {
    // Arcball-style: horizontal drag turns around the view's y-axis, vertical around x.
    final ax = d.delta.dy / _radius, ay = d.delta.dx / _radius;
    _state.rot = _orthonormalize(_mul(_mul(_rotY(ay), _rotX(ax)), _state.rot));
  }

  void _onPanEnd(DragEndDetails d) {
    _dragging = false;
    _idle = 0;
    _vx = (d.velocity.pixelsPerSecond.dy / _radius).clamp(-6.0, 6.0);
    _vy = (d.velocity.pixelsPerSecond.dx / _radius).clamp(-6.0, 6.0);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    _earth?.dispose();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        _radius = math.min(c.maxWidth, c.maxHeight) * widget.radiusFactor;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(c.maxWidth, c.maxHeight),
              painter: _GlobePainter(
                state: _state,
                radius: _radius,
                shader: _shader,
                earth: _earth,
              ),
              foregroundPainter: _NetworkPainter(state: _state, radius: _radius),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Sphere (GPU shader) with a shaded fallback.
// ---------------------------------------------------------------------------
class _GlobePainter extends CustomPainter {
  _GlobePainter({
    required this.state,
    required this.radius,
    required this.shader,
    required this.earth,
  }) : super(repaint: state);

  final _GlobeState state;
  final double radius;
  final ui.FragmentShader? shader;
  final ui.Image? earth;

  // Sunlight from the upper left, slightly in front of the globe (view space, y up).
  static const _light = (-0.45, 0.38, 0.82);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final s = shader, img = earth;
    if (s != null && img != null) {
      final r = state.rot;
      final l = math.sqrt(
        _light.$1 * _light.$1 + _light.$2 * _light.$2 + _light.$3 * _light.$3,
      );
      var i = 0;
      void f(double v) => s.setFloat(i++, v);
      f(center.dx);
      f(center.dy);
      f(radius);
      for (final v in r) {
        f(v);
      }
      f(_light.$1 / l);
      f(_light.$2 / l);
      f(_light.$3 / l);
      f(_Palette.atmosphere.r);
      f(_Palette.atmosphere.g);
      f(_Palette.atmosphere.b);
      s.setImageSampler(0, img, filterQuality: FilterQuality.low);
      canvas.drawRect(
        Rect.fromCircle(center: center, radius: radius * 1.2),
        Paint()..shader = s,
      );
      return;
    }
    // Fallback: shaded blue sphere with an atmosphere ring.
    canvas.drawCircle(
      center,
      radius * 1.08,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _Palette.atmosphere.withValues(alpha: 0.35),
            _Palette.atmosphere.withValues(alpha: 0),
          ],
          stops: const [0.88, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.08)),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.45),
          colors: [_Palette.fallbackLight, _Palette.fallbackDark],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_GlobePainter old) =>
      old.radius != radius || old.shader != shader || old.earth != earth;
}

// ---------------------------------------------------------------------------
// Creator hubs and the arcs between them, projected with the same rotation.
// ---------------------------------------------------------------------------
class _NetworkPainter extends CustomPainter {
  _NetworkPainter({required this.state, required this.radius}) : super(repaint: state);

  final _GlobeState state;
  final double radius;

  static final Map<String, (double, double, double)> _world = {
    for (final e in _hubs.entries) e.key: _toWorld(e.value.lat, e.value.lon),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rot = state.rot;
    final t = state.time;

    Offset screen((double, double, double) v) => c + Offset(v.$1, -v.$2) * radius;

    // A point is hidden when it is behind the sphere and inside its silhouette.
    bool hidden((double, double, double) v) =>
        v.$3 < 0 && v.$1 * v.$1 + v.$2 * v.$2 < 1;

    // Arcs: great circles lifted above the surface.
    const steps = 48;
    for (var k = 0; k < _links.length; k++) {
      final (ia, ib) = _links[k];
      final a = _world[ia]!, b = _world[ib]!;
      final cosW = (a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3).clamp(-1.0, 1.0);
      final omega = math.acos(cosW);
      if (omega < 1e-3) continue;
      final sinW = math.sin(omega);
      final lift = 0.06 + 0.16 * omega / math.pi;

      final pts = <(double, double, double)>[];
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        final wa = math.sin((1 - u) * omega) / sinW, wb = math.sin(u * omega) / sinW;
        final h = 1 + lift * math.sin(math.pi * u);
        pts.add(_apply(rot, (
          (wa * a.$1 + wb * b.$1) * h,
          (wa * a.$2 + wb * b.$2) * h,
          (wa * a.$3 + wb * b.$3) * h,
        )));
      }

      // Draw-in, hold, then repeat, staggered per arc.
      final cycle = ((t + k * 0.9) % 7.0) / 7.0;
      final drawn = (cycle / 0.35).clamp(0.0, 1.0);
      final fade = cycle > 0.85 ? (1 - cycle) / 0.15 : 1.0;
      final last = (drawn * steps).floor();

      for (var i = 0; i < last; i++) {
        final p = pts[i], q = pts[i + 1];
        if (hidden(p) || hidden(q)) continue;
        final depth = ((p.$3 + 1) / 2).clamp(0.0, 1.0);
        canvas.drawLine(
          screen(p),
          screen(q),
          Paint()
            ..strokeWidth = 1.3
            ..strokeCap = StrokeCap.round
            ..color = _Palette.arc.withValues(alpha: (0.25 + 0.6 * depth) * fade),
        );
      }
      // A light pulse travelling along the finished arc.
      if (drawn >= 1) {
        final head = (((cycle - 0.35) / 0.5).clamp(0.0, 1.0) * steps).round();
        final p = pts[head];
        if (!hidden(p)) {
          final o = screen(p);
          canvas.drawCircle(
            o,
            4,
            Paint()
              ..color = _Palette.pulse.withValues(alpha: 0.35 * fade)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
          );
          canvas.drawCircle(o, 1.6, Paint()..color = _Palette.pulse.withValues(alpha: fade));
        }
      }
    }

    // Hubs: glowing dots that fade towards the edge and vanish behind the globe.
    for (final e in _hubs.entries) {
      final v = _apply(rot, _world[e.key]!);
      if (v.$3 <= 0.02) continue;
      final o = screen(v);
      final edge = ((v.$3 - 0.02) / 0.3).clamp(0.0, 1.0);
      final color = e.value.home ? _Palette.homeHub : _Palette.hub;
      final pulse = 0.5 + 0.5 * math.sin(t * 2.4 + o.dx * 0.05);
      canvas.drawCircle(
        o,
        (e.value.home ? 7 : 5) + 3 * pulse,
        Paint()
          ..color = color.withValues(alpha: 0.22 * edge)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(
        o,
        e.value.home ? 2.8 : 2.2,
        Paint()..color = color.withValues(alpha: edge),
      );
    }
  }

  @override
  bool shouldRepaint(_NetworkPainter old) => old.radius != radius;
}
