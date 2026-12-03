import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_earth_globe/flutter_earth_globe.dart';
import 'package:flutter_earth_globe/flutter_earth_globe_controller.dart';
import 'package:flutter_earth_globe/globe_coordinates.dart';
import 'package:flutter_earth_globe/point.dart';
import 'package:flutter_earth_globe/point_connection.dart';
import 'package:flutter_earth_globe/point_connection_style.dart';
import 'package:flutter_earth_globe/sphere_style.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/auth_screen.dart';

// ---------------------------------------------------------------------------
// Illustration-only colours for the globe artwork (not UI tokens).
// Everything else on this screen comes from the app theme.
// ---------------------------------------------------------------------------
abstract final class _GlobePalette {
  static const atmosphere = Color(0xFF60A5FA);
  static const sphereShadow = Color(0x55172554);
  static const sheen = Color(0x33FFFFFF);
  static const sheenFade = Color(0x08FFFFFF);
  static const clear = Color(0x00000000);
  static const limb = Color(0x55020617);
  static const hubPoint = Color(0xFFFDE68A);
  static const arc = Color(0xCCA5B4FC);
  static const halo = Color(0xFF4F46E5);
  static const haloOuter = Color(0xFF818CF8);
  static const orbit = Color(0xFF93C5FD);
  static const orbitTilted = Color(0xFFA5B4FC);
  static const floatShadow = Color(0x2210163A);
  // Social platform badge colours.
  static const instagram = Color(0xFFDB2777);
  static const tiktok = Color(0xFF0F172A);
  static const youtube = Color(0xFFE11D48);
  static const bolt = Color(0xFFF59E0B);
}

// Major creator hubs, joined by arcs to suggest a live collaboration network.
const _hubs = <String, GlobeCoordinates>{
  'nyc': GlobeCoordinates(40.71, -74.00),
  'lon': GlobeCoordinates(51.50, -0.12),
  'dxb': GlobeCoordinates(25.20, 55.27),
  'khi': GlobeCoordinates(24.86, 67.00),
  'sgp': GlobeCoordinates(1.35, 103.82),
  'tyo': GlobeCoordinates(35.68, 139.69),
  'sao': GlobeCoordinates(-23.55, -46.63),
  'la': GlobeCoordinates(34.05, -118.24),
  'syd': GlobeCoordinates(-33.87, 151.21),
};

const _links = [
  ['nyc', 'lon'],
  ['lon', 'dxb'],
  ['dxb', 'khi'],
  ['khi', 'sgp'],
  ['sgp', 'tyo'],
  ['la', 'nyc'],
  ['nyc', 'sao'],
  ['sgp', 'syd'],
  ['lon', 'khi'],
];

// ---------------------------------------------------------------------------
// Launch screen: realistic 3D globe + Get Started / Sign In
// ---------------------------------------------------------------------------
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({super.key});

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen>
    with SingleTickerProviderStateMixin {
  late final FlutterEarthGlobeController _globe;
  late final AnimationController _float;

  @override
  void initState() {
    super.initState();
    _globe = FlutterEarthGlobeController(
      surface: const AssetImage('assets/images/earth_day.jpg'),
      rotationSpeed: 0.05,
      isRotating: true,
      isZoomEnabled: false, // keep layout stable; drag still rotates
      // Thin, bright atmosphere rim like a real orbital photo.
      showAtmosphere: true,
      atmosphereColor: _GlobePalette.atmosphere,
      atmosphereOpacity: 0.75,
      atmosphereThickness: 0.035,
      atmosphereBlur: 18,
      // Strong directional light from the top-left -> visible shading/depth.
      surfaceLightingEnabled: true,
      lightAngle: -40,
      lightIntensity: 1.0,
      ambientLight: 0.38,
      sphereStyle: const SphereStyle(
        shadowColor: _GlobePalette.sphereShadow,
        shadowBlurSigma: 26,
        showShadow: true,
        showGradientOverlay: true,
        // Specular sheen on the lit side + darkened limb on the far edge.
        gradientOverlay: RadialGradient(
          center: Alignment(-0.45, -0.5),
          radius: 1.15,
          colors: [
            _GlobePalette.sheen,
            _GlobePalette.sheenFade,
            _GlobePalette.clear,
            _GlobePalette.limb,
          ],
          stops: [0.0, 0.3, 0.62, 1.0],
        ),
      ),
    );

    _globe.onLoaded = _addNetwork;

    _float = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  void _addNetwork() {
    _hubs.forEach((id, c) {
      _globe.addPoint(
        Point(
          id: id,
          coordinates: c,
          style: const PointStyle(color: _GlobePalette.hubPoint, size: 4),
        ),
      );
    });
    for (final l in _links) {
      _globe.addPointConnection(
        PointConnection(
          id: '${l[0]}-${l[1]}',
          start: _hubs[l[0]]!,
          end: _hubs[l[1]]!,
          curveScale: 1.2,
          isMoving: true,
          style: const PointConnectionStyle(
            type: PointConnectionType.dashed,
            color: _GlobePalette.arc,
            lineWidth: 1.4,
            dashSize: 5,
            spacing: 6,
          ),
        ),
        animateDraw: true,
        animateDrawDuration: const Duration(milliseconds: 1600),
      );
    }
  }

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  void _openAuth({required bool signIn}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AuthScreen(startOnSignIn: signIn)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surfaceContainerLow,
              AppColors.surface,
              AppColors.surfaceContainerLowest,
            ],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.margin,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    Expanded(child: _globeArea()),
                    _bottomSection(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- globe ---------------------------------------------------------------

  Widget _globeArea() {
    return LayoutBuilder(
      builder: (context, c) {
        // A square stage, centred, that everything is positioned against.
        final stage = math.min(c.maxWidth, c.maxHeight);
        final radius = stage * 0.30;
        final center = Offset(stage / 2, stage / 2);
        // Orbit used for badge placement (ellipse around the globe).
        final orbitRx = radius * 1.42;
        final orbitRy = radius * 1.30;

        Offset onOrbit(double deg) {
          final a = deg * math.pi / 180;
          return center + Offset(math.cos(a) * orbitRx, math.sin(a) * orbitRy);
        }

        return Center(
          child: SizedBox(
            width: stage,
            height: stage,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Soft halo behind the globe.
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          radius: 0.5,
                          colors: [
                            _GlobePalette.halo.withValues(alpha: 0.18),
                            _GlobePalette.haloOuter.withValues(alpha: 0.08),
                            Colors.transparent,
                          ],
                          stops: const [0.35, 0.6, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                // Orbit rings.
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _OrbitPainter(
                        center: center,
                        rx: orbitRx,
                        ry: orbitRy,
                      ),
                    ),
                  ),
                ),
                // Contact shadow under the globe for depth.
                Positioned(
                  left: center.dx - radius * 0.8,
                  top: center.dy + radius * 1.08,
                  width: radius * 1.6,
                  height: radius * 0.22,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.all(
                          Radius.elliptical(radius, radius * 0.12),
                        ),
                        gradient: RadialGradient(
                          colors: [
                            AppColors.primaryContainer.withValues(alpha: 0.22),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // The 3D globe, exactly centred in the stage.
                Positioned.fill(
                  child: FlutterEarthGlobe(
                    controller: _globe,
                    radius: radius,
                    alignment: Alignment.center,
                  ),
                ),
                // Floating badges, all placed on the same orbit.
                _badgeAt(
                  onOrbit(-140),
                  0.00,
                  Icons.camera_alt_rounded,
                  _GlobePalette.instagram,
                ),
                _badgeAt(
                  onOrbit(180),
                  0.25,
                  Icons.business_rounded,
                  AppColors.secondary,
                ),
                _badgeAt(
                  onOrbit(-10),
                  0.50,
                  Icons.music_note_rounded,
                  _GlobePalette.tiktok,
                ),
                _badgeAt(
                  onOrbit(130),
                  0.75,
                  Icons.play_arrow_rounded,
                  _GlobePalette.youtube,
                ),
                _badgeAt(
                  onOrbit(55),
                  0.60,
                  Icons.bolt_rounded,
                  _GlobePalette.bolt,
                ),
                _statAt(onOrbit(-55), 0.40),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Positions [child] so its centre sits at [p], with a gentle bob.
  Widget _floatAt(Offset p, double phase, Size size, Widget child) {
    return Positioned(
      left: p.dx - size.width / 2,
      top: p.dy - size.height / 2,
      width: size.width,
      height: size.height,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _float,
          builder: (context, child) {
            final dy = math.sin((_float.value + phase) * 2 * math.pi) * 4;
            return Transform.translate(offset: Offset(0, dy), child: child);
          },
          child: child,
        ),
      ),
    );
  }

  Widget _badgeAt(Offset p, double phase, IconData icon, Color color) {
    return _floatAt(
      p,
      phase,
      const Size(42, 42),
      Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: _GlobePalette.floatShadow,
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
          border: Border.all(color: color.withValues(alpha: 0.22), width: 1.5),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }

  Widget _statAt(Offset p, double phase) {
    return _floatAt(
      p,
      phase,
      const Size(112, 34),
      Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.pillAll,
          border: Border.all(color: AppColors.surfaceContainer),
          boxShadow: const [
            BoxShadow(
              color: _GlobePalette.floatShadow,
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.trending_up_rounded,
              size: 16,
              color: AppColors.secondary,
            ),
            const SizedBox(width: 6),
            Text(
              'ROAS 4.8x',
              style: AppTextStyles.labelMd.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- bottom section ------------------------------------------------------

  Widget _bottomSection() {
    final muted = AppTextStyles.bodyMd.copyWith(
      color: AppColors.onSurfaceVariant,
    );
    final legal = AppTextStyles.labelSm.copyWith(color: AppColors.outline);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 24),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.marginMobile),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'INFUZE',
              textAlign: TextAlign.center,
              style: AppTextStyles.displayHero.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'collaborate and grow',
              textAlign: TextAlign.center,
              style: muted.copyWith(
                fontWeight: FontWeight.w500,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: AppSpacing.marginMobile),
            const Center(
              child: StatusPill(
                label: 'AI Campaign Engine • Social Marketing Intelligence',
                dotColor: AppColors.secondary,
                borderColor: AppColors.surfaceContainer,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _features(),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Get Started',
              trailingIcon: Icons.arrow_forward_rounded,
              onPressed: () => _openAuth(signIn: false),
            ),
            const SizedBox(height: AppSpacing.marginMobile),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Already have an account? ', style: muted),
                InkWell(
                  borderRadius: AppRadius.smAll,
                  onTap: () => _openAuth(signIn: true),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: Text(
                      'Sign In',
                      style: AppTextStyles.bodyMd.copyWith(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Terms of Service', style: legal),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('•', style: legal),
                ),
                Text('Privacy Policy', style: legal),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _features() {
    const items = [
      (Icons.auto_awesome_rounded, 'Predictive Creator Matching'),
      (Icons.hub_rounded, 'Multi-Creator Optimization'),
      (Icons.verified_rounded, 'Post-Campaign Verification'),
    ];
    // Centred block, left-aligned rows: icons line up in one column.
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, label) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: AppColors.secondary),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: AppTextStyles.bodyMd.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Two dashed elliptical orbits around the globe (one tilted).
// ---------------------------------------------------------------------------
class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.center, required this.rx, required this.ry});

  final Offset center;
  final double rx;
  final double ry;

  @override
  void paint(Canvas canvas, Size size) {
    final main = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _GlobePalette.orbit.withValues(alpha: 0.7);
    _dashedOval(
      canvas,
      Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
      main,
    );

    final tilted = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _GlobePalette.orbitTilted.withValues(alpha: 0.55);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.45);
    _dashedOval(
      canvas,
      Rect.fromCenter(center: Offset.zero, width: rx * 2.15, height: ry * 0.9),
      tilted,
    );
    canvas.restore();
  }

  void _dashedOval(Canvas canvas, Rect rect, Paint paint) {
    final path = Path()..addOval(rect);
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.center != center || old.rx != rx || old.ry != ry;
}
