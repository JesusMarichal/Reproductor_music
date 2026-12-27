import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';

/// Acciones comunes que todos los temas de Mochy Music pueden invocar desde
/// sus botones o menú.
class PlayerStyleCallbacks {
  const PlayerStyleCallbacks({
    required this.onClose,
    required this.onOpenQueue,
    required this.onOpenDetails,
    required this.onAddToPlaylist,
    required this.onOpenMoreSheet,
    required this.onOpenStyleSelector,
    this.onOpenLyrics,
    this.preview = false,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenDetails;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onOpenMoreSheet;
  final VoidCallback onOpenStyleSelector;
  final VoidCallback? onOpenLyrics;
  final bool preview;
}

/// Colores extraídos de la carátula para alimentar tanto el fondo ambiental
/// (4 tonos que fluyen como en `AmbientBackdrop.kt`) como [StyleTones].
@immutable
class ExtractedArtworkColors {
  const ExtractedArtworkColors({
    required this.dominantTint,
    required this.seed,
    required this.tones,
    required this.pools,
  });

  final Color dominantTint;
  final Color seed;
  final StyleTones tones;
  final List<Color> pools;

  static final ExtractedArtworkColors fallback = ExtractedArtworkColors(
    dominantTint: const Color(0xFF2B2B2B),
    seed: const Color(0xFF5A5A62),
    tones: StyleTones.fromSeed(const Color(0xFF5A5A62)),
    pools: const [
      Color(0xFF1F1F24),
      Color(0xFF3A3540),
      Color(0xFF262A36),
      Color(0xFF423036),
    ],
  );
}

/// Extrae una paleta rica de 4 colores y el tinte dominante desde los bytes de
/// la carátula, usando una caché LRU ligera para no recalcular en cada frame.
class ArtworkPaletteExtractor {
  static final Map<String, ExtractedArtworkColors> _cache = {};

  static ExtractedArtworkColors? peek(String key) => _cache[key];

  static Future<ExtractedArtworkColors> extract(
    String key,
    Uint8List? bytes,
  ) async {
    final cached = _cache[key];
    if (cached != null) return cached;
    if (bytes == null) return ExtractedArtworkColors.fallback;

    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      if (data == null) return ExtractedArtworkColors.fallback;

      const buckets = 24;
      final weights = List<double>.filled(buckets, 0);
      final sats = List<double>.filled(buckets, 0);
      final pixels = <(double hue, double weight, Color color)>[];
      var colorful = 0.0;
      var count = 0;

      // También muestreamos los 4 cuadrantes para el fondo ambiental de Mochy.
      final qSums = List<List<double>>.generate(4, (_) => [0, 0, 0, 0]);
      const side = 24;

      for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
        final r = data.getUint8(i);
        final g = data.getUint8(i + 1);
        final b = data.getUint8(i + 2);
        final pxIdx = i ~/ 4;
        final x = pxIdx % side;
        final y = pxIdx ~/ side;
        final q = (x >= side ~/ 2 ? 1 : 0) + (y >= side ~/ 2 ? 2 : 0);
        qSums[q][0] += r;
        qSums[q][1] += g;
        qSums[q][2] += b;
        qSums[q][3] += 1;

        final color = Color.fromARGB(255, r, g, b);
        final hsl = HSLColor.fromColor(color);
        count++;
        final chroma = hsl.saturation * (1 - (2 * hsl.lightness - 1).abs());
        if (chroma < 0.05) continue;
        final weight = chroma * chroma;
        final bucket = (hsl.hue / (360 / buckets)).floor() % buckets;
        weights[bucket] += weight;
        sats[bucket] += hsl.saturation * weight;
        colorful += chroma;
        pixels.add((hsl.hue, weight, color));
      }

      final pools = <Color>[];
      for (final q in qSums) {
        final n = q[3] > 0 ? q[3] : 1.0;
        final raw = Color.fromARGB(
          255,
          (q[0] / n).round(),
          (q[1] / n).round(),
          (q[2] / n).round(),
        );
        final hsl = HSLColor.fromColor(raw);
        pools.add(
          hsl
              .withLightness(hsl.lightness.clamp(0.14, 0.34))
              .withSaturation((hsl.saturation * 1.15).clamp(0.15, 0.72))
              .toColor(),
        );
      }

      final colorfulness = count == 0 ? 0.0 : colorful / count;
      Color tint;
      Color seed;
      if (colorfulness < 0.02) {
        tint = const Color(0xFF262626);
        seed = const Color(0xFF555558);
      } else {
        var best = 0;
        var bestScore = -1.0;
        for (var b = 0; b < buckets; b++) {
          final score =
              weights[b] * 2 +
              weights[(b + 1) % buckets] +
              weights[(b - 1 + buckets) % buckets];
          if (score > bestScore) {
            bestScore = score;
            best = b;
          }
        }
        const span = 360 / buckets;
        final center = (best + 0.5) * span;
        double x = 0, y = 0;
        for (final (hue, weight, _) in pixels) {
          var delta = (hue - center).abs() % 360;
          if (delta > 180) delta = 360 - delta;
          if (delta > span * 1.5) continue;
          final rad = hue * math.pi / 180;
          x += math.cos(rad) * weight;
          y += math.sin(rad) * weight;
        }
        final hue = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
        final saturation = weights[best] > 0 ? sats[best] / weights[best] : 0.5;
        tint = HSLColor.fromAHSL(
          1,
          hue,
          saturation.clamp(0.35, 0.75) * (colorfulness < 0.06 ? 0.6 : 1),
          0.15,
        ).toColor();
        seed = HSLColor.fromAHSL(
          1,
          hue,
          saturation.clamp(0.25, 0.8),
          0.45,
        ).toColor();
      }

      final result = ExtractedArtworkColors(
        dominantTint: tint,
        seed: seed,
        tones: StyleTones.fromSeed(seed),
        pools: pools,
      );
      if (_cache.length > 24) _cache.clear();
      _cache[key] = result;
      return result;
    } catch (_) {
      return ExtractedArtworkColors.fallback;
    }
  }
}

/// Fondo animado multi-color estilo `AmbientBackdrop.kt` de Mochy Music,
/// compatible también con los modos sólido y degradados.
class MochyBackdrop extends StatefulWidget {
  const MochyBackdrop({
    super.key,
    required this.colors,
    required this.style,
    this.animate = true,
    this.dimOpacity = 0.0,
  });

  final ExtractedArtworkColors colors;
  final FlagshipBackgroundStyle style;
  final bool animate;
  final double dimOpacity;

  @override
  State<MochyBackdrop> createState() => _MochyBackdropState();
}

class _MochyBackdropState extends State<MochyBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 28),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate && widget.style == FlagshipBackgroundStyle.ambient) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(MochyBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldAnimate =
        widget.animate && widget.style == FlagshipBackgroundStyle.ambient;
    if (shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!shouldAnimate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    switch (widget.style) {
      case FlagshipBackgroundStyle.solid:
        child = ColoredBox(color: widget.colors.dominantTint);
        break;
      case FlagshipBackgroundStyle.darkGradient:
        child = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(widget.colors.dominantTint, Colors.black, 0.35)!,
                Colors.black,
              ],
            ),
          ),
        );
        break;
      case FlagshipBackgroundStyle.coverGradient:
        child = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                widget.colors.dominantTint,
                Color.lerp(widget.colors.dominantTint, Colors.black, 0.65)!,
              ],
            ),
          ),
        );
        break;
      case FlagshipBackgroundStyle.ambient:
        child = AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _AmbientPoolsPainter(
              colors: widget.colors,
              phase: _controller.value * 2 * math.pi,
            ),
            child: const SizedBox.expand(),
          ),
        );
        break;
    }

    if (widget.dimOpacity > 0) {
      child = Stack(
        fit: StackFit.expand,
        children: [
          child,
          ColoredBox(color: Colors.black.withValues(alpha: widget.dimOpacity)),
        ],
      );
    }

    return AnimatedSwitcher(
      duration: AppDuration.slow,
      child: KeyedSubtree(
        key: ValueKey(
          '${widget.colors.dominantTint.toARGB32()}_${widget.style}',
        ),
        child: child,
      ),
    );
  }
}

class _AmbientPoolsPainter extends CustomPainter {
  _AmbientPoolsPainter({required this.colors, required this.phase});

  final ExtractedArtworkColors colors;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final deep = Color.lerp(colors.dominantTint, Colors.black, 0.55)!;
    canvas.drawRect(rect, Paint()..color = deep);

    final radius = size.longestSide * 0.68;
    for (var i = 0; i < colors.pools.length; i++) {
      final pool = colors.pools[i];
      final cx =
          size.width *
          (0.22 + 0.56 * (i % 2) + 0.16 * math.sin(phase * (i + 1) + i * 1.7));
      final cy =
          size.height *
          (0.22 +
              0.24 * (i / 2.0) +
              0.12 * math.cos(phase * (i + 1.5) + i * 0.9));
      final center = Offset(cx, cy);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [pool.withValues(alpha: 0.72), pool.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    // Ligero oscurecimiento inferior para legibilidad de controles.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.45, 1.0],
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.42)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_AmbientPoolsPainter old) =>
      old.phase != phase || old.colors != colors;
}

/// Las 4 píldoras translúcidas características de Mochy Music en Tocadiscos y
/// Poster (`TurntablePills` en `TurntableControls.kt`: Me gusta, Anterior,
/// Play/Pausa, Siguiente).
class TurntablePills extends StatelessWidget {
  const TurntablePills({
    super.key,
    required this.song,
    this.horizontal = false,
    this.preview = false,
  });

  final Song song;
  final bool horizontal;
  final bool preview;

  static const double pillWidth = 59;
  static const double pillHeight = 42;
  static const double pillGap = 11;

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final player = home.audioService.player;
    final liked = home.isFavorite(song.id);

    final pills = <Widget>[
      _TurntablePill(
        tooltip: liked ? 'Quitar de Me gusta' : 'Me gusta',
        onTap: preview ? null : () => home.toggleFavoriteById(song.id),
        child: Icon(
          liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: liked ? Colors.white : Colors.white.withValues(alpha: 0.85),
          size: 22,
        ),
      ),
      _TurntablePill(
        tooltip: 'Anterior',
        onTap: preview ? null : home.previous,
        child: const Icon(
          Icons.skip_previous_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
      StreamBuilder<PlayerState>(
        stream: player.playerStateStream,
        initialData: player.playerState,
        builder: (context, snap) {
          final playing = snap.data?.playing ?? false;
          return _TurntablePill(
            tooltip: playing ? 'Pausar' : 'Reproducir',
            onTap: preview ? null : home.togglePlayPause,
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 26,
            ),
          );
        },
      ),
      _TurntablePill(
        tooltip: 'Siguiente',
        onTap: preview ? null : home.next,
        child: const Icon(
          Icons.skip_next_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
    ];

    if (horizontal) {
      return Wrap(spacing: pillGap, runSpacing: pillGap, children: pills);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < pills.length; i++) ...[
          if (i > 0) const SizedBox(height: pillGap),
          pills[i],
        ],
      ],
    );
  }
}

class _TurntablePill extends StatelessWidget {
  const _TurntablePill({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.09),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: TurntablePills.pillWidth,
            height: TurntablePills.pillHeight,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Tres botones circulares de transporte usados por Timeline, Escenario de
/// letras y Reloj grande (`TransportCircles` en `StyleKit.kt` de Mochy).
class StyleTransportCircles extends StatelessWidget {
  const StyleTransportCircles({
    super.key,
    required this.tones,
    this.size = 34,
    this.spacing = 10,
    this.vertical = false,
    this.preview = false,
  });

  final StyleTones tones;
  final double size;
  final double spacing;
  final bool vertical;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final player = home.audioService.player;

    final buttons = <Widget>[
      _StyleCircleButton(
        size: size,
        color: tones.chip,
        onTap: preview ? null : home.previous,
        child: Icon(
          Icons.skip_previous_rounded,
          size: size * 0.54,
          color: tones.ink,
        ),
      ),
      StreamBuilder<bool>(
        stream: player.playingStream,
        initialData: player.playing,
        builder: (context, snap) {
          final playing = snap.data ?? false;
          return _StyleCircleButton(
            size: size,
            color: tones.chip,
            onTap: preview ? null : home.togglePlayPause,
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: size * 0.56,
              color: tones.ink,
            ),
          );
        },
      ),
      _StyleCircleButton(
        size: size,
        color: tones.chip,
        onTap: preview ? null : home.next,
        child: Icon(
          Icons.skip_next_rounded,
          size: size * 0.54,
          color: tones.ink,
        ),
      ),
    ];

    if (vertical) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            buttons[i],
          ],
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          buttons[i],
        ],
      ],
    );
  }
}

class _StyleCircleButton extends StatelessWidget {
  const _StyleCircleButton({
    required this.size,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final double size;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: child),
        ),
      ),
    );
  }
}

/// Botón circular de menú (`•••` o chevron) que despliega las acciones del
/// tema (Cola, Guardar, Detalles, Aleatorio, Repetir, Estilos del reproductor,
/// Girar cuando aplica).
class StyleMenuButton extends StatelessWidget {
  const StyleMenuButton({
    super.key,
    required this.callbacks,
    this.size = 40,
    this.fillColor,
    this.iconColor = Colors.white,
    this.icon = Icons.more_horiz_rounded,
    this.showRotate = false,
  });

  final PlayerStyleCallbacks callbacks;
  final double size;
  final Color? fillColor;
  final Color iconColor;
  final IconData icon;
  final bool showRotate;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fillColor ?? Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: callbacks.preview
            ? null
            : () => openSheet(context, callbacks, showRotate: showRotate),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: iconColor, size: size * 0.54),
        ),
      ),
    );
  }

  static void openSheet(
    BuildContext context,
    PlayerStyleCallbacks callbacks, {
    bool showRotate = false,
  }) {
    final home = context.read<HomeController>();
    final themeCtrl = context.read<ThemeController>();
    final player = home.audioService.player;
    final shuffle = player.shuffleModeEnabled;
    final repeat = player.loopMode;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Estilos del reproductor'),
              subtitle: Text(themeCtrl.playerStyle.displayName),
              onTap: () {
                Navigator.pop(sheetContext);
                callbacks.onOpenStyleSelector();
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: const Text('A continuación (Cola)'),
              onTap: () {
                Navigator.pop(sheetContext);
                callbacks.onOpenQueue();
              },
            ),
            if (showRotate)
              ListTile(
                leading: const Icon(Icons.screen_rotation_rounded),
                title: const Text('Girar disposición'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  themeCtrl.setBedsideTilesTurned(
                    !themeCtrl.bedsideTilesTurned,
                  );
                },
              ),
            ListTile(
              leading: Icon(
                Icons.shuffle_rounded,
                color: shuffle ? sheetContext.colors.primary : null,
              ),
              title: Text(shuffle ? 'Aleatorio activado' : 'Aleatorio'),
              onTap: () {
                Navigator.pop(sheetContext);
                home.toggleShuffle();
              },
            ),
            ListTile(
              leading: Icon(
                repeat == LoopMode.one
                    ? Icons.repeat_one_rounded
                    : Icons.repeat_rounded,
                color: repeat != LoopMode.off
                    ? sheetContext.colors.primary
                    : null,
              ),
              title: Text(switch (repeat) {
                LoopMode.off => 'Repetir: desactivado',
                LoopMode.all => 'Repetir toda la cola',
                LoopMode.one => 'Repetir canción actual',
              }),
              onTap: () {
                Navigator.pop(sheetContext);
                home.cycleRepeatMode();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Guardar en una lista'),
              onTap: () {
                Navigator.pop(sheetContext);
                callbacks.onAddToPlaylist();
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Detalles de la canción'),
              onTap: () {
                Navigator.pop(sheetContext);
                callbacks.onOpenDetails();
              },
            ),
            ListTile(
              leading: const Icon(Icons.keyboard_arrow_down_rounded),
              title: const Text('Cerrar reproductor'),
              onTap: () {
                Navigator.pop(sheetContext);
                callbacks.onClose();
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

/// Formatea una duración como `m:ss` (o `h:mm:ss` si supera la hora).
String formatStyleDuration(Duration d) {
  final total = d.isNegative ? Duration.zero : d;
  final h = total.inHours;
  final m = total.inMinutes.remainder(60);
  final s = total.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}
