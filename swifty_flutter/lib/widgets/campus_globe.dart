// lib/widgets/campus_globe.dart
//
// Interactive 3D globe rendered with CustomPainter.
// Land polygons loaded from Natural Earth 110m GeoJSON asset.
// Shows all 42 campus locations; the student's campus is highlighted red.
// Supports drag-to-rotate and pinch-to-zoom.

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../models/user.dart';

// ─── Shared land polygon cache ───────────────────────────────────────────────
// Loaded once, shared across all globe instances.

List<List<List<double>>>? _landPolygons;

Future<List<List<List<double>>>> _loadLandPolygons() async {
  if (_landPolygons != null) return _landPolygons!;

  final raw = await rootBundle.loadString('assets/land_110m.json');
  final parsed = json.decode(raw) as List<dynamic>;

  final polys = <List<List<double>>>[];
  for (final polygon in parsed) {
    // Each polygon is a list of rings; we only use the outer ring (index 0).
    final ring = (polygon as List<dynamic>)[0] as List<dynamic>;
    final points = ring.map((pt) {
      final coords = pt as List<dynamic>;
      // JSON is [lng, lat] — swap to [lat, lng] for our projection
      return [
        (coords[1] as num).toDouble(),
        (coords[0] as num).toDouble(),
      ];
    }).toList();
    if (points.length >= 3) polys.add(points);
  }

  _landPolygons = polys;
  return polys;
}

// ─── Shared border line cache ────────────────────────────────────────────────

List<List<List<double>>>? _borderLines;

Future<List<List<List<double>>>> _loadBorderLines() async {
  if (_borderLines != null) return _borderLines!;

  final raw = await rootBundle.loadString('assets/borders_110m.json');
  final parsed = json.decode(raw) as List<dynamic>;

  final lines = <List<List<double>>>[];
  for (final line in parsed) {
    final points = (line as List<dynamic>).map((pt) {
      final coords = pt as List<dynamic>;
      // JSON is [lng, lat] — swap to [lat, lng]
      return [
        (coords[1] as num).toDouble(),
        (coords[0] as num).toDouble(),
      ];
    }).toList();
    if (points.length >= 2) lines.add(points);
  }

  _borderLines = lines;
  return lines;
}

// ─── Widget ──────────────────────────────────────────────────────────────────

class CampusGlobe extends StatefulWidget {
  final double latitude;
  final double longitude;
  final String campusName;

  const CampusGlobe({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.campusName,
  });

  @override
  State<CampusGlobe> createState() => _CampusGlobeState();
}

class _CampusGlobeState extends State<CampusGlobe>
    with TickerProviderStateMixin {
  late double _rotLon;
  late double _rotLat;
  double _scale = 1.0;

  static const double _kMinScale = 0.8;
  static const double _kMaxScale = 3.5;

  late final AnimationController _intro;
  late final Animation<double> _introScale;

  // Momentum / inertia
  late final AnimationController _momentum;
  double _velocityLon = 0;
  double _velocityLat = 0;

  List<List<List<double>>>? _land;
  List<List<List<double>>>? _borders;

  @override
  void initState() {
    super.initState();
    _rotLon = -widget.longitude * math.pi / 180;
    _rotLat = widget.latitude * math.pi / 180;

    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _introScale = CurvedAnimation(parent: _intro, curve: Curves.easeOutBack);
    _intro.forward();

    _momentum = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..addListener(_applyMomentum);

    _loadLandPolygons().then((polys) {
      if (mounted) setState(() => _land = polys);
    });

    _loadBorderLines().then((lines) {
      if (mounted) setState(() => _borders = lines);
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _momentum.dispose();
    super.dispose();
  }

  void _applyMomentum() {
    // Deceleration curve: velocity * (1 - t)^2
    final t = _momentum.value;
    final decay = (1 - t) * (1 - t);
    setState(() {
      _rotLon += _velocityLon * decay * 0.016; // ~60fps frame step
      _rotLat += _velocityLat * decay * 0.016;
      _rotLat = _rotLat.clamp(-math.pi / 2, math.pi / 2);
    });
  }

  void _onScaleStart(ScaleStartDetails d) {
    _momentum.stop();
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    setState(() {
      final dx = d.focalPointDelta.dx * 0.005;
      final dy = -d.focalPointDelta.dy * 0.005;
      _rotLon += dx;
      _rotLat += dy;
      _rotLat = _rotLat.clamp(-math.pi / 2, math.pi / 2);

      // Track velocity for momentum
      _velocityLon = dx / 0.016;
      _velocityLat = dy / 0.016;

      if (d.pointerCount >= 2) {
        _scale = (_scale * d.scale).clamp(_kMinScale, _kMaxScale);
      }
    });
  }

  void _onScaleEnd(ScaleEndDetails d) {
    // Only apply momentum if velocity is significant
    final speed = math.sqrt(
        _velocityLon * _velocityLon + _velocityLat * _velocityLat);
    if (speed > 0.3) {
      _momentum.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _introScale,
      builder: (context, child) {
        return GestureDetector(
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onScaleEnd: _onScaleEnd,
          child: SizedBox(
            height: 280,
            child: CustomPaint(
              size: const Size(double.infinity, 280),
              painter: _GlobePainter(
                rotLon: _rotLon,
                rotLat: _rotLat,
                scale: _scale * _introScale.value.clamp(0.01, 1.0),
                campusLat: widget.latitude,
                campusLon: widget.longitude,
                campusName: widget.campusName,
                landPolygons: _land ?? const [],
                borderLines: _borders ?? const [],
                primaryColor: Theme.of(context).colorScheme.primary,
                onSurfaceColor: Theme.of(context).colorScheme.onSurface,
                surfaceColor: Theme.of(context).colorScheme.surface,
                brightness: Theme.of(context).brightness,
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Globe Painter ───────────────────────────────────────────────────────────

class _GlobePainter extends CustomPainter {
  final double rotLon;
  final double rotLat;
  final double scale;
  final double campusLat;
  final double campusLon;
  final String campusName;
  final List<List<List<double>>> landPolygons;
  final List<List<List<double>>> borderLines;
  final Color primaryColor;
  final Color onSurfaceColor;
  final Color surfaceColor;
  final Brightness brightness;

  _GlobePainter({
    required this.rotLon,
    required this.rotLat,
    required this.scale,
    required this.campusLat,
    required this.campusLon,
    required this.campusName,
    required this.landPolygons,
    required this.borderLines,
    required this.primaryColor,
    required this.onSurfaceColor,
    required this.surfaceColor,
    required this.brightness,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _initRotation();

    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = math.min(cx, cy) - 16;
    final r = baseR * scale;

    canvas.clipRect(Offset.zero & size);

    // ── Globe sphere ───────────────────────────────────────────────────
    final oceanDark = brightness == Brightness.dark
        ? const Color(0xFF0A1628)
        : const Color(0xFF1A3A5C);
    final oceanLight = brightness == Brightness.dark
        ? const Color(0xFF162D50)
        : const Color(0xFF2E6B9E);

    final spherePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.3, -0.3),
        radius: 1.0,
        colors: [oceanLight, oceanDark],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawCircle(Offset(cx, cy), r, spherePaint);

    // Clip everything to the globe circle
    canvas.save();
    canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r)));

    // ── Grid lines ─────────────────────────────────────────────────────
    final gridPaint = Paint()
      ..color = (brightness == Brightness.dark
              ? Colors.white
              : Colors.white70)
          .withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    for (int lat = -60; lat <= 60; lat += 30) {
      _drawParallel(canvas, cx, cy, r, lat.toDouble(), gridPaint);
    }
    for (int lon = 0; lon < 360; lon += 30) {
      _drawMeridian(canvas, cx, cy, r, lon.toDouble(), gridPaint);
    }

    // ── Land polygons ─────────────────────────────────────────────────
    final landPaint = Paint()
      ..color = brightness == Brightness.dark
          ? const Color(0xFF2A7B4E)
          : const Color(0xFF3A9B5E)
      ..style = PaintingStyle.fill;
    final landStroke = Paint()
      ..color = brightness == Brightness.dark
          ? const Color(0xFF3AAF6A)
          : const Color(0xFF2E8B4A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;

    for (final polygon in landPolygons) {
      _drawPolygon(canvas, cx, cy, r, polygon, landPaint, landStroke);
    }

    // ── Country borders ───────────────────────────────────────────────
    final borderPaint = Paint()
      ..color = brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.15)
          : const Color(0xFF1A5030).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..strokeCap = StrokeCap.round;

    for (final line in borderLines) {
      _drawLine(canvas, cx, cy, r, line, borderPaint);
    }

    // ── All 42 campus pins ─────────────────────────────────────────────
    final allCampuses = User.campusCoords;

    for (final entry in allCampuses.entries) {
      if (entry.key == campusName) continue;
      final pos = _project(entry.value[0], entry.value[1], cx, cy, r);
      if (pos == null) continue;

      canvas.drawCircle(
          pos, 2.5, Paint()..color = primaryColor.withValues(alpha: 0.7));
      canvas.drawCircle(
        pos,
        2.5,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
    }

    // Student's campus — red, larger, glow + label
    final pinPos = _project(campusLat, campusLon, cx, cy, r);
    if (pinPos != null) {
      const studentColor = Colors.red;

      canvas.drawCircle(
        pinPos,
        10 * scale.clamp(1.0, 2.0),
        Paint()
          ..color = studentColor.withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(pinPos, 5.0, Paint()..color = studentColor);
      canvas.drawCircle(
        pinPos,
        5.0,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      final labelSpan = TextSpan(
        text: campusName,
        style: TextStyle(
          color: onSurfaceColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          shadows: [
            Shadow(
              color: surfaceColor.withValues(alpha: 0.8),
              blurRadius: 4,
            ),
          ],
        ),
      );
      final tp = TextPainter(
        text: labelSpan,
        textDirection: TextDirection.ltr,
      )..layout();

      double lx = pinPos.dx - tp.width / 2;
      double ly = pinPos.dy - 20;
      lx = lx.clamp(4, size.width - tp.width - 4);
      ly = ly.clamp(4, size.height - tp.height - 4);

      final labelRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(lx - 4, ly - 2, tp.width + 8, tp.height + 4),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        labelRect,
        Paint()..color = surfaceColor.withValues(alpha: 0.7),
      );
      tp.paint(canvas, Offset(lx, ly));
    }

    canvas.restore(); // end globe circle clip

    // ── Atmosphere rim ─────────────────────────────────────────────────
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = Colors.transparent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            primaryColor.withValues(alpha: 0.15),
          ],
          stops: const [0.85, 1.0],
        ).createShader(
            Rect.fromCircle(center: Offset(cx, cy), radius: r + 2)),
    );

    // ── Specular highlight ─────────────────────────────────────────────
    canvas.drawCircle(
      Offset(cx - r * 0.25, cy - r * 0.25),
      r * 0.7,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.07),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(
            center: Offset(cx - r * 0.25, cy - r * 0.25), radius: r * 0.7)),
    );
  }

  // ── Projection ─────────────────────────────────────────────────────

  // Cached sin/cos for rotation (set once per paint call via _initRotation).
  double _cosLon = 1, _sinLon = 0, _cosLat = 1, _sinLat = 0;

  void _initRotation() {
    _cosLon = math.cos(rotLon);
    _sinLon = math.sin(rotLon);
    _cosLat = math.cos(rotLat);
    _sinLat = math.sin(rotLat);
  }

  /// Project lat/lng to screen, returning the point and its z-depth.
  /// z >= 0 means visible (front hemisphere).
  (Offset, double) _projectZ(double lat, double lon, double cx, double cy,
      double r) {
    final latR = lat * math.pi / 180;
    final lonR = lon * math.pi / 180;

    final cosLat = math.cos(latR);
    final x0 = cosLat * math.sin(lonR);
    final y0 = math.sin(latR);
    final z0 = cosLat * math.cos(lonR);

    final x1 = x0 * _cosLon - z0 * _sinLon;
    final z1 = x0 * _sinLon + z0 * _cosLon;

    final y2 = y0 * _cosLat - z1 * _sinLat;
    final z2 = y0 * _sinLat + z1 * _cosLat;

    return (Offset(cx + x1 * r, cy - y2 * r), z2);
  }

  /// Project visible point, or null if on back side.
  Offset? _project(double lat, double lon, double cx, double cy, double r) {
    final (pt, z) = _projectZ(lat, lon, cx, cy, r);
    return z >= 0 ? pt : null;
  }

  /// For a backside point, push its projection onto the globe rim.
  /// This keeps paths continuous — the canvas clip hides the rim segments.
  Offset _clampToRim(Offset pt, double cx, double cy, double r) {
    final dx = pt.dx - cx;
    final dy = pt.dy - cy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1e-4) {
      // Degenerate: point projects to center — push straight up
      return Offset(cx, cy - r);
    }
    return Offset(cx + dx / dist * r, cy + dy / dist * r);
  }

  // ── Drawing methods ───────────────────────────────────────────────

  void _drawParallel(
      Canvas canvas, double cx, double cy, double r, double lat, Paint paint) {
    final path = Path();
    bool drawing = false;
    for (int i = 0; i <= 360; i += 3) {
      final p = _project(lat, i.toDouble(), cx, cy, r);
      if (p != null) {
        if (!drawing) {
          path.moveTo(p.dx, p.dy);
          drawing = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      } else {
        drawing = false;
      }
    }
    canvas.drawPath(path, paint);
  }

  void _drawMeridian(
      Canvas canvas, double cx, double cy, double r, double lon, Paint paint) {
    final path = Path();
    bool drawing = false;
    for (int i = -90; i <= 90; i += 3) {
      final p = _project(i.toDouble(), lon, cx, cy, r);
      if (p != null) {
        if (!drawing) {
          path.moveTo(p.dx, p.dy);
          drawing = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      } else {
        drawing = false;
      }
    }
    canvas.drawPath(path, paint);
  }

  /// Draw a filled land polygon with proper horizon handling.
  /// Backside points are clamped to the globe rim so the path stays
  /// continuous. The canvas clip (circle) hides any rim-hugging segments.
  void _drawPolygon(Canvas canvas, double cx, double cy, double r,
      List<List<double>> points, Paint fill, Paint stroke) {
    if (points.length < 3) return;

    bool anyVisible = false;
    final path = Path();

    for (int i = 0; i < points.length; i++) {
      final pt = points[i];
      final (screenPt, z) = _projectZ(pt[0], pt[1], cx, cy, r);

      final Offset p;
      if (z >= 0) {
        p = screenPt;
        anyVisible = true;
      } else {
        p = _clampToRim(screenPt, cx, cy, r);
      }

      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }

    if (!anyVisible) return;

    path.close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  /// Draw a border line (stroke only, no fill).
  void _drawLine(Canvas canvas, double cx, double cy, double r,
      List<List<double>> points, Paint paint) {
    if (points.length < 2) return;

    final path = Path();
    bool drawing = false;

    for (final pt in points) {
      final p = _project(pt[0], pt[1], cx, cy, r);
      if (p != null) {
        if (!drawing) {
          path.moveTo(p.dx, p.dy);
          drawing = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      } else {
        drawing = false;
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GlobePainter old) =>
      old.rotLon != rotLon ||
      old.rotLat != rotLat ||
      old.scale != scale ||
      old.brightness != brightness ||
      old.landPolygons != landPolygons ||
      old.borderLines != borderLines;
}
