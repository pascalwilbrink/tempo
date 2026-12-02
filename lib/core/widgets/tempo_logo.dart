import 'package:flutter/material.dart';

import '../theme/tempo_palette.dart';

/// Brand colors from the logo.
const tempoLogoBlue = Color(0xFF0057F7);
const tempoLogoNavy = Color(0xFF061C42);

/// The logo's mark: a ring with speed lines and a check. Drawn as vector
/// shapes so it is sharp at any size and follows the theme (the blue gets
/// lighter and the navy check turns light in the dark theme).
class TempoMark extends StatelessWidget {
  const TempoMark({super.key, this.size = 36, this.blue, this.check});

  /// Height; the mark is [aspectRatio] times as wide.
  final double size;

  /// Override the colors (e.g. for icons); default to the themed brand ones.
  final Color? blue;
  final Color? check;

  /// Width / height of the mark.
  static const aspectRatio = _TempoMarkPainter.width / _TempoMarkPainter.height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * aspectRatio,
    height: size,
    child: CustomPaint(
      painter: _TempoMarkPainter(
        blue: blue ?? themed(tempoLogoBlue),
        check: check ?? themed(tempoLogoNavy),
      ),
    ),
  );
}

/// The mark followed by the "Tempo" wordmark.
class TempoLogo extends StatelessWidget {
  const TempoLogo({super.key, this.size = 32});

  /// Height of the mark; the wordmark scales with it.
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      TempoMark(size: size),
      SizedBox(width: size * 0.3),
      Text(
        'Tempo',
        style: TextStyle(
          fontSize: size * 0.78,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: -size * 0.02,
          color: themed(tempoLogoNavy),
        ),
      ),
    ],
  );
}

/// Geometry traced from the logo artwork (in its pixel space, cropped to
/// the mark: [width] × [height]).
class _TempoMarkPainter extends CustomPainter {
  const _TempoMarkPainter({required this.blue, required this.check});

  static const double width = 410;
  static const double height = 320;
  static const _left = 85.0;
  static const _top = 300.0;

  final Color blue;
  final Color check;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / width, size.height / height);
    canvas.translate(-_left, -_top);

    // The ring, open on the left where the speed lines come out: its ends
    // are cut horizontally.
    const center = Offset(334, 460.5);
    final ring = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: center, radius: 155)),
      Path()..addOval(Rect.fromCircle(center: center, radius: 119)),
    );
    final opening = Path()..addRect(const Rect.fromLTRB(0, 362, 334, 544));
    canvas.drawPath(
      Path.combine(PathOperation.difference, ring, opening),
      Paint()..color = blue,
    );

    // Speed lines.
    final lines = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 28
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(const Offset(155, 408), const Offset(239, 408), lines)
      ..drawLine(const Offset(103, 462), const Offset(213, 462), lines)
      ..drawLine(const Offset(150, 507), const Offset(220, 507), lines);

    // The check.
    canvas.drawPath(
      Path()
        ..moveTo(290, 455)
        ..lineTo(327, 491)
        ..lineTo(402, 416),
      Paint()
        ..color = check
        ..style = PaintingStyle.stroke
        ..strokeWidth = 31
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TempoMarkPainter old) =>
      old.blue != blue || old.check != check;
}
