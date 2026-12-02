import 'dart:math' as math;
import 'package:flutter/material.dart';

/// TerraFlare mark, drawn from the Figma vector paths (no raster crop).
class TfLogo extends StatelessWidget {
  final double width;
  const TfLogo({super.key, this.width = 120});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width * 100 / 120,
    child: CustomPaint(painter: _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const w = 120.0;
    final k = size.width / w;
    canvas.scale(k, k);
    final ring = Path()..fillType = PathFillType.evenOdd
    ..moveTo(107.44,22.36)
    ..lineTo(106.27,23.03)
    ..cubicTo(109.62,28.82,107.75,37.37,101.08,46.85)
    ..cubicTo(94.48,56.24,83.46,66.09,69.56,74.12)
    ..lineTo(70.23,75.28)
    ..lineTo(70.9,76.44)
    ..cubicTo(85.07,68.26,96.41,58.17,103.28,48.4)
    ..cubicTo(110.08,38.73,112.78,28.92,108.6,21.68)
    ..lineTo(107.44,22.36)
    ..close()
    ..moveTo(70.23,75.28)
    ..lineTo(69.56,74.12)
    ..cubicTo(55.66,82.14,41.62,86.76,30.19,87.78)
    ..cubicTo(18.64,88.81,10.3,86.15,6.96,80.37)
    ..lineTo(5.8,81.04)
    ..lineTo(4.63,81.71)
    ..cubicTo(8.81,88.94,18.66,91.51,30.43,90.46)
    ..cubicTo(42.32,89.39,56.74,84.62,70.9,76.44)
    ..lineTo(70.23,75.28)
    ..close()
    ..moveTo(5.8,81.04)
    ..lineTo(6.96,80.37)
    ..cubicTo(3.62,74.58,5.48,66.02,12.15,56.54)
    ..cubicTo(18.75,47.16,29.77,37.3,43.67,29.28)
    ..lineTo(43.0,28.11)
    ..lineTo(42.33,26.95)
    ..cubicTo(28.17,35.13,16.82,45.23,9.96,55.0)
    ..cubicTo(3.16,64.67,0.46,74.47,4.63,81.71)
    ..lineTo(5.8,81.04)
    ..close()
    ..moveTo(43.0,28.11)
    ..lineTo(43.67,29.28)
    ..cubicTo(57.58,21.25,71.62,16.63,83.04,15.61)
    ..cubicTo(94.59,14.58,102.93,17.24,106.27,23.03)
    ..lineTo(107.44,22.36)
    ..lineTo(108.6,21.68)
    ..cubicTo(104.42,14.45,94.58,11.88,82.8,12.94)
    ..cubicTo(70.91,14.0,56.49,18.77,42.33,26.95)
    ..lineTo(43.0,28.11)
    ..close();
    canvas.drawPath(ring, Paint()..color = const Color(0xFFFFC4A0));
    final flame = Path()..fillType = PathFillType.evenOdd
    ..moveTo(61.6,0.68)
    ..cubicTo(64.67,17.51,56.23,27.36,53.55,45.01)
    ..cubicTo(62.37,42.96,66.97,33.93,69.27,26.54)
    ..cubicTo(76.18,38.85,86.15,50.34,86.15,65.53)
    ..cubicTo(86.15,81.94,73.11,93.02,56.62,93.02)
    ..cubicTo(40.12,93.02,27.08,81.94,27.08,65.53)
    ..cubicTo(27.08,53.21,36.29,45.01,42.43,33.93)
    ..cubicTo(46.26,25.72,53.93,14.23,61.6,0.68)
    ..close()
    ..moveTo(56.62,62.24)
    ..cubicTo(51.63,69.22,47.03,73.32,47.03,79.07)
    ..cubicTo(47.03,84.81,51.25,88.92,56.62,88.92)
    ..cubicTo(61.99,88.92,66.21,84.81,66.21,79.07)
    ..cubicTo(66.21,73.32,61.6,69.22,56.62,62.24)
    ..close();
    canvas.drawPath(
      flame,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7853E),Color(0xFFF7853E),Color(0xFFFF823B),Color(0xFFFF7C37),Color(0xFFFF7532),Color(0xFFFF6F2D),Color(0xFFFF6828),Color(0xFFFF6124),Color(0xFFF5571E)],
          stops: [0.0,0.125,0.25,0.375,0.5,0.625,0.75,0.875,1.0],
        ).createShader(const Rect.fromLTWH(27.08, 0.68, 59.07, 92.34)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Splash-only variant (design shared frame 1): the static mark plus ONE
/// white dot traveling the same orbit ellipse, one revolution per 4.7s.
/// The dot always draws beneath the flame so it never passes in front of it
/// (user review, Dec 2).
class TfOrbitLogo extends StatefulWidget {
  final double width;
  const TfOrbitLogo({super.key, this.width = 120});
  @override
  State<TfOrbitLogo> createState() => _TfOrbitLogoState();
}

class _TfOrbitLogoState extends State<TfOrbitLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4700))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.width * 100 / 120,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _OrbitDotsPainter(_c.value, back: true))),
        Positioned.fill(child: TfLogo(width: widget.width)),
      ]),
    ),
  );
}

class _OrbitDotsPainter extends CustomPainter {
  final double t;
  // back=true draws only while the dot is on the top arc (behind the flame);
  // back=false draws only on the bottom arc (in front of the flame).
  final bool back;
  _OrbitDotsPainter(this.t, {required this.back});
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 120;
    canvas.save();
    canvas.scale(k, k);
    // Same ellipse as the static ring in _LogoPainter: center (56.6, 51.7),
    // semi-axes 58 x 22, major axis tilted -30 degrees.
    const c = Offset(56.6, 51.7);
    const rot = -30 * math.pi / 180;
    // Prototype recording (6s): ONE small white dot starts at the left end of
    // the ellipse and travels it counterclockwise, one revolution per ~4.7s.
    // Front (visible) half is a in (0, pi) along the bottom arc; the back
    // half a in (pi, 2pi) crosses the top arc behind the flame.
    final a = math.pi - t * 2 * math.pi;
    // Always under the flame: the back layer draws the whole orbit now.
    if (back) {
      final ex = 58 * math.cos(a), ey = 22 * math.sin(a);
      final p = Offset(c.dx + ex * math.cos(rot) - ey * math.sin(rot), c.dy + ex * math.sin(rot) + ey * math.cos(rot));
      canvas.drawCircle(p, 2.8, Paint()..color = Colors.white);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrbitDotsPainter old) => old.t != t || old.back != back;
}
