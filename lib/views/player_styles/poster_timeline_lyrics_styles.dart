import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../widgets/mixing_note.dart';
import '../lyrics_view.dart';
import 'style_common.dart';

/// Tema "Poster" (`POSTER`) copiado de Mochy Music:
/// - Portada recortada en un gran círculo asomando desde arriba a la izquierda
///   (`center = (0.13w, 0.06w)`, `radius = 1.14w`) con sombra suave y borde
///   sombreado.
/// - Opcionalmente un visualizador de barras alrededor del arco del círculo.
/// - Título gigante tipográfico en negrita abajo, créditos (artista + título +
///   "Mezclando…"), 4 píldoras `TurntablePills` a la derecha y menú arriba.
class PosterPlayerStyle extends StatefulWidget {
  const PosterPlayerStyle({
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
  State<PosterPlayerStyle> createState() => _PosterPlayerStyleState();
}

class _PosterPlayerStyleState extends State<PosterPlayerStyle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _vizController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  StreamSubscription<bool>? _playingSub;

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      final player = context.read<HomeController>().audioService.player;
      if (player.playing) _vizController.repeat();
      _playingSub = player.playingStream.listen((playing) {
        if (!mounted) return;
        if (playing) {
          if (!_vizController.isAnimating) _vizController.repeat();
        } else {
          _vizController.stop();
        }
      });
    }
  }

  @override
  void dispose() {
    _playingSub?.cancel();
    _vizController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final themeCtrl = context.watch<ThemeController>();
    final padding = MediaQuery.paddingOf(context);
    final preview = widget.callbacks.preview;
    final showViz = themeCtrl.posterVisualizer;
    final tones = widget.colors.tones;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final landscape = w > h;
        final posterW = landscape ? math.min(h, w * 0.45) : w;

        return Stack(
          fit: StackFit.expand,
          children: [
            MochyBackdrop(
              colors: widget.colors,
              style: FlagshipBackgroundStyle.coverGradient,
              animate: !preview,
            ),
            // Portada en círculo gigante desde la esquina superior izquierda.
            Positioned(
              top: 0,
              left: 0,
              width: landscape ? posterW : w,
              height: landscape ? h : posterW * 1.24,
              child: CustomPaint(
                painter: _PosterCircleShadowPainter(
                  center: landscape
                      ? Offset(0.04 * posterW, 0.30 * posterW)
                      : Offset(0.13 * posterW, 0.06 * posterW),
                  radius: (landscape ? 0.953 : 1.14) * posterW,
                ),
                child: ClipPath(
                  clipper: _CircleCoverClipper(
                    center: landscape
                        ? Offset(0.04 * posterW, 0.30 * posterW)
                        : Offset(0.13 * posterW, 0.06 * posterW),
                    radius: (landscape ? 0.953 : 1.14) * posterW,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.artworkBytes != null)
                        Image.memory(
                          widget.artworkBytes!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      else
                        Container(
                          color: Colors.white.withValues(alpha: 0.08),
                          child: const Icon(
                            Icons.music_note_rounded,
                            size: 88,
                            color: Colors.white38,
                          ),
                        ),
                      // Borde sombreado radial para dar relieve al disco.
                      CustomPaint(
                        painter: _CircleRimShadePainter(
                          center: landscape
                              ? Offset(0.04 * posterW, 0.30 * posterW)
                              : Offset(0.13 * posterW, 0.06 * posterW),
                          radius: (landscape ? 0.953 : 1.14) * posterW,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Visualizador opcional alrededor del borde de la portada.
            if (showViz)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _vizController,
                    builder: (context, _) => CustomPaint(
                      painter: _PosterRimVisualizerPainter(
                        center: landscape
                            ? Offset(0.04 * posterW, 0.30 * posterW)
                            : Offset(0.13 * posterW, 0.06 * posterW),
                        radius: (landscape ? 0.953 : 1.14) * posterW,
                        phase: _vizController.value * 2 * math.pi,
                        color: tones.ink.withValues(alpha: 0.8),
                        landscape: landscape,
                      ),
                    ),
                  ),
                ),
              ),
            // Bloque tipográfico gigante + créditos abajo.
            Positioned(
              left: landscape ? math.max(posterW * 1.08, w * 0.5) + 12 : 28,
              right: landscape ? 24 + padding.right : 22 + 59 + 16,
              top: landscape
                  ? padding.top + 68
                  : math.min(posterW * 1.24, h * 0.58) + (showViz ? 44 : 12),
              bottom: padding.bottom + 32,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        widget.song.title,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: tones.ink,
                          fontSize: (w * 0.11).clamp(30.0, 52.0),
                          fontWeight: FontWeight.w800,
                          height: 1.03,
                          letterSpacing: -1.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!preview)
                    MixingNoteBanner(
                      isMixing: home.isCrossfadingListenable,
                      baseColor: tones.inkSoft,
                    ),
                  Text(
                    widget.song.artist?.trim().isNotEmpty == true
                        ? widget.song.artist!
                        : 'Artista desconocido',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tones.inkSoft,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tones.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            // Píldoras de control a la derecha (abajo en retrato, arriba en apaisado).
            if (!landscape)
              Positioned(
                right: 22,
                bottom: padding.bottom + 32,
                child: TurntablePills(song: widget.song, preview: preview),
              ),
            // Menú arriba a la derecha.
            Positioned(
              top: padding.top + 14,
              right: 22,
              child: StyleMenuButton(
                callbacks: widget.callbacks,
                size: 43,
                fillColor: Colors.white.withValues(alpha: 0.1),
                icon: Icons.more_horiz_rounded,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CircleCoverClipper extends CustomClipper<Path> {
  _CircleCoverClipper({required this.center, required this.radius});
  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_CircleCoverClipper old) =>
      old.center != center || old.radius != radius;
}

class _PosterCircleShadowPainter extends CustomPainter {
  _PosterCircleShadowPainter({required this.center, required this.radius});
  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final shadowCenter = center + const Offset(0, 10);
    final shadowRadius = radius * 1.06;
    canvas.drawCircle(
      shadowCenter,
      shadowRadius,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                Colors.black.withValues(alpha: 0.24),
                Colors.transparent,
              ],
              stops: const [0.88, 1.0],
            ).createShader(
              Rect.fromCircle(center: shadowCenter, radius: shadowRadius),
            ),
    );
  }

  @override
  bool shouldRepaint(_PosterCircleShadowPainter old) =>
      old.center != center || old.radius != radius;
}

class _CircleRimShadePainter extends CustomPainter {
  _CircleRimShadePainter({required this.center, required this.radius});
  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.28)],
          stops: const [0.82, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_CircleRimShadePainter old) =>
      old.center != center || old.radius != radius;
}

class _PosterRimVisualizerPainter extends CustomPainter {
  _PosterRimVisualizerPainter({
    required this.center,
    required this.radius,
    required this.phase,
    required this.color,
    required this.landscape,
  });

  final Offset center;
  final double radius;
  final double phase;
  final Color color;
  final bool landscape;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 28;
    final startAngle = landscape ? -0.45 : 0.35;
    final sweep = landscape ? 0.95 : 1.05;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < bars; i++) {
      final t = i / (bars - 1);
      final angle = startAngle + sweep * t;
      final wave = 0.5 + 0.5 * math.sin(phase * 2 + i * 0.7);
      final barLen = 6.0 + 22.0 * wave;
      final r0 = radius + 6;
      final r1 = r0 + barLen;
      final p0 = center + Offset(math.cos(angle) * r0, math.sin(angle) * r0);
      final p1 = center + Offset(math.cos(angle) * r1, math.sin(angle) * r1);
      canvas.drawLine(p0, p1, paint);
    }
  }

  @override
  bool shouldRepaint(_PosterRimVisualizerPainter old) =>
      old.phase != phase || old.radius != radius || old.center != center;
}

/// Base compartida para "Timeline" (`TIMELINE`) y "Escenario de letras" (`LYRICS`)
/// de Mochy Music: pantalla dividida en dos tonos suaves extraídos de la
/// carátula (reproducido / restante), con los tiempos gigantes cabalgando la
/// línea del cabezal y los 3 botones circulares de transporte abajo.
class _SplitTimelineBase extends StatefulWidget {
  const _SplitTimelineBase({
    required this.song,
    required this.tones,
    required this.callbacks,
    required this.topReserve,
    required this.headerBuilder,
  });

  final Song song;
  final StyleTones tones;
  final PlayerStyleCallbacks callbacks;
  final double topReserve;
  final Widget Function(BuildContext context) headerBuilder;

  @override
  State<_SplitTimelineBase> createState() => _SplitTimelineBaseState();
}

class _SplitTimelineBaseState extends State<_SplitTimelineBase> {
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  final List<StreamSubscription<Object?>> _subs = [];

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      final player = context.read<HomeController>().audioService.player;
      _position = player.position;
      _duration = player.duration ?? Duration.zero;
      _subs
        ..add(
          player.positionStream.listen((p) {
            if (mounted) setState(() => _position = p);
          }),
        )
        ..add(
          player.durationStream.listen((d) {
            if (mounted) setState(() => _duration = d ?? Duration.zero);
          }),
        );
    } else if (widget.song.duration != null) {
      _duration = Duration(milliseconds: widget.song.duration!);
      _position = Duration(
        milliseconds: (widget.song.duration! * 0.36).round(),
      );
    } else {
      _duration = const Duration(minutes: 3, seconds: 24);
      _position = const Duration(minutes: 1, seconds: 14);
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final fraction = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final tones = widget.tones;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final timeSize = (w * 0.175).clamp(48.0, 88.0);
        final timeHeight = timeSize * 1.05;
        final topBound = padding.top + widget.topReserve + timeHeight;
        final bottomBound = (h - padding.bottom - 92 - timeHeight).clamp(
          topBound,
          h,
        );
        final lineY = topBound + (bottomBound - topBound) * fraction;
        final splitFrac = h > 0 ? (lineY / h).clamp(0.0, 1.0) : 0.5;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          // Tocar o arrastrar verticalmente ajusta el progreso sobre la línea.
          onVerticalDragUpdate: widget.callbacks.preview
              ? null
              : (d) {
                  final usable = (bottomBound - topBound).clamp(1.0, h);
                  final f = ((d.localPosition.dy - topBound) / usable).clamp(
                    0.0,
                    1.0,
                  );
                  setState(() {
                    _position = Duration(milliseconds: (f * totalMs).round());
                  });
                },
          onVerticalDragEnd: widget.callbacks.preview
              ? null
              : (_) =>
                    context.read<HomeController>().audioService.seek(_position),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _SplitTonePainter(
                  tones: tones,
                  splitFraction: splitFrac,
                ),
              ),
              // Tiempo transcurrido arriba de la línea divisoria.
              Positioned(
                left: 24 + padding.left,
                top: lineY - timeHeight - 2,
                child: Text(
                  formatStyleDuration(_position),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    color: tones.ink,
                    fontSize: timeSize,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    letterSpacing: -2.0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              // Duración total debajo de la línea divisoria.
              Positioned(
                left: 24 + padding.left,
                top: lineY + 4,
                child: Text(
                  formatStyleDuration(_duration),
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    color: tones.ink.withValues(alpha: 0.78),
                    fontSize: timeSize,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    letterSpacing: -2.0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              // Cabecera específica (Timeline vs Escenario de letras).
              widget.headerBuilder(context),
              // Botón de menú arriba a la derecha.
              Positioned(
                top: padding.top + 20,
                right: 22 + padding.right,
                child: StyleMenuButton(
                  callbacks: widget.callbacks,
                  size: 36,
                  fillColor: tones.chip,
                  iconColor: tones.ink,
                ),
              ),
              // Tres botones circulares de transporte abajo al centro.
              Positioned(
                left: 0,
                right: 0,
                bottom: padding.bottom + 32,
                child: Center(
                  child: StyleTransportCircles(
                    tones: tones,
                    size: 38,
                    spacing: 12,
                    preview: widget.callbacks.preview,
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

class _SplitTonePainter extends CustomPainter {
  _SplitTonePainter({required this.tones, required this.splitFraction});

  final StyleTones tones;
  final double splitFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final splitY = size.height * splitFraction;
    final topRect = Rect.fromLTWH(0, 0, size.width, splitY);
    final bottomRect = Rect.fromLTWH(
      0,
      splitY,
      size.width,
      size.height - splitY,
    );

    canvas.drawRect(topRect, Paint()..color = tones.played);
    canvas.drawRect(bottomRect, Paint()..color = tones.remaining);

    // Luz suave radial y viñeta inferior idéntica a `shadedTone` de Mochy.
    final full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.7, -0.9),
          radius: 1.3,
          colors: [Colors.white.withValues(alpha: 0.10), Colors.transparent],
        ).createShader(full),
    );
    canvas.drawRect(
      full,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.55, 1.0],
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.16)],
        ).createShader(full),
    );
  }

  @override
  bool shouldRepaint(_SplitTonePainter old) =>
      old.splitFraction != splitFraction || old.tones != tones;
}

/// Tema "Timeline" (`TIMELINE`) copiado de Mochy Music.
class TimelinePlayerStyle extends StatelessWidget {
  const TimelinePlayerStyle({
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
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final padding = MediaQuery.paddingOf(context);
    final tones = colors.tones;
    const iconSize = 58.0;

    return _SplitTimelineBase(
      song: song,
      tones: tones,
      callbacks: callbacks,
      topReserve: 20 + iconSize + 14,
      headerBuilder: (context) => Positioned(
        left: 22 + padding.left,
        right: 72 + padding.right,
        top: padding.top + 20,
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(iconSize * 0.26),
              child: Container(
                width: iconSize,
                height: iconSize,
                color: Colors.white.withValues(alpha: 0.08),
                child: artworkBytes != null
                    ? Image.memory(
                        artworkBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : Icon(
                        Icons.music_note_rounded,
                        color: tones.inkSoft,
                        size: 28,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: callbacks.preview ? null : callbacks.onOpenDetails,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!callbacks.preview)
                      MixingNoteBanner(
                        isMixing: home.isCrossfadingListenable,
                        baseColor: tones.inkSoft,
                      ),
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tones.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      song.artist?.trim().isNotEmpty == true
                          ? song.artist!
                          : 'Artista desconocido',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tones.inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tema "Escenario de letras" (`LYRICS`) copiado de Mochy Music.
class LyricsStagePlayerStyle extends StatelessWidget {
  const LyricsStagePlayerStyle({
    super.key,
    required this.song,
    required this.colors,
    required this.callbacks,
  });

  final Song song;
  final ExtractedArtworkColors colors;
  final PlayerStyleCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final padding = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final tones = colors.tones;
    final stageHeight = size.height * 0.28;

    return _SplitTimelineBase(
      song: song,
      tones: tones,
      callbacks: callbacks,
      topReserve: 18 + stageHeight + 8,
      headerBuilder: (context) => Positioned(
        left: 24 + padding.left,
        right: 68 + padding.right,
        top: padding.top + 18,
        height: stageHeight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: callbacks.preview ? null : callbacks.onOpenLyrics,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!callbacks.preview)
                MixingNoteBanner(
                  isMixing: home.isCrossfadingListenable,
                  baseColor: tones.inkSoft,
                ),
              Expanded(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: callbacks.preview
                      ? Text(
                          song.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            color: tones.ink.withValues(alpha: 0.9),
                            fontSize: (size.width * 0.105).clamp(30.0, 52.0),
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      : LyricsStageExcerpt(song: song, color: tones.ink),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                song.artist?.trim().isNotEmpty == true
                    ? song.artist!
                    : 'Artista desconocido',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tones.inkSoft,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
