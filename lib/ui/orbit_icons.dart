import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

enum OrbitGlyph { explore, planet, gravity, create, learn, journey }

/// Hand-drawn line icons for the home sections; they share stroke weight and gradient.
class OrbitIcon extends StatelessWidget {
  const OrbitIcon(this.glyph, {super.key, this.size = 40, this.t = 0});
  final OrbitGlyph glyph;
  final double size;

  /// 0..1 animation phase (moving dots).
  final double t;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, t));
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.g, this.t);
  final OrbitGlyph g;
  final double t;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.04
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(colors: [OC.ion, OC.violet]).createShader(Offset.zero & s);
    final fill = Paint()..shader = const RadialGradient(colors: [Colors.white, OC.ion], center: Alignment(-0.3, -0.3)).createShader(Offset.zero & s);
    final sun = Paint()..shader = const RadialGradient(colors: [Color(0xFFFFF1C9), OC.solar, Color(0xFFFF8A3D)]).createShader(Rect.fromCircle(center: c, radius: r * 0.3));
    Offset onEllipse(double a, double rx, double ry) => c + Offset(math.cos(a) * rx, math.sin(a) * ry);
    final a = t * math.pi * 2;

    switch (g) {
      case OrbitGlyph.explore:
        canvas.drawCircle(c, r * 0.16, sun);
        for (final k in [0.45, 0.72, 0.95]) {
          canvas.drawOval(Rect.fromCenter(center: c, width: r * 2 * k, height: r * 0.9 * k), stroke..strokeWidth = s.width * 0.03);
        }
        canvas.drawCircle(onEllipse(a, r * 0.72, r * 0.324), r * 0.08, fill);
        canvas.drawCircle(onEllipse(a * 0.6 + 2, r * 0.95, r * 0.43), r * 0.11, fill);
      case OrbitGlyph.planet:
        canvas.drawCircle(c, r * 0.48, stroke..strokeWidth = s.width * 0.04);
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(-0.38);
        canvas.drawArc(Rect.fromCenter(center: Offset.zero, width: r * 1.9, height: r * 0.55), -0.15, math.pi + 0.3, false, stroke);
        canvas.restore();
        canvas.drawCircle(c + Offset(-r * 0.15, -r * 0.18), r * 0.08, fill);
      case OrbitGlyph.gravity:
        canvas.drawCircle(c, r * 0.18, sun);
        final p = Path()..moveTo(s.width * 0.05, s.height * 0.8);
        p.cubicTo(s.width * 0.35, s.height * 0.75, s.width * 0.25, s.height * 0.22, s.width * 0.52, s.height * 0.28);
        p.cubicTo(s.width * 0.8, s.height * 0.33, s.width * 0.7, s.height * 0.7, s.width * 0.95, s.height * 0.62);
        canvas.drawPath(p, stroke..strokeWidth = s.width * 0.035);
        final m = p.computeMetrics().first;
        final tan = m.getTangentForOffset(m.length * t);
        if (tan != null) canvas.drawCircle(tan.position, r * 0.09, fill);
      case OrbitGlyph.create:
        canvas.drawCircle(c, r * 0.8, stroke..strokeWidth = s.width * 0.03);
        canvas.drawCircle(onEllipse(a - math.pi / 2, r * 0.8, r * 0.8), r * 0.1, fill);
        final plus = Paint()
          ..color = OC.solar
          ..strokeWidth = s.width * 0.06
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(c + Offset(-r * 0.3, 0), c + Offset(r * 0.3, 0), plus);
        canvas.drawLine(c + Offset(0, -r * 0.3), c + Offset(0, r * 0.3), plus);
      case OrbitGlyph.learn:
        for (var i = 0; i < 3; i++) {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(i * math.pi / 3 + a * 0.15);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * 1.8, height: r * 0.62), stroke..strokeWidth = s.width * 0.03);
          canvas.restore();
        }
        canvas.drawCircle(c, r * 0.14, sun);
      case OrbitGlyph.journey:
        final tail = Paint()
          ..shader = LinearGradient(colors: [OC.ion.withValues(alpha: 0), OC.ion]).createShader(Rect.fromPoints(Offset(0, s.height), c))
          ..strokeWidth = s.width * 0.05
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(s.width * 0.08, s.height * 0.92), c + Offset(r * 0.18, -r * 0.18), tail);
        canvas.drawLine(Offset(s.width * 0.02, s.height * 0.7), c + Offset(r * 0.05, -r * 0.05), tail..strokeWidth = s.width * 0.03);
        canvas.drawLine(Offset(s.width * 0.3, s.height * 0.98), c + Offset(r * 0.15, 0), tail..strokeWidth = s.width * 0.03);
        canvas.drawCircle(c + Offset(r * 0.32, -r * 0.32), r * 0.2, fill);
        for (final st in [const Offset(0.82, 0.78), const Offset(0.15, 0.2), const Offset(0.62, 0.1)]) {
          canvas.drawCircle(Offset(st.dx * s.width, st.dy * s.height), r * (0.04 + 0.03 * math.sin(a * 2 + st.dx * 9).abs()), Paint()..color = Colors.white70);
        }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter o) => o.g != g || o.t != t;
}
