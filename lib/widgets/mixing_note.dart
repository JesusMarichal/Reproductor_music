import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

/// Nota animada de mezcla ("Mezclando…") copiada de `MixingNote.kt` de
/// Mochy Music: aparece suavemente justo encima del título cuando dos pistas
/// se están cruzando y recorre cada letra con una luz suave y un ligero brillo.
class MixingNote extends StatefulWidget {
  const MixingNote({
    super.key,
    required this.visible,
    this.text = 'Mezclando…',
    this.baseColor,
    this.glowColor = Colors.white,
    this.fontSize = 11,
    this.textAlign = TextAlign.start,
  });

  final bool visible;
  final String text;
  final Color? baseColor;
  final Color glowColor;
  final double fontSize;
  final TextAlign textAlign;

  @override
  State<MixingNote> createState() => _MixingNoteState();
}

class _MixingNoteState extends State<MixingNote> with TickerProviderStateMixin {
  // Mismos tiempos y curvas que MixingNote.kt / LikeBurst.kt en Mochy Music.
  static const Duration _appearDuration = Duration(milliseconds: 320);
  static const Duration _disappearDuration = Duration(milliseconds: 460);
  static const Duration _sweepDuration = Duration(milliseconds: 2400);
  static const Duration _restDuration = Duration(milliseconds: 800);
  static const Curve _sweepCurve = Cubic(0.37, 0.0, 0.63, 1.0);
  static const double _headStart = -0.25;
  static const double _headEnd = 1.25;
  static const double _glowReach = 13.0;
  static const double _glowLift = 0.8;
  static const double _glowGrow = 0.05;

  late final AnimationController _visibility = AnimationController(
    vsync: this,
    duration: _appearDuration,
    reverseDuration: _disappearDuration,
    value: widget.visible ? 1.0 : 0.0,
  );

  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: _sweepDuration,
  );

  bool _resting = false;
  int _loopGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _startSweepLoop();
  }

  @override
  void didUpdateWidget(MixingNote oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      if (widget.visible) {
        _visibility.forward();
        _startSweepLoop();
      } else {
        _visibility.reverse();
        _stopSweepLoop();
      }
    }
  }

  Future<void> _startSweepLoop() async {
    final gen = ++_loopGeneration;
    while (mounted && gen == _loopGeneration && widget.visible) {
      _resting = false;
      _sweep.value = 0.0;
      try {
        await _sweep.animateTo(1.0, curve: _sweepCurve).orCancel;
      } on TickerCanceled {
        return;
      }
      if (!mounted || gen != _loopGeneration || !widget.visible) return;
      _resting = true;
      await Future<void>.delayed(_restDuration);
    }
  }

  void _stopSweepLoop() {
    _loopGeneration++;
    _sweep.stop();
  }

  @override
  void dispose() {
    _loopGeneration++;
    _visibility.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.baseColor ?? Colors.white.withValues(alpha: 0.45);
    final style = TextStyle(
      fontSize: widget.fontSize,
      height: 13.0 / 11.0,
      fontWeight: FontWeight.w500,
      color: base,
    );

    return AnimatedBuilder(
      animation: Listenable.merge([_visibility, _sweep]),
      builder: (context, _) {
        final shown = _visibility.value;
        if (shown <= 0.001) return const SizedBox.shrink();

        final headFraction = _resting
            ? _headEnd
            : _headStart + (_headEnd - _headStart) * _sweep.value;
        final blurSigma = ((1.0 - shown) * 2.5).clamp(0.0, 3.0);

        Widget content = _SweepingLetters(
          text: widget.text,
          style: style,
          baseColor: base,
          glowColor: widget.glowColor,
          headFraction: headFraction,
          glowReach: _glowReach,
          glowLift: _glowLift,
          glowGrow: _glowGrow,
        );

        if (blurSigma > 0.15) {
          content = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blurSigma,
              sigmaY: blurSigma,
            ),
            child: content,
          );
        }

        return Opacity(
          opacity: shown.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -(1.0 - shown) * 4.0),
            child: content,
          ),
        );
      },
    );
  }
}

class _SweepingLetters extends StatelessWidget {
  const _SweepingLetters({
    required this.text,
    required this.style,
    required this.baseColor,
    required this.glowColor,
    required this.headFraction,
    required this.glowReach,
    required this.glowLift,
    required this.glowGrow,
  });

  final String text;
  final TextStyle style;
  final Color baseColor;
  final Color glowColor;
  final double headFraction;
  final double glowReach;
  final double glowLift;
  final double glowGrow;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MixingLettersPainter(
        text: text,
        style: style,
        baseColor: baseColor,
        glowColor: glowColor,
        headFraction: headFraction,
        glowReach: glowReach,
        glowLift: glowLift,
        glowGrow: glowGrow,
        textDirection: Directionality.of(context),
      ),
      size: _measureSize(text, style, Directionality.of(context)),
    );
  }

  static Size _measureSize(
    String text,
    TextStyle style,
    TextDirection direction,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      maxLines: 1,
    )..layout();
    return tp.size;
  }
}

class _MixingLettersPainter extends CustomPainter {
  _MixingLettersPainter({
    required this.text,
    required this.style,
    required this.baseColor,
    required this.glowColor,
    required this.headFraction,
    required this.glowReach,
    required this.glowLift,
    required this.glowGrow,
    required this.textDirection,
  });

  final String text;
  final TextStyle style;
  final Color baseColor;
  final Color glowColor;
  final double headFraction;
  final double glowReach;
  final double glowLift;
  final double glowGrow;
  final TextDirection textDirection;

  static final Map<String, _MeasuredLine> _lineCache = {};

  _MeasuredLine _measure() {
    final key =
        '$text|${style.fontSize}|${style.fontWeight}|${textDirection.index}';
    final hit = _lineCache[key];
    if (hit != null) return hit;

    final whole = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      maxLines: 1,
    )..layout();

    final letters = <_MeasuredLetter>[];
    final chars = text.runes.toList();
    var offset = 0;
    for (final rune in chars) {
      final ch = String.fromCharCode(rune);
      final len = ch.length;
      if (ch.trim().isNotEmpty) {
        final boxes = whole.getBoxesForSelection(
          TextSelection(baseOffset: offset, extentOffset: offset + len),
        );
        final left = boxes.isNotEmpty ? boxes.first.left : 0.0;
        final charTp = TextPainter(
          text: TextSpan(text: ch, style: style),
          textDirection: textDirection,
          maxLines: 1,
        )..layout();
        letters.add(
          _MeasuredLetter(
            char: ch,
            left: left,
            width: charTp.width,
            height: charTp.height,
          ),
        );
      }
      offset += len;
    }
    final measured = _MeasuredLine(width: whole.width, letters: letters);
    if (_lineCache.length > 16) _lineCache.clear();
    _lineCache[key] = measured;
    return measured;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final measured = _measure();
    final headX = headFraction * measured.width;
    for (final letter in measured.letters) {
      final center = letter.left + letter.width / 2.0;
      final distance = (center - headX) / glowReach;
      final glow = math.exp(-distance * distance);
      final grow = 1.0 + glowGrow * glow;
      final color = Color.lerp(baseColor, glowColor, glow)!;

      final tp = TextPainter(
        text: TextSpan(
          text: letter.char,
          style: style.copyWith(
            color: color,
            shadows: glow > 0.03
                ? [
                    Shadow(
                      color: glowColor.withValues(alpha: 0.75 * glow),
                      blurRadius: 4.0,
                    ),
                  ]
                : null,
          ),
        ),
        textDirection: textDirection,
        maxLines: 1,
      )..layout();

      canvas.save();
      canvas.translate(letter.left, -glowLift * glow);
      canvas.translate(letter.width / 2.0, letter.height);
      canvas.scale(grow, grow);
      canvas.translate(-letter.width / 2.0, -letter.height);
      tp.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MixingLettersPainter old) =>
      old.text != text ||
      old.baseColor != baseColor ||
      old.glowColor != glowColor ||
      old.headFraction != headFraction ||
      old.style.fontSize != style.fontSize;
}

class _MeasuredLine {
  const _MeasuredLine({required this.width, required this.letters});

  final double width;
  final List<_MeasuredLetter> letters;
}

class _MeasuredLetter {
  const _MeasuredLetter({
    required this.char,
    required this.left,
    required this.width,
    required this.height,
  });

  final String char;
  final double left;
  final double width;
  final double height;
}

/// Envuelve [MixingNote] escuchando un [ValueListenable<bool>] para no
/// reconstruir el resto del reproductor cuando empieza o acaba la mezcla.
class MixingNoteBanner extends StatelessWidget {
  const MixingNoteBanner({
    super.key,
    required this.isMixing,
    this.baseColor,
    this.glowColor = Colors.white,
    this.fontSize = 11,
    this.padding = const EdgeInsets.only(bottom: 2),
  });

  final ValueListenable<bool> isMixing;
  final Color? baseColor;
  final Color glowColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: isMixing,
      builder: (context, mixing, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: mixing ? padding : EdgeInsets.zero,
            child: RepaintBoundary(
              child: MixingNote(
                visible: mixing,
                baseColor: baseColor,
                glowColor: glowColor,
                fontSize: fontSize,
              ),
            ),
          ),
        );
      },
    );
  }
}
