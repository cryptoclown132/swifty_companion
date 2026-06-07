// lib/widgets/skill_radar_chart.dart
//
// Radar (spider) chart for a user's 42 skills.
// • Shows ALL skills for the student's cursus, including ones with level 0.
// • Each spoke tip is tappable (mobile) and hoverable (desktop/web):
//   activating a spoke reveals a tooltip with the exact score.
// • Two-finger pinch zooms the chart (1× – 5×), centered on the chart center.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/user.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const _kPadding   = 16.0;
const _kLabelGap  = 20.0;
const _kLabelFont = 9.5;
const _kTapRadius = 36.0; // screen-pixel hit radius around a spoke tip
const _kMinScale  = 1.0;
const _kMaxScale  = 5.0;
const _kFont      = 'Courier New'; // monospace, radar-board aesthetic

// ── Shared geometry (used by state for hit-testing AND by painter for drawing)

double _chartRadius(Size size) =>
    math.min(size.width, size.height) / 2 - _kLabelGap - _kLabelFont * 2.2;

Offset _center(Size size) => Offset(size.width / 2, size.height / 2);

double _spokeAngle(int i, int n) =>
    -math.pi / 2 + 2 * math.pi * i / n;

Offset _spokeTip(int i, int n, Size size) {
  final r = _chartRadius(size);
  final c = _center(size);
  final a = _spokeAngle(i, n);
  return Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
}

Offset _dataVertex(int i, int n, Size size, double levelFraction) {
  final r = _chartRadius(size) * levelFraction.clamp(0.0, 1.0);
  final c = _center(size);
  final a = _spokeAngle(i, n);
  return Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
}

// ── Public widget ─────────────────────────────────────────────────────────────

class SkillRadarChart extends StatefulWidget {
  final List<Skill> skills;
  const SkillRadarChart({super.key, required this.skills});

  @override
  State<SkillRadarChart> createState() => _SkillRadarChartState();
}

class _SkillRadarChartState extends State<SkillRadarChart> {
  int? _tappedIndex;
  int? _hoveredIndex;

  // Zoom
  double _scale      = 1.0;
  double _startScale = 1.0;

  int? get _activeIndex => _hoveredIndex ?? _tappedIndex;

  // ── Coordinate helpers ────────────────────────────────────────────────────

  /// Converts a widget-space position (tap / hover) to chart-space by
  /// inverting the center-anchored scale transform the painter applies.
  Offset _toChartSpace(Offset pos, Size size) {
    final c = _center(size);
    return (pos - c) / _scale + c;
  }

  int? _nearestSpoke(Offset chartPos, Size size) {
    final n = widget.skills.length;
    // Keep hit radius constant in screen pixels → divide by scale in chart space.
    final threshold = _kTapRadius / _scale;
    int? best;
    double bestDist = threshold;
    for (int i = 0; i < n; i++) {
      final d = (_spokeTip(i, n, size) - chartPos).distance;
      if (d < bestDist) { bestDist = d; best = i; }
    }
    return best;
  }

  // ── Gesture callbacks ─────────────────────────────────────────────────────

  void _onScaleStart(ScaleStartDetails d) => _startScale = _scale;

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount < 2) return; // single-finger → do not interfere with tap
    setState(() {
      _scale = (_startScale * d.scale).clamp(_kMinScale, _kMaxScale);
    });
  }

  void _onTap(Offset pos, Size size) {
    final hit = _nearestSpoke(_toChartSpace(pos, size), size);
    setState(() => _tappedIndex = (hit == _tappedIndex) ? null : hit);
  }

  void _onHover(Offset pos, Size size) {
    final hit = _nearestSpoke(_toChartSpace(pos, size), size);
    if (hit != _hoveredIndex) setState(() => _hoveredIndex = hit);
  }

  void _onExit() {
    if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.skills.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        // ── Chart ──────────────────────────────────────────────────────────
        AspectRatio(
          aspectRatio: 1,
          child: Padding(
            padding: const EdgeInsets.all(_kPadding),
            child: LayoutBuilder(builder: (_, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              return GestureDetector(
                onTapUp:      (d) => _onTap(d.localPosition, size),
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                child: MouseRegion(
                  cursor:  SystemMouseCursors.click,
                  onHover: (e) => _onHover(e.localPosition, size),
                  onExit:  (_) => _onExit(),
                  child: CustomPaint(
                    size: size,
                    painter: _RadarPainter(
                      skills:       widget.skills,
                      activeIndex:  _activeIndex,
                      scale:        _scale,
                      fillColor:    theme.colorScheme.primary,
                      gridColor:    theme.colorScheme.outlineVariant,
                      labelColor:   theme.colorScheme.onSurface,
                      mutedColor:   theme.colorScheme.onSurfaceVariant,
                      surfaceColor: theme.colorScheme.surface,
                      isDark:       theme.brightness == Brightness.dark,
                    ),
                  ),
                ),
              );
            }),
          ),
        ),

        // ── Legend ─────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Expanded(child: Text('Skill',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurfaceVariant,
                      ))),
                  SizedBox(width: 60, child: Text('Level',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurfaceVariant,
                      ))),
                  SizedBox(width: 48, child: Text('%',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurfaceVariant,
                      ))),
                ]),
              ),
              const Divider(height: 1),
              ...List.generate(widget.skills.length, (i) => _LegendRow(
                skill:       widget.skills[i],
                highlighted: i == _activeIndex,
                accentColor: theme.colorScheme.primary,
                mutedColor:  theme.colorScheme.onSurfaceVariant,
                textTheme:   theme.textTheme,
              )),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Legend row ────────────────────────────────────────────────────────────────

class _LegendRow extends StatelessWidget {
  final Skill skill;
  final bool  highlighted;
  final Color accentColor;
  final Color mutedColor;
  final TextTheme textTheme;

  const _LegendRow({
    required this.skill,
    required this.highlighted,
    required this.accentColor,
    required this.mutedColor,
    required this.textTheme,
  });

  @override
  Widget build(BuildContext context) {
    final notEarned = skill.level == 0;
    final nameColor = highlighted ? accentColor
                    : notEarned  ? mutedColor
                    : null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      color:   highlighted ? accentColor.withValues(alpha: 0.08) : Colors.transparent,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: Row(children: [
        Container(
          width: 8, height: 8,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: notEarned
                ? mutedColor.withValues(alpha: 0.35)
                : accentColor,
            shape: BoxShape.circle,
          ),
        ),
        Expanded(child: Text(skill.name,
            style: textTheme.bodySmall?.copyWith(color: nameColor),
            overflow: TextOverflow.ellipsis)),
        SizedBox(width: 60, child: Text(
            notEarned ? '—' : skill.level.toStringAsFixed(2),
            textAlign: TextAlign.right,
            style: textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: notEarned ? mutedColor : accentColor,
            ))),
        SizedBox(width: 48, child: Text(
            notEarned ? '—' : '${skill.percentage.toStringAsFixed(0)}%',
            textAlign: TextAlign.right,
            style: textTheme.bodySmall?.copyWith(color: mutedColor))),
      ]),
    );
  }
}

// ── CustomPainter ─────────────────────────────────────────────────────────────

class _RadarPainter extends CustomPainter {
  final List<Skill> skills;
  final int?  activeIndex;
  final double scale;
  final Color fillColor;
  final Color gridColor;
  final Color labelColor;
  final Color mutedColor;
  final Color surfaceColor;
  final bool  isDark;

  static const _gridRings = 4;
  static const _dotRadius = 4.0;

  const _RadarPainter({
    required this.skills,
    required this.activeIndex,
    required this.scale,
    required this.fillColor,
    required this.gridColor,
    required this.labelColor,
    required this.mutedColor,
    required this.surfaceColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = skills.length;
    if (n < 1) return;

    final maxLevel  = skills.map((s) => s.level).reduce(math.max);
    final levelCeil = math.max(maxLevel.ceil().toDouble(), 1.0);
    final c         = _center(size);

    // ── Apply zoom transform (everything below is in scaled chart-space) ──
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);

    _drawGrid(canvas, size, n, levelCeil);
    _drawDataPolygon(canvas, size, n, levelCeil);
    _drawDots(canvas, size, n, levelCeil);
    _drawLabels(canvas, size, n);
    if (activeIndex != null) {
      _drawTooltip(canvas, size, activeIndex!, n, levelCeil);
    }

    canvas.restore();

    // ── Zoom badge drawn in screen-space (not affected by the transform) ──
    if (scale > 1.01) {
      _drawZoomBadge(canvas, size);
    }
  }

  // ── Grid ─────────────────────────────────────────────────────────────────

  void _drawGrid(Canvas canvas, Size size, int n, double levelCeil) {
    final c = _center(size);
    final r = _chartRadius(size);

    final ringPaint = Paint()
      ..color       = gridColor
      ..style       = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    final spokePaint = Paint()
      ..color       = gridColor.withValues(alpha: 0.5)
      ..strokeWidth = 0.7;

    for (int ring = 1; ring <= _gridRings; ring++) {
      final ringR = r * ring / _gridRings;
      final path  = Path();
      for (int i = 0; i < n; i++) {
        final a  = _spokeAngle(i, n);
        final pt = Offset(c.dx + ringR * math.cos(a), c.dy + ringR * math.sin(a));
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, ringPaint);

      final labelVal = levelCeil * ring / _gridRings;
      _paintText(canvas, labelVal.toStringAsFixed(1),
          Offset(c.dx + 3, c.dy - ringR - 10),
          fontSize: 7.5, color: mutedColor);
    }

    for (int i = 0; i < n; i++) {
      canvas.drawLine(c, _spokeTip(i, n, size), spokePaint);
    }
  }

  // ── Data polygon ─────────────────────────────────────────────────────────

  void _drawDataPolygon(Canvas canvas, Size size, int n, double levelCeil) {
    final path = Path();
    for (int i = 0; i < n; i++) {
      final pt = _dataVertex(i, n, size, skills[i].level / levelCeil);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();

    canvas.drawPath(path, Paint()
      ..color = fillColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill);
    canvas.drawPath(path, Paint()
      ..color       = fillColor
      ..style       = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin  = StrokeJoin.round);
  }

  // ── Dots ─────────────────────────────────────────────────────────────────

  void _drawDots(Canvas canvas, Size size, int n, double levelCeil) {
    for (int i = 0; i < n; i++) {
      final isActive  = i == activeIndex;
      final notEarned = skills[i].level == 0;

      if (notEarned) {
        final tip = _spokeTip(i, n, size);
        canvas.drawCircle(tip, 3.0, Paint()
          ..color       = mutedColor.withValues(alpha: 0.4)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1.2);
      } else {
        final pt = _dataVertex(i, n, size, skills[i].level / levelCeil);
        final or = isActive ? _dotRadius + 2 : _dotRadius;
        canvas.drawCircle(pt, or,      Paint()..color = fillColor);
        canvas.drawCircle(pt, or - 1.8, Paint()..color = surfaceColor);
      }
    }
  }

  // ── Spoke labels ─────────────────────────────────────────────────────────

  void _drawLabels(Canvas canvas, Size size, int n) {
    final r = _chartRadius(size);
    final c = _center(size);

    for (int i = 0; i < n; i++) {
      final isActive  = i == activeIndex;
      final notEarned = skills[i].level == 0;
      final angle     = _spokeAngle(i, n);
      final labelPt   = Offset(
        c.dx + (r + _kLabelGap) * math.cos(angle),
        c.dy + (r + _kLabelGap) * math.sin(angle),
      );
      // Anchor: push text away from centre along the spoke direction
      final ax = (1 + math.cos(angle)) / 2;
      final ay = (1 + math.sin(angle)) / 2;

      final tp = _tp(
        skills[i].name,
        fontSize: _kLabelFont,
        color:    isActive  ? fillColor
                : notEarned ? mutedColor.withValues(alpha: 0.55)
                            : labelColor,
        bold:     isActive,
        maxWidth: 72,
      );
      tp.paint(canvas,
          Offset(labelPt.dx - tp.width * ax, labelPt.dy - tp.height * ay));
    }
  }

  // ── Tooltip ───────────────────────────────────────────────────────────────

  void _drawTooltip(Canvas canvas, Size size, int index, int n, double levelCeil) {
    final skill     = skills[index];
    final notEarned = skill.level == 0;

    final lines = <(String, bool, Color)>[
      (skill.name, true, labelColor),
      if (!notEarned) ...[
        ('LVL  ${skill.level.toStringAsFixed(2)}', false, fillColor),
        ('PCT  ${skill.percentage.toStringAsFixed(0)}%',  false, mutedColor),
      ] else
        ('NOT STARTED', false, mutedColor),
    ];

    final painters = lines
        .map((t) => _tp(t.$1,
            fontSize: t.$2 ? 11.0 : 10.0,
            color:    t.$3,
            bold:     t.$2,
            maxWidth: 160))
        .toList();

    const pad = 10.0;
    const gap = 3.0;
    final tw  = painters.map((p) => p.width).reduce(math.max);
    final th  = painters.fold(0.0, (s, p) => s + p.height) + gap * (painters.length - 1);
    final bw  = tw + pad * 2;
    final bh  = th + pad * 2;

    final tip = _spokeTip(index, n, size);
    double bx = (tip.dx + 10).clamp(0, size.width  - bw);
    double by = (tip.dy - bh / 2).clamp(0, size.height - bh);

    // Shadow
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(bx + 2, by + 2, bw, bh), const Radius.circular(8)),
        Paint()
          ..color      = Colors.black.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));

    // Background
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(8)),
        Paint()..color = isDark
            ? Color.lerp(surfaceColor, Colors.white, 0.08)!
            : surfaceColor);

    // Border
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(8)),
        Paint()
          ..color       = fillColor.withValues(alpha: 0.35)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1.0);

    // Text rows
    double ty = by + pad;
    for (final p in painters) {
      p.paint(canvas, Offset(bx + pad, ty));
      ty += p.height + gap;
    }
  }

  // ── Zoom badge (screen-space, drawn after canvas.restore()) ───────────────

  void _drawZoomBadge(Canvas canvas, Size size) {
    final label = '${scale.toStringAsFixed(1)}×';
    final tp    = _tp(label, fontSize: 9.0, color: mutedColor);
    const pad   = 5.0;
    final bw    = tp.width  + pad * 2;
    final bh    = tp.height + pad * 2;
    final bx    = size.width  - bw - 6;
    final by    = size.height - bh - 6;

    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(4)),
        Paint()..color = mutedColor.withValues(alpha: 0.12));
    tp.paint(canvas, Offset(bx + pad, by + pad));
  }

  // ── Text helper ───────────────────────────────────────────────────────────

  TextPainter _tp(
    String text, {
    required double fontSize,
    required Color  color,
    bool   bold     = false,
    double maxWidth = double.infinity,
  }) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily:        _kFont,
            fontFamilyFallback: const ['monospace', 'Courier'],
            color:      color,
            fontSize:   fontSize,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            letterSpacing: 0.4,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

  void _paintText(Canvas canvas, String text, Offset pos,
      {required double fontSize, required Color color}) =>
      _tp(text, fontSize: fontSize, color: color).paint(canvas, pos);

  @override
  bool shouldRepaint(_RadarPainter old) =>
      old.skills      != skills      ||
      old.activeIndex != activeIndex ||
      old.scale       != scale       ||
      old.fillColor   != fillColor   ||
      old.gridColor   != gridColor;
}
