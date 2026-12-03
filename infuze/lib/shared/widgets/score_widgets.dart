import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Colour for a 0-100 score.
Color scoreColor(double score) {
  if (score >= 75) return AppColors.secondary;
  if (score >= 55) return AppColors.secondaryContainer;
  if (score >= 40) return AppColors.warningDot;
  return AppColors.error;
}

/// Round progress ring with the score in the middle ("93%").
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.score,
    this.size = 56,
    this.suffix = '%',
  });

  final double score;
  final double size;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(score / 100, scoreColor(score)),
        child: Center(
          child: Text(
            '${score.round()}$suffix',
            style: AppTextStyles.labelMd.copyWith(
              fontSize: size * 0.24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.09;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final track = Paint()
      ..color = AppColors.surfaceContainer
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arc, 0, 2 * math.pi, false, track);
    canvas.drawArc(
      arc,
      -math.pi / 2,
      2 * math.pi * value.clamp(0, 1),
      false,
      fill,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

/// Thin rounded progress bar (0-100).
class ScoreBar extends StatelessWidget {
  const ScoreBar({super.key, required this.score, this.height = 6});

  final double score;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: AppRadius.pillAll,
      child: LinearProgressIndicator(
        value: (score / 100).clamp(0, 1),
        minHeight: height,
        backgroundColor: AppColors.surfaceContainerLow,
        valueColor: AlwaysStoppedAnimation(scoreColor(score)),
      ),
    );
  }
}

/// Minimal line chart for a series (follower growth). Labels are drawn under it.
class MiniLineChart extends StatelessWidget {
  const MiniLineChart({
    super.key,
    required this.values,
    this.labels = const [],
    this.height = 120,
  });

  final List<double> values;
  final List<String> labels;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(painter: _LinePainter(values)),
        ),
        if (labels.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in labels)
                Text(
                  l,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    const pad = 6.0;
    Offset at(int i) => Offset(
      i / (values.length - 1) * size.width,
      pad + (1 - (values[i] - lo) / span) * (size.height - 2 * pad),
    );

    final grid = Paint()
      ..color = AppColors.surfaceContainer
      ..strokeWidth = 1;
    for (var k = 0; k <= 3; k++) {
      final y = pad + k * (size.height - 2 * pad) / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.secondaryContainer.withValues(alpha: 0.25),
            AppColors.secondaryContainer.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.secondaryContainer
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      at(values.length - 1),
      4,
      Paint()..color = AppColors.secondary,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values;
}
