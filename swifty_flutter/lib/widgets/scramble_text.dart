// lib/widgets/scramble_text.dart
//
// Renders text with a split-flap (airport departure board) effect:
// each character cycles through random glyphs before snapping to the
// final value. Characters resolve left-to-right with a stagger delay.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

class ScrambleText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// How long to wait before the scramble begins (for cascading effects).
  final Duration delay;

  const ScrambleText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.delay = Duration.zero,
  });

  @override
  State<ScrambleText> createState() => _ScrambleTextState();
}

class _ScrambleTextState extends State<ScrambleText> {
  // Glyph pool — feels like a real split-flap board (uppercase-heavy)
  static const _chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz@._-/# ';

  static const _tickMs    = 45;  // repaint interval
  static const _staggerMs = 65;  // delay between adjacent characters starting
  static const _holdMs    = 400; // how long each char scrambles before locking

  late List<String> _displayed;
  late List<bool>   _resolved;
  Timer? _delayTimer;
  Timer? _ticker;
  int _elapsed = 0;
  final _rand = Random();

  @override
  void initState() {
    super.initState();
    _initDisplayed();
    if (widget.delay == Duration.zero) {
      _startScramble();
    } else {
      _delayTimer = Timer(widget.delay, _startScramble);
    }
  }

  void _initDisplayed() {
    final len  = widget.text.length;
    _displayed = List.generate(len, (_) => _randomChar());
    _resolved  = List.filled(len, false);
    _elapsed   = 0;
  }

  void _startScramble() {
    if (!mounted) return;
    _ticker = Timer.periodic(const Duration(milliseconds: _tickMs), _tick);
  }

  void _tick(Timer t) {
    _elapsed += _tickMs;
    bool allDone = true;

    setState(() {
      for (int i = 0; i < widget.text.length; i++) {
        if (_resolved[i]) continue;
        allDone = false;

        final revealStart = i * _staggerMs;
        if (_elapsed < revealStart) continue; // not yet started

        if (_elapsed >= revealStart + _holdMs) {
          // Lock in the real character
          _displayed[i] = widget.text[i];
          _resolved[i]  = true;
        } else {
          // Keep scrambling (preserve spaces)
          _displayed[i] = widget.text[i] == ' ' ? ' ' : _randomChar();
        }
      }
    });

    if (allDone) t.cancel();
  }

  String _randomChar() => _chars[_rand.nextInt(_chars.length)];

  @override
  void dispose() {
    _delayTimer?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _displayed.join(),
      style: widget.style,
      textAlign: widget.textAlign,
    );
  }
}
