// lib/widgets/user_header.dart

import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/user.dart';
import 'scramble_text.dart';

class UserHeader extends StatefulWidget {
  final User user;
  const UserHeader({super.key, required this.user});

  @override
  State<UserHeader> createState() => _UserHeaderState();
}

class _UserHeaderState extends State<UserHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openFullImage(BuildContext context, String imageUrl) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.transparent,
        barrierDismissible: true,
        pageBuilder: (_, __, ___) => _FullImagePage(
          imageUrl: imageUrl,
          heroTag: 'avatar_${widget.user.login}',
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme      = Theme.of(context);
    final levelFloor = widget.user.level.floor();
    final levelFrac  = widget.user.level % 1;

    return Column(
      children: [
        // ── Avatar with animated ring ──────────────────────────────────────────
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return SizedBox(
              width: 124,
              height: 124,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(124, 124),
                    painter: _RingPainter(
                      progress: _controller.value,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  child!,
                ],
              ),
            );
          },
          child: GestureDetector(
            onTap: widget.user.imageUrl != null
                ? () => _openFullImage(context, widget.user.imageUrl!)
                : null,
            child: Hero(
              tag: 'avatar_${widget.user.login}',
              child: CircleAvatar(
                radius: 52,
                backgroundColor: theme.colorScheme.surfaceVariant,
                child: ClipOval(
                  child: widget.user.imageUrl != null
                      ? CachedNetworkImage(
                          imageUrl: widget.user.imageUrl!,
                          width: 104,
                          height: 104,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              const CircularProgressIndicator(strokeWidth: 2),
                          errorWidget: (_, __, ___) =>
                              const Icon(Icons.person, size: 48),
                        )
                      : const Icon(Icons.person, size: 48),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 14),

        // ── Display name ──────────────────────────────────────────────────────
        ScrambleText(
          widget.user.displayName,
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),

        // ── Login ─────────────────────────────────────────────────────────────
        ScrambleText(
          '@${widget.user.login}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.primary,
          ),
          delay: const Duration(milliseconds: 180),
        ),

        const SizedBox(height: 16),

        // ── Level bar ─────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Level $levelFloor',
                      style: theme.textTheme.bodySmall),
                  Text('${(levelFrac * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      )),
                  Text('Level ${levelFloor + 1}',
                      style: theme.textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: levelFrac,
                  minHeight: 10,
                  backgroundColor: theme.colorScheme.surfaceVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.primary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Full-screen image viewer ───────────────────────────────────────────────────

class _FullImagePage extends StatelessWidget {
  final String imageUrl;
  final String heroTag;

  const _FullImagePage({required this.imageUrl, required this.heroTag});

  @override
  Widget build(BuildContext context) {
    final imgSize = MediaQuery.of(context).size.shortestSide * 0.8;
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Blurred background
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: const SizedBox.expand(),
            ),
            // Circular image
            Center(
              child: Hero(
                tag: heroTag,
                child: ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: imgSize,
                    height: imgSize,
                    fit: BoxFit.cover,
                    placeholder: (_, __) =>
                        const CircularProgressIndicator(),
                    errorWidget: (_, __, ___) =>
                        const Icon(Icons.person, size: 80),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 3;
    final rect   = Rect.fromCircle(center: center, radius: radius);

    // Faint background ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );

    // Rotating sweep gradient arc
    final shader = SweepGradient(
      colors: [color.withValues(alpha: 0), color],
      stops: const [0.65, 1.0],
      transform: GradientRotation(2 * math.pi * progress),
    ).createShader(rect);

    canvas.drawArc(
      rect,
      2 * math.pi * progress,       // start angle (tracks rotation)
      2 * math.pi * 0.85,           // sweep ~85 % of the circle
      false,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );

    // Bright leading dot
    final leadAngle = 2 * math.pi * progress;
    final dotOffset = Offset(
      center.dx + radius * math.cos(leadAngle),
      center.dy + radius * math.sin(leadAngle),
    );
    canvas.drawCircle(
      dotOffset,
      3.5,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}
