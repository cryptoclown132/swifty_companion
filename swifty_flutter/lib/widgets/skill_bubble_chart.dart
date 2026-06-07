// lib/widgets/skill_bubble_chart.dart
//
// Bubble chart for 42 skills.
// • Bubble area ∝ level  (larger = higher level).
// • Ring around each bubble shows % progress to the next level.
// • Pinch with two fingers to zoom; max scale is computed so no bubble
//   ever leaves the chart area.
// • Tap or hover a bubble to reveal a tooltip with the exact score.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/user.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const _kVirtR    = 150.0; // all layout computed in this virtual radius
const _kBubMinR  =   7.0; // smallest bubble (level 0 / unearned)
const _kBubMaxR  =  44.0; // largest  bubble (highest level)
const _kGap      =   5.0; // minimum gap between bubble edges
const _kMinScale =   1.0; // never shrink below natural fit
const _kFont     = 'Courier New';

// ── Geometry helpers ──────────────────────────────────────────────────────────

double _chartR(Size s) => math.min(s.width, s.height) / 2 - 10;
Offset _center(Size s) => Offset(s.width / 2, s.height / 2);

// ── Widget ────────────────────────────────────────────────────────────────────

class SkillBubbleChart extends StatefulWidget {
  final List<Skill> skills;
  const SkillBubbleChart({super.key, required this.skills});

  @override
  State<SkillBubbleChart> createState() => _SkillBubbleChartState();
}

class _SkillBubbleChartState extends State<SkillBubbleChart> {
  // Layout (computed once, in virtual space)
  List<double> _radii     = [];
  List<Offset> _positions = []; // relative to chart centre (0,0)

  // Zoom
  double _scale      = 1.0;
  double _startScale = 1.0;
  double _maxScale   = 1.0; // computed from layout; keeps all bubbles inside the box

  // Selection
  int? _selectedIndex;
  int? _hoveredIndex;
  int? get _activeIndex => _hoveredIndex ?? _selectedIndex;

  // ── Lifecycle ───────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _computeLayout();
  }

  @override
  void didUpdateWidget(SkillBubbleChart old) {
    super.didUpdateWidget(old);
    if (old.skills != widget.skills) _computeLayout();
  }

  void _computeLayout() {
    final skills = widget.skills;
    if (skills.isEmpty) { _radii = []; _positions = []; return; }

    final maxLevel = skills.map((s) => s.level).fold(0.0, math.max);
    _radii = skills.map((s) {
      final t = maxLevel > 0 ? (s.level / maxLevel) : 0.0;
      return _kBubMinR + t * (_kBubMaxR - _kBubMinR);
    }).toList();

    _positions = _packBubbles(_radii);

    // Normalise: scale layout so it fits inside _kVirtR
    double maxBound = 0;
    for (int i = 0; i < skills.length; i++) {
      maxBound = math.max(maxBound, _positions[i].distance + _radii[i]);
    }
    if (maxBound > _kVirtR * 0.9) {
      final f = _kVirtR * 0.9 / maxBound;
      _positions = _positions.map((p) => p * f).toList();
      _radii     = _radii.map((r) => r * f).toList();
      maxBound   = _kVirtR * 0.9;
    }

    // Max zoom: the outermost bubble edge must not exceed _kVirtR (= canvas edge).
    // At scale s, the outermost edge covers maxBound * s virtual units.
    // Constraint: maxBound * s ≤ _kVirtR  →  s ≤ _kVirtR / maxBound.
    _maxScale = maxBound > 0 ? _kVirtR / maxBound : 1.0;

    // Clamp current scale in case it was set before the layout changed
    _scale = _scale.clamp(_kMinScale, _maxScale);
  }

  /// Force-directed circle packing.
  /// Returns positions centred around Offset.zero.
  static List<Offset> _packBubbles(List<double> radii) {
    final n = radii.length;
    if (n == 0) return [];
    if (n == 1) return [Offset.zero];

    // Seed: largest bubble at centre; rest distributed around it
    var pos = List<Offset>.generate(n, (i) {
      if (i == 0) return Offset.zero;
      final angle = 2 * math.pi * (i - 1) / (n - 1);
      final d     = radii[0] + radii[i] + _kGap * 2;
      return Offset(d * math.cos(angle), d * math.sin(angle));
    });

    // Relax: repulsion + gravity toward origin
    for (int iter = 0; iter < 450; iter++) {
      final alpha  = math.max(0.001, (1 - iter / 320.0)) * 0.5;
      final forces = List<Offset>.filled(n, Offset.zero, growable: false);

      for (int i = 0; i < n; i++) {
        for (int j = i + 1; j < n; j++) {
          final d       = pos[i] - pos[j];
          final dist    = d.distance;
          final minDist = radii[i] + radii[j] + _kGap;
          if (dist < minDist && dist > 1e-4) {
            final push = (minDist - dist) / dist * alpha;
            forces[i] = forces[i] + d * push;
            forces[j] = forces[j] - d * push;
          }
        }
        // Gravity toward origin (keeps cluster together)
        forces[i] = forces[i] - pos[i] * (0.04 * alpha);
      }

      pos = List<Offset>.generate(n, (i) => pos[i] + forces[i]);
    }
    return pos;
  }

  // ── Coordinate helpers ───────────────────────────────────────────────────────

  // Screen-space → virtual-space (undoes zoom + drawScale, always centred)
  Offset _screenToVirtual(Offset screen, Size size) {
    final c  = _center(size);
    final ds = _chartR(size) / _kVirtR;
    return (screen - c) / (_scale * ds);
  }

  // Virtual-space → screen-space
  Offset _virtualToScreen(Offset vPos, Size size) {
    final c  = _center(size);
    final ds = _chartR(size) / _kVirtR;
    return c + vPos * (ds * _scale);
  }

  int? _hitBubble(Offset screen, Size size) {
    final v  = _screenToVirtual(screen, size);
    final ds = _chartR(size) / _kVirtR;
    // Extra 4 screen-px tolerance → divide by (scale * ds) to get virtual px
    final tol = 4.0 / (_scale * ds);
    for (int i = 0; i < _positions.length; i++) {
      if ((_positions[i] - v).distance <= _radii[i] + tol) return i;
    }
    return null;
  }

  // ── Gesture handlers ─────────────────────────────────────────────────────────

  void _onScaleStart(ScaleStartDetails d) => _startScale = _scale;

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount < 2) return;
    setState(() {
      _scale = (_startScale * d.scale).clamp(_kMinScale, _maxScale);
    });
  }

  void _onTapUp(TapUpDetails d, Size size) {
    final hit = _hitBubble(d.localPosition, size);
    setState(() => _selectedIndex = (hit == _selectedIndex) ? null : hit);
  }

  void _onHover(Offset pos, Size size) {
    final hit = _hitBubble(pos, size);
    if (hit != _hoveredIndex) setState(() => _hoveredIndex = hit);
  }

  void _onExit() {
    if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.skills.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(builder: (_, c) {
              final size = Size(c.maxWidth, c.maxHeight);
              return GestureDetector(
                onTapUp:      (d) => _onTapUp(d, size),
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                child: MouseRegion(
                  cursor:  SystemMouseCursors.click,
                  onHover: (e) => _onHover(e.localPosition, size),
                  onExit:  (_) => _onExit(),
                  child: CustomPaint(
                    size: size,
                    painter: _BubblePainter(
                      skills:       widget.skills,
                      positions:    _positions,
                      radii:        _radii,
                      activeIndex:  _activeIndex,
                      scale:        _scale,
                      fillColor:    theme.colorScheme.primary,
                      mutedColor:   theme.colorScheme.onSurfaceVariant,
                      surfaceColor: theme.colorScheme.surface,
                      labelColor:   theme.colorScheme.onSurface,
                      isDark:       theme.brightness == Brightness.dark,
                    ),
                  ),
                ),
              );
            }),
          ),
        ),

        // ── Legend ───────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: Text('Skill',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant))),
                SizedBox(width: 60, child: Text('Level',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant))),
                SizedBox(width: 48, child: Text('%',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant))),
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
          ]),
        ),
      ],
    );
  }
}

// ── Legend row ────────────────────────────────────────────────────────────────

class _LegendRow extends StatelessWidget {
  final Skill     skill;
  final bool      highlighted;
  final Color     accentColor;
  final Color     mutedColor;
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
                ? mutedColor.withValues(alpha: 0.3)
                : accentColor,
            shape: BoxShape.circle,
          ),
        ),
        Expanded(child: Text(skill.name,
            style: textTheme.bodySmall?.copyWith(
              color: highlighted ? accentColor
                   : notEarned   ? mutedColor
                   : null),
            overflow: TextOverflow.ellipsis)),
        SizedBox(width: 60, child: Text(
            notEarned ? '—' : skill.level.toStringAsFixed(2),
            textAlign: TextAlign.right,
            style: textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: notEarned ? mutedColor : accentColor))),
        SizedBox(width: 48, child: Text(
            notEarned ? '—' : '${skill.percentage.toStringAsFixed(0)}%',
            textAlign: TextAlign.right,
            style: textTheme.bodySmall?.copyWith(color: mutedColor))),
      ]),
    );
  }
}

// ── CustomPainter ─────────────────────────────────────────────────────────────

class _BubblePainter extends CustomPainter {
  final List<Skill>  skills;
  final List<Offset> positions; // virtual space
  final List<double> radii;     // virtual space
  final int?   activeIndex;
  final double scale;
  final Color  fillColor;
  final Color  mutedColor;
  final Color  surfaceColor;
  final Color  labelColor;
  final bool   isDark;

  const _BubblePainter({
    required this.skills,
    required this.positions,
    required this.radii,
    required this.activeIndex,
    required this.scale,
    required this.fillColor,
    required this.mutedColor,
    required this.surfaceColor,
    required this.labelColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (skills.isEmpty || positions.isEmpty) return;

    final c        = _center(size);
    final ds       = _chartR(size) / _kVirtR; // virtual → canvas pixels
    final maxLevel = skills.map((s) => s.level).fold(0.0, math.max);

    // ── Apply zoom transform (always centred) ──────────────────────────────
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);

    // Draw inactive bubbles first, then active on top
    for (int i = 0; i < skills.length; i++) {
      if (i != activeIndex) _drawBubble(canvas, i, ds, maxLevel);
    }
    if (activeIndex != null && activeIndex! < skills.length) {
      _drawBubble(canvas, activeIndex!, ds, maxLevel);
    }

    canvas.restore();

    // ── Tooltip drawn in screen space (always visible) ──────────────────────
    if (activeIndex != null && activeIndex! < positions.length) {
      final screenPos = c + positions[activeIndex!] * (ds * scale);
      _drawTooltip(canvas, size, activeIndex!, screenPos);
    }

    // ── Zoom badge ──────────────────────────────────────────────────────────
    if (scale > 1.02) _drawZoomBadge(canvas, size);
  }

  // ── Single bubble ─────────────────────────────────────────────────────────

  void _drawBubble(Canvas canvas, int i, double ds, double maxLevel) {
    final skill     = skills[i];
    final pos       = positions[i] * ds; // canvas-relative (origin = chart centre)
    final r         = radii[i] * ds;
    final isActive  = i == activeIndex;
    final notEarned = skill.level == 0;

    // Fill: transparent for unearned, semi-opaque scaled by level for earned
    final fillAlpha = notEarned
        ? 0.08
        : 0.30 + (maxLevel > 0 ? (skill.level / maxLevel) * 0.50 : 0.0);
    canvas.drawCircle(pos, r, Paint()
      ..color = notEarned
          ? mutedColor.withValues(alpha: fillAlpha)
          : fillColor.withValues(alpha: fillAlpha));

    // Border
    canvas.drawCircle(pos, r, Paint()
      ..color = isActive
          ? fillColor
          : notEarned
              ? mutedColor.withValues(alpha: 0.25)
              : fillColor.withValues(alpha: 0.55)
      ..style       = PaintingStyle.stroke
      ..strokeWidth = isActive ? 2.0 : 0.8);

    // Progress ring (just outside bubble, only for earned skills)
    if (!notEarned) {
      final ringR = r + (isActive ? 5.5 : 3.5);
      // Track
      canvas.drawCircle(pos, ringR, Paint()
        ..color       = fillColor.withValues(alpha: 0.12)
        ..style       = PaintingStyle.stroke
        ..strokeWidth = isActive ? 3.0 : 2.0);
      // Progress arc
      if (skill.percentage > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: pos, radius: ringR),
          -math.pi / 2,
          2 * math.pi * skill.percentage / 100,
          false,
          Paint()
            ..color       = fillColor.withValues(alpha: isActive ? 1.0 : 0.75)
            ..style       = PaintingStyle.stroke
            ..strokeWidth = isActive ? 3.0 : 2.0
            ..strokeCap   = StrokeCap.round,
        );
      }
    }

    // Active glow ring
    if (isActive) {
      canvas.drawCircle(pos, r + 10, Paint()
        ..color       = fillColor.withValues(alpha: 0.15)
        ..style       = PaintingStyle.stroke
        ..strokeWidth = 6);
    }

    // Label inside bubble (only if there's enough room)
    if (r >= 13) {
      final raw   = skill.name;
      // First word, capped at 10 characters
      final word  = (raw.contains(' ') ? raw.split(' ').first : raw);
      final label = word.length > 10 ? '${word.substring(0, 9)}…' : word;
      final fs    = (r * 0.38).clamp(8.0, 16.0);

      // High-contrast text: white with dark shadow on filled bubbles,
      // muted on unearned bubbles
      final textColor = notEarned
          ? mutedColor.withValues(alpha: 0.7)
          : Colors.white;
      final shadowColor = notEarned
          ? Colors.transparent
          : Colors.black.withValues(alpha: 0.6);

      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(
          fontFamily:         _kFont,
          fontFamilyFallback: const ['monospace', 'Courier'],
          color:         textColor,
          fontSize:      fs,
          fontWeight:    FontWeight.w700,
          letterSpacing: 0.3,
          shadows: shadowColor != Colors.transparent ? [
            Shadow(color: shadowColor, blurRadius: 3),
            Shadow(color: shadowColor, blurRadius: 1),
          ] : null,
        )),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: r * 1.8);
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }
  }

  // ── Tooltip ────────────────────────────────────────────────────────────────

  void _drawTooltip(Canvas canvas, Size size, int index, Offset anchor) {
    final skill     = skills[index];
    final notEarned = skill.level == 0;

    final lines = <(String, bool, Color)>[
      (skill.name.toUpperCase(), true, labelColor),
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
            maxWidth: 180))
        .toList();

    const pad = 10.0, gap = 3.0;
    final tw  = painters.map((p) => p.width).reduce(math.max);
    final th  = painters.fold(0.0, (a, p) => a + p.height) + gap * (painters.length - 1);
    final bw  = tw + pad * 2;
    final bh  = th + pad * 2;

    // Prefer placing to the right of the bubble; clamp to canvas
    double bx = (anchor.dx + 12).clamp(0, size.width  - bw);
    double by = (anchor.dy - bh / 2).clamp(0, size.height - bh);

    // Shadow
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx + 2, by + 2, bw, bh),
            const Radius.circular(8)),
        Paint()
          ..color      = Colors.black.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));

    // Background
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(8)),
        Paint()..color = isDark
            ? Color.lerp(surfaceColor, Colors.white, 0.08)!
            : surfaceColor);

    // Border
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(8)),
        Paint()
          ..color       = fillColor.withValues(alpha: 0.35)
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1.0);

    double ty = by + pad;
    for (final p in painters) {
      p.paint(canvas, Offset(bx + pad, ty));
      ty += p.height + gap;
    }
  }

  // ── Zoom badge ─────────────────────────────────────────────────────────────

  void _drawZoomBadge(Canvas canvas, Size size) {
    final tp = _tp('${scale.toStringAsFixed(1)}×', fontSize: 9, color: mutedColor);
    const pad = 5.0;
    final bw = tp.width + pad * 2, bh = tp.height + pad * 2;
    final bx = size.width - bw - 6, by = size.height - bh - 6;

    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(4)),
        Paint()..color = mutedColor.withValues(alpha: 0.12));
    tp.paint(canvas, Offset(bx + pad, by + pad));
  }

  // ── Text helper ────────────────────────────────────────────────────────────

  TextPainter _tp(String text, {
    required double fontSize,
    required Color  color,
    bool   bold     = false,
    double maxWidth = double.infinity,
  }) =>
      TextPainter(
        text: TextSpan(text: text, style: TextStyle(
          fontFamily:         _kFont,
          fontFamilyFallback: const ['monospace', 'Courier'],
          color:         color,
          fontSize:      fontSize,
          fontWeight:    bold ? FontWeight.bold : FontWeight.normal,
          letterSpacing: 0.4,
        )),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.skills      != skills      ||
      old.positions   != positions   ||
      old.radii       != radii       ||
      old.activeIndex != activeIndex ||
      old.scale       != scale       ||
      old.fillColor   != fillColor;
}
