import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/auth_screen.dart';
import 'earth_globe.dart';

// ---------------------------------------------------------------------------
// Illustration-only colours for the floating artwork (not UI tokens).
// ---------------------------------------------------------------------------
abstract final class _Art {
  static const glow = Color(0xFF7FB2FF);
  static const orbit = Color(0xFF9CC3FF);
  static const floatShadow = Color(0x2210163A);
  static const tiktok = Color(0xFF111111);
  static const youtube = Color(0xFFFF0033);
  // Soft avatar backgrounds for the creator bubbles.
  static const avatars = [
    [Color(0xFFFFD6E0), Color(0xFFFF9EB5)],
    [Color(0xFFD6E4FF), Color(0xFF8FB3FF)],
    [Color(0xFFFFE7C7), Color(0xFFFFB86B)],
    [Color(0xFFD9F7E8), Color(0xFF7FD8AE)],
  ];
}

enum _Social { instagram, tiktok, youtube }

/// Launch screen (SRDS "Launch / Role Selection"): the interactive 3D globe ringed by creators
/// and brands, then INFUZE, the tagline, Get Started and Sign In.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({super.key});

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen> with TickerProviderStateMixin {
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void dispose() {
    _float.dispose();
    _intro.dispose();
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
      backgroundColor: AppColors.surfaceContainerLowest,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Expanded(child: _hero()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
                  child: _bottom(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- globe with orbiting creators and brands ------------------------------

  Widget _hero() {
    return LayoutBuilder(
      builder: (context, c) {
        final stage = math.min(c.maxWidth, c.maxHeight);
        final center = Offset(stage / 2, stage / 2);
        final rx = stage * 0.44, ry = stage * 0.40;
        Offset at(double deg, [double scale = 1]) {
          final a = deg * math.pi / 180;
          return center + Offset(math.cos(a) * rx * scale, math.sin(a) * ry * scale);
        }

        // Sit the globe close to the text below; spare height goes above it.
        return Align(
          alignment: const Alignment(0, 0.5),
          child: SizedBox(
            width: stage,
            height: stage,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Soft blue light behind the globe.
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            _Art.glow.withValues(alpha: 0.30),
                            _Art.glow.withValues(alpha: 0.10),
                            _Art.glow.withValues(alpha: 0),
                          ],
                          stops: const [0.3, 0.6, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _OrbitPainter(center: center, rx: rx, ry: ry),
                    ),
                  ),
                ),
                // The draggable 3D globe.
                Positioned.fill(
                  child: FadeTransition(
                    opacity: CurvedAnimation(parent: _intro, curve: Curves.easeOut),
                    child: const EarthGlobe(radiusFactor: 0.30),
                  ),
                ),
                // Creators (with their platform) and brands around it.
                _floating(at(-128), 0.00, const _Avatar(0, Icons.face_3_rounded, _Social.instagram)),
                _floating(at(-58, 0.98), 0.30, const _Brand()),
                _floating(at(-32, 0.9), 0.55, const _ImpactCard(), size: const Size(100, 50)),
                _floating(at(197), 0.20, const _Avatar(1, Icons.face_rounded, _Social.tiktok)),
                _floating(at(160, 1.02), 0.70, const _Brand()),
                _floating(at(18, 1.02), 0.45, const _Avatar(2, Icons.face_6_rounded, _Social.instagram)),
                _floating(at(128), 0.85, const _Avatar(3, Icons.face_4_rounded, _Social.youtube)),
                _floating(at(62), 0.10, const _Brand()),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Centres [child] on [p] with a gentle bob; touches pass through to the globe.
  Widget _floating(Offset p, double phase, Widget child, {Size size = const Size(46, 46)}) {
    return Positioned(
      left: p.dx - size.width / 2,
      top: p.dy - size.height / 2,
      width: size.width,
      height: size.height,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _float,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, math.sin((_float.value + phase) * 2 * math.pi) * 4),
            child: child,
          ),
          child: child,
        ),
      ),
    );
  }

  // ---- text and actions -------------------------------------------------------

  Widget _bottom() {
    final muted = AppTextStyles.bodyMd.copyWith(color: AppColors.onSurfaceVariant);
    final legal = AppTextStyles.labelSm.copyWith(color: AppColors.outline);
    return FadeTransition(
      opacity: CurvedAnimation(parent: _intro, curve: Curves.easeOut),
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
            style: muted.copyWith(fontWeight: FontWeight.w500, letterSpacing: 3),
          ),
          const SizedBox(height: AppSpacing.md),
          const Center(
            child: StatusPill(
              label: 'AI Campaign Engine • Social Marketing Intelligence',
              dotColor: AppColors.secondary,
              borderColor: AppColors.surfaceContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          PrimaryButton(
            label: 'Get Started',
            trailingIcon: Icons.arrow_forward_rounded,
            onPressed: () => _openAuth(signIn: false),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Already have an account?', style: muted),
              TextButton(
                onPressed: () => _openAuth(signIn: true),
                child: Text(
                  'Sign In',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Text('Terms of Service', style: legal),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text('•', style: legal),
              ),
              Text('Privacy Policy', style: legal),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Floating pieces
// ---------------------------------------------------------------------------
const _shadow = [BoxShadow(color: _Art.floatShadow, blurRadius: 14, offset: Offset(0, 6))];

/// A creator bubble: soft avatar with the platform they post on.
class _Avatar extends StatelessWidget {
  const _Avatar(this.tone, this.face, this.social);
  final int tone;
  final IconData face;
  final _Social social;

  @override
  Widget build(BuildContext context) {
    final colors = _Art.avatars[tone % _Art.avatars.length];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surfaceContainerLowest,
            boxShadow: _shadow,
          ),
          padding: const EdgeInsets.all(3),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(face, size: 26, color: AppColors.surfaceContainerLowest),
          ),
        ),
        Positioned(right: -4, bottom: -4, child: _SocialBadge(social)),
      ],
    );
  }
}

class _SocialBadge extends StatelessWidget {
  const _SocialBadge(this.social);
  final _Social social;

  @override
  Widget build(BuildContext context) {
    final (icon, color, gradient) = switch (social) {
      _Social.instagram => (
        Icons.camera_alt_rounded,
        null,
        const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: AppColors.instagramGradient,
        ),
      ),
      _Social.tiktok => (Icons.music_note_rounded, _Art.tiktok, null),
      _Social.youtube => (Icons.play_arrow_rounded, _Art.youtube, null),
    };
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        gradient: gradient,
        border: Border.all(color: AppColors.surfaceContainerLowest, width: 2),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 11, color: AppColors.onPrimary),
    );
  }
}

/// A brand: frosted rounded square with a building.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest.withValues(alpha: 0.92),
          borderRadius: AppRadius.mdAll,
          border: Border.all(color: AppColors.surfaceContainer),
          boxShadow: _shadow,
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.apartment_rounded, size: 20, color: AppColors.secondary),
      ),
    );
  }
}

/// Small glass card: "Better Campaigns, Bigger Impact".
class _ImpactCard extends StatelessWidget {
  const _ImpactCard();

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.labelSm.copyWith(
      color: AppColors.onSurfaceVariant,
      height: 1.15,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest.withValues(alpha: 0.9),
        borderRadius: AppRadius.smAll,
        border: Border.all(color: AppColors.surfaceContainer),
        boxShadow: _shadow,
      ),
      child: Row(
        children: [
          const Icon(Icons.bar_chart_rounded, size: 18, color: AppColors.secondary),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Better Campaigns\nBigger Impact',
              maxLines: 2,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

/// Two thin dashed orbits around the globe (one tilted), as in the design.
class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.center, required this.rx, required this.ry});

  final Offset center;
  final double rx;
  final double ry;

  @override
  void paint(Canvas canvas, Size size) {
    final main = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = _Art.orbit.withValues(alpha: 0.7);
    _dashed(canvas, Rect.fromCenter(center: center, width: rx * 2, height: ry * 2), main);

    final tilted = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _Art.orbit.withValues(alpha: 0.5);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.42);
    _dashed(
      canvas,
      Rect.fromCenter(center: Offset.zero, width: rx * 2.1, height: ry * 0.85),
      tilted,
    );
    canvas.restore();
  }

  void _dashed(Canvas canvas, Rect rect, Paint paint) {
    final path = Path()..addOval(rect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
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
