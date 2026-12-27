import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/mixing_note.dart';
import 'style_common.dart';

/// Tema "Tocadiscos" (`TURNTABLE`) copiado de Mochy Music:
/// - Disco de vinilo gigante asomando por el borde izquierdo (`diameter = 1.406w`,
///   `center = (0.162w, 0.703w)`) que gira al reproducir.
/// - Etiqueta central con la carátula y texto configurable.
/// - Brazo articulado desde la esquina superior derecha (`pivot = (0.895w, 0.125w)`)
///   que sigue la canción y se puede arrastrar para hacer seek.
/// - 4 píldoras translúcidas a la derecha (`TurntablePills`), menú chevron y
///   título/artista abajo con el indicador "Mezclando…" encima.
class TurntablePlayerStyle extends StatefulWidget {
  const TurntablePlayerStyle({
    super.key,
    required this.song,
    required this.artworkBytes,
    required this.colors,
    required this.callbacks,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final ExtractedArtworkColors colors;
  final PlayerStyleCallbacks callbacks;

  @override
  State<TurntablePlayerStyle> createState() => _TurntablePlayerStyleState();
}

class _TurntablePlayerStyleState extends State<TurntablePlayerStyle>
    with SingleTickerProviderStateMixin {
  static const double _spinDegPerSec = 26.0;

  late final AnimationController _spinController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  );

  double _angleRad = 0;
  DateTime? _lastTick;
  bool _isPlaying = false;
  StreamSubscription<bool>? _playingSub;

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      final player = context.read<HomeController>().audioService.player;
      _isPlaying = player.playing;
      _playingSub = player.playingStream.listen((playing) {
        if (!mounted) return;
        _isPlaying = playing;
        _syncSpin();
      });
      _spinController.addListener(_onSpinTick);
      _syncSpin();
    }
  }

  void _syncSpin() {
    if (_isPlaying && !widget.callbacks.preview) {
      _lastTick = DateTime.now();
      if (!_spinController.isAnimating) _spinController.repeat();
    } else {
      _spinController.stop();
      _lastTick = null;
    }
  }

  void _onSpinTick() {
    final now = DateTime.now();
    final prev = _lastTick;
    _lastTick = now;
    if (prev == null) return;
    final dt = now.difference(prev).inMicroseconds / 1000000.0;
    _angleRad = (_angleRad + (_spinDegPerSec * math.pi / 180.0) * dt) %
        (2 * math.pi);
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    _spinController.dispose();
    super.dispose();
  }

  String _discLabelText(DiscLabelMode mode) {
    final artist = widget.song.artist?.trim() ?? '';
    return switch (mode) {
      DiscLabelMode.songName => widget.song.title,
      DiscLabelMode.artist => artist,
      DiscLabelMode.songAndArtist => [
        widget.song.title,
        if (artist.isNotEmpty) artist,
      ].join(' · '),
      DiscLabelMode.none => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final themeCtrl = context.watch<ThemeController>();
    final padding = MediaQuery.paddingOf(context);
    final preview = widget.callbacks.preview;
    final discLabel = _discLabelText(themeCtrl.discLabelMode);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Fondo atenuado como en Mochy (`TurntableDim = black @ 0.58`).
        MochyBackdrop(
          colors: widget.colors,
          style: FlagshipBackgroundStyle.coverGradient,
          animate: false,
          dimOpacity: 0.58,
        ),
        // Escenario del disco + brazo en la parte superior.
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final stageW = math.min(w, h * 0.72);
              final stageLeft = (w - stageW) / 2;

              return Stack(
                children: [
                  Positioned(
                    left: stageLeft,
                    top: padding.top + 8,
                    width: stageW,
                    height: stageW * 1.42,
                    child: _TurntableStage(
                      song: widget.song,
                      artworkBytes: widget.artworkBytes,
                      labelText: discLabel,
                      spinListenable: _spinController,
                      angleProvider: () => _angleRad,
                      preview: preview,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        // Botón superior discreto para cerrar o cambiar vista.
        Positioned(
          top: padding.top + 8,
          left: 12,
          child: IconButton(
            tooltip: 'Cerrar',
            color: Colors.white70,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
            onPressed: preview ? null : widget.callbacks.onClose,
          ),
        ),
        // Controles inferiores idénticos a `TurntableControls.kt`:
        // 4 píldoras apiladas a la derecha, chevron + título/Mezclando abajo.
        Positioned(
          left: 24,
          right: 24,
          bottom: padding.bottom + 26,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TurntablePills(song: widget.song, preview: preview),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  StyleMenuButton(
                    callbacks: widget.callbacks,
                    size: 43,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    icon: Icons.keyboard_arrow_up_rounded,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: preview ? null : widget.callbacks.onOpenDetails,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!preview)
                            MixingNoteBanner(
                              isMixing: home.isCrossfadingListenable,
                            ),
                          Text(
                            widget.song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 21,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.song.artist?.trim().isNotEmpty == true
                                ? widget.song.artist!
                                : 'Artista desconocido',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TurntableStage extends StatefulWidget {
  const _TurntableStage({
    required this.song,
    required this.artworkBytes,
    required this.labelText,
    required this.spinListenable,
    required this.angleProvider,
    required this.preview,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final String labelText;
  final Listenable spinListenable;
  final double Function() angleProvider;
  final bool preview;

  @override
  State<_TurntableStage> createState() => _TurntableStageState();
}

class _TurntableStageState extends State<_TurntableStage> {
  // Geometría exacta de `DiscCover.kt` (`PlayerCoverStyle.TURNTABLE`) y `TurntableArm.kt`.
  static const double _diameterFrac = 1.406;
  static const double _centerXFrac = 0.162;
  static const double _centerYFrac = 0.703;
  static const double _artFrac = 0.526;
  static const double _pivotXFrac = 0.895;
  static const double _pivotYFrac = 0.125;
  static const double _armLength = 0.58;
  static const double _headAlong = 0.135;
  static const double _headBendDeg = 22.0;

  late final double _startDeg = _tubeDegreesFor(0.94);
  late final double _endDeg = _tubeDegreesFor(_artFrac + 0.075);

  bool _dragging = false;
  double? _dragDeg;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _lastHapticBucket = -1;
  final List<StreamSubscription<Object?>> _subs = [];

  static double _hypot(double x, double y) => math.sqrt(x * x + y * y);

  double _tubeDegreesFor(double fraction) {
    const vx = _centerXFrac - _pivotXFrac;
    const vy = _centerYFrac - _pivotYFrac;
    final v = _hypot(vx, vy);
    final r = fraction * (_diameterFrac / 2.0);
    final bend = _headBendDeg * math.pi / 180.0;
    final reach = _hypot(
      _armLength + _headAlong * math.cos(bend),
      _headAlong * math.sin(bend),
    );
    final stylusDeg =
        math.atan2(_headAlong * math.sin(bend), _armLength + _headAlong * math.cos(bend)) *
        180.0 /
        math.pi;
    final cosVal = ((reach * reach + v * v - r * r) / (2.0 * reach * v)).clamp(
      -1.0,
      1.0,
    );
    final turn = math.acos(cosVal) * 180.0 / math.pi;
    return math.atan2(vy, vx) * 180.0 / math.pi - turn - stylusDeg;
  }

  @override
  void initState() {
    super.initState();
    if (!widget.preview) {
      final player = context.read<HomeController>().audioService.player;
      _position = player.position;
      _duration = player.duration ?? Duration.zero;
      _subs
        ..add(
          player.positionStream.listen((p) {
            if (mounted && !_dragging) setState(() => _position = p);
          }),
        )
        ..add(
          player.durationStream.listen((d) {
            if (mounted) setState(() => _duration = d ?? Duration.zero);
          }),
        );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  double get _currentArmDeg {
    if (_dragging && _dragDeg != null) return _dragDeg!;
    final totalMs = _duration.inMilliseconds;
    if (totalMs <= 0) return _startDeg;
    final frac = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    return _startDeg + (_endDeg - _startDeg) * frac;
  }

  double _fractionForDeg(double deg) {
    final span = _endDeg - _startDeg;
    if (span.abs() < 1e-4) return 0;
    return ((deg - _startDeg) / span).clamp(0.0, 1.0);
  }

  void _onDragStart(DragStartDetails details, double w) {
    if (widget.preview || _duration <= Duration.zero) return;
    HapticFeedback.selectionClick();
    setState(() {
      _dragging = true;
      _dragDeg = _currentArmDeg;
      _lastHapticBucket = -1;
    });
  }

  void _onDragUpdate(DragUpdateDetails details, double w) {
    if (!_dragging || _duration <= Duration.zero) return;
    final pivot = Offset(w * _pivotXFrac, w * _pivotYFrac);
    final local = details.localPosition - pivot;
    final deg = math.atan2(local.dy, local.dx) * 180.0 / math.pi;
    final clamped = deg
        .clamp(math.min(_startDeg, _endDeg), math.max(_startDeg, _endDeg))
        .toDouble();
    final frac = _fractionForDeg(clamped);
    final targetMs = (frac * _duration.inMilliseconds).round();
    final bucket = targetMs ~/ 10000;
    if (bucket != _lastHapticBucket) {
      if (_lastHapticBucket >= 0) HapticFeedback.selectionClick();
      _lastHapticBucket = bucket;
    }
    setState(() {
      _dragDeg = clamped;
      _position = Duration(milliseconds: targetMs);
    });
  }

  Future<void> _onDragEnd() async {
    if (!_dragging) return;
    final target = _position;
    setState(() {
      _dragging = false;
      _dragDeg = null;
    });
    await context.read<HomeController>().audioService.seek(target);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final discDiameter = w * _diameterFrac;
        final discCenter = Offset(w * _centerXFrac, w * _centerYFrac);
        final artDiameter = discDiameter * _artFrac;
        final armDeg = _currentArmDeg;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanStart: widget.preview ? null : (d) => _onDragStart(d, w),
          onPanUpdate: widget.preview ? null : (d) => _onDragUpdate(d, w),
          onPanEnd: widget.preview ? null : (_) => _onDragEnd(),
          onPanCancel: widget.preview ? null : () => _onDragEnd(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Base / losa del brazo en la esquina superior derecha.
              Positioned(
                left: w * _pivotXFrac - 24,
                top: w * _pivotYFrac - 24,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1F1F23),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                ),
              ),
              // Disco de vinilo giratorio con carátula central.
              Positioned(
                left: discCenter.dx - discDiameter / 2,
                top: discCenter.dy - discDiameter / 2,
                width: discDiameter,
                height: discDiameter,
                child: AnimatedBuilder(
                  animation: widget.spinListenable,
                  builder: (context, child) {
                    return Transform.rotate(
                      angle: widget.angleProvider(),
                      child: child,
                    );
                  },
                  child: _VinylRecord(
                    size: discDiameter,
                    artSize: artDiameter,
                    artworkBytes: widget.artworkBytes,
                    labelText: widget.labelText,
                  ),
                ),
              ),
              // Brazo del tocadiscos.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _TonearmPainter(
                      w: w,
                      pivotFrac: const Offset(_pivotXFrac, _pivotYFrac),
                      armLengthFrac: _armLength,
                      headAlongFrac: _headAlong,
                      headBendDeg: _headBendDeg,
                      angleDeg: armDeg,
                      lifted: _dragging,
                    ),
                  ),
                ),
              ),
              // Indicador de tiempo al arrastrar el brazo.
              if (_dragging && _duration > Duration.zero)
                Positioned(
                  right: 12,
                  top: w * _pivotYFrac + 42,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      '${formatStyleDuration(_position)} / ${formatStyleDuration(_duration)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _VinylRecord extends StatelessWidget {
  const _VinylRecord({
    required this.size,
    required this.artSize,
    required this.artworkBytes,
    required this.labelText,
  });

  final double size;
  final double artSize;
  final Uint8List? artworkBytes;
  final String labelText;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0B0B0D),
        border: Border.all(color: const Color(0xFF2A2830), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _VinylGroovesPainter(),
          ),
          // Etiqueta central con carátula y aro central.
          Container(
            width: artSize,
            height: artSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF27303B),
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.6),
                width: 2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (artworkBytes != null)
                  Image.memory(
                    artworkBytes!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  )
                else
                  const Icon(
                    Icons.music_note_rounded,
                    color: Colors.white38,
                    size: 48,
                  ),
                if (labelText.isNotEmpty)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      color: Colors.black.withValues(alpha: 0.45),
                      child: Text(
                        labelText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Agujero central metálico del vinilo.
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF151518),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylGroovesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.width / 2;

    // Brillo diagonal especular del vinilo.
    final sheen = Paint()
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.09),
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.06),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.16, 0.36, 0.68, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, maxR * 0.98, sheen);

    // Surcos concéntricos.
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.055);
    for (var frac = 0.56; frac <= 0.96; frac += 0.028) {
      canvas.drawCircle(center, maxR * frac, groove);
    }
  }

  @override
  bool shouldRepaint(_VinylGroovesPainter oldDelegate) => false;
}

class _TonearmPainter extends CustomPainter {
  _TonearmPainter({
    required this.w,
    required this.pivotFrac,
    required this.armLengthFrac,
    required this.headAlongFrac,
    required this.headBendDeg,
    required this.angleDeg,
    required this.lifted,
  });

  final double w;
  final Offset pivotFrac;
  final double armLengthFrac;
  final double headAlongFrac;
  final double headBendDeg;
  final double angleDeg;
  final bool lifted;

  @override
  void paint(Canvas canvas, Size size) {
    final pivot = Offset(w * pivotFrac.dx, w * pivotFrac.dy);
    final rad = angleDeg * math.pi / 180.0;
    final bend = headBendDeg * math.pi / 180.0;
    final elbow = pivot +
        Offset(
          math.cos(rad) * w * armLengthFrac,
          math.sin(rad) * w * armLengthFrac,
        );
    final tip = elbow +
        Offset(
          math.cos(rad + bend) * w * headAlongFrac,
          math.sin(rad + bend) * w * headAlongFrac,
        );

    final shadowOffset = lifted ? const Offset(4, 14) : const Offset(2, 6);
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: lifted ? 0.35 : 0.45)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final shadowPath = Path()
      ..moveTo(pivot.dx + shadowOffset.dx, pivot.dy + shadowOffset.dy)
      ..lineTo(elbow.dx + shadowOffset.dx, elbow.dy + shadowOffset.dy)
      ..lineTo(tip.dx + shadowOffset.dx, tip.dy + shadowOffset.dy);
    canvas.drawPath(shadowPath, shadowPaint);

    // Tubo metálico del brazo.
    final armPaint = Paint()
      ..color = const Color(0xFFD6D6DC)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final armPath = Path()
      ..moveTo(pivot.dx, pivot.dy)
      ..lineTo(elbow.dx, elbow.dy)
      ..lineTo(tip.dx, tip.dy);
    canvas.drawPath(armPath, armPaint);

    // Contrapeso detrás del pivote.
    final tail = pivot - Offset(math.cos(rad) * 20, math.sin(rad) * 20);
    canvas.drawLine(
      pivot,
      tail,
      Paint()
        ..color = const Color(0xFF9A9AA4)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );

    // Pivote superior.
    canvas.drawCircle(pivot, 12, Paint()..color = const Color(0xFF34343C));
    canvas.drawCircle(pivot, 5, Paint()..color = const Color(0xFFE5E5EA));

    // Portacápsula / cabezal en la punta.
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(rad + bend);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-18, -6, 22, 12),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF222228),
    );
    canvas.drawCircle(
      const Offset(2, 0),
      2.5,
      Paint()..color = lifted ? const Color(0xFFFF6B57) : Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TonearmPainter old) =>
      old.angleDeg != angleDeg || old.lifted != lifted || old.w != w;
}
