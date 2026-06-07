// lib/widgets/logo_42.dart
//
// Draws the stylized 42 logo using CustomPainter.

import 'package:flutter/material.dart';

class Logo42 extends StatelessWidget {
  final double size;
  final Color? color;

  const Logo42({super.key, this.size = 100, this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _Logo42Painter(
        color: color ?? Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _Logo42Painter extends CustomPainter {
  final Color color;

  const _Logo42Painter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Scale factor: design on a 100x100 grid, then scale to `s`
    final f = s / 100;

    // ── "4" — left glyph ───────────────────────────────────────────────
    // The 42 logo "4" is made of three polygons forming the angular shape.

    // Vertical stroke of the 4
    final fourVert = Path()
      ..moveTo(28 * f, 8 * f)
      ..lineTo(42 * f, 8 * f)
      ..lineTo(42 * f, 92 * f)
      ..lineTo(28 * f, 92 * f)
      ..close();
    canvas.drawPath(fourVert, paint);

    // Horizontal bar of the 4
    final fourBar = Path()
      ..moveTo(2 * f, 50 * f)
      ..lineTo(16 * f, 36 * f)
      ..lineTo(54 * f, 36 * f)
      ..lineTo(54 * f, 50 * f)
      ..close();
    canvas.drawPath(fourBar, paint);

    // Diagonal stroke of the 4 (top-left to meet the bar)
    final fourDiag = Path()
      ..moveTo(2 * f, 50 * f)
      ..lineTo(16 * f, 36 * f)
      ..lineTo(16 * f, 8 * f)
      ..lineTo(2 * f, 22 * f)
      ..close();
    canvas.drawPath(fourDiag, paint);

    // ── "2" — right glyph ──────────────────────────────────────────────
    // Stylized angular "2"

    // Top horizontal
    final twoTop = Path()
      ..moveTo(54 * f, 8 * f)
      ..lineTo(96 * f, 8 * f)
      ..lineTo(96 * f, 22 * f)
      ..lineTo(54 * f, 22 * f)
      ..close();
    canvas.drawPath(twoTop, paint);

    // Right vertical (top half)
    final twoRightVert = Path()
      ..moveTo(82 * f, 8 * f)
      ..lineTo(96 * f, 8 * f)
      ..lineTo(96 * f, 54 * f)
      ..lineTo(82 * f, 54 * f)
      ..close();
    canvas.drawPath(twoRightVert, paint);

    // Middle horizontal + diagonal
    final twoMid = Path()
      ..moveTo(54 * f, 40 * f)
      ..lineTo(96 * f, 40 * f)
      ..lineTo(96 * f, 54 * f)
      ..lineTo(68 * f, 54 * f)
      ..lineTo(54 * f, 68 * f)
      ..lineTo(54 * f, 54 * f)
      ..close();
    canvas.drawPath(twoMid, paint);

    // Left vertical (bottom half) with diagonal top
    final twoLeftVert = Path()
      ..moveTo(54 * f, 54 * f)
      ..lineTo(68 * f, 54 * f)
      ..lineTo(54 * f, 68 * f)
      ..close();
    canvas.drawPath(twoLeftVert, paint);

    final twoLeftBar = Path()
      ..moveTo(54 * f, 68 * f)
      ..lineTo(68 * f, 68 * f)
      ..lineTo(68 * f, 92 * f)
      ..lineTo(54 * f, 92 * f)
      ..close();
    canvas.drawPath(twoLeftBar, paint);

    // Bottom horizontal
    final twoBottom = Path()
      ..moveTo(54 * f, 78 * f)
      ..lineTo(96 * f, 78 * f)
      ..lineTo(96 * f, 92 * f)
      ..lineTo(54 * f, 92 * f)
      ..close();
    canvas.drawPath(twoBottom, paint);
  }

  @override
  bool shouldRepaint(_Logo42Painter old) => old.color != color;
}
