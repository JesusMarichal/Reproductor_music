import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/song.dart';
import '../../widgets/mixing_note.dart';
import '../../widgets/player_seekbar.dart';
import 'style_common.dart';

/// Tema "Video completo" (`VIDEO`) copiado de Mochy Music:
/// - Orientación horizontal (girado 90° en retrato).
/// - Fondo iluminado con los colores de la carátula + imagen a pantalla
///   completa (alternable entre zoom y completo).
/// - Toque para mostrar/ocultar controles (auto-ocultado a los 3.5 s).
/// - Doble toque a izquierda o derecha para retroceder/avanzar 10 s.
/// - Panel lateral de cola deslizable desde la derecha y barra superior con
///   título + indicador "Mezclando…".
class VideoPlayerStyle extends StatefulWidget {
  const VideoPlayerStyle({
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
  State<VideoPlayerStyle> createState() => _VideoPlayerStyleState();
}

class _VideoPlayerStyleState extends State<VideoPlayerStyle> {
  bool _controlsShown = true;
  Timer? _hideTimer;
  String? _seekFlashText;
  bool _seekFlashRight = true;
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      _scheduleAutoHide();
    }
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (!mounted) return;
      final playing = context.read<HomeController>().audioService.player.playing;
      if (playing) setState(() => _controlsShown = false);
    });
  }

  void _toggleControls() {
    if (widget.callbacks.preview) return;
    setState(() => _controlsShown = !_controlsShown);
    if (_controlsShown) _scheduleAutoHide();
  }

  Future<void> _seekBy(int seconds) async {
    if (widget.callbacks.preview) return;
    final home = context.read<HomeController>();
    final player = home.audioService.player;
    final dur = player.duration ?? Duration.zero;
    final target = player.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (dur > Duration.zero && target > dur ? dur : target);
    await home.audioService.seek(clamped);

    _flashTimer?.cancel();
    setState(() {
      _seekFlashRight = seconds > 0;
      _seekFlashText = seconds > 0 ? '+${seconds}s' : '${seconds}s';
    });
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekFlashText = null);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final themeCtrl = context.watch<ThemeController>();
    final preview = widget.callbacks.preview;
    final wholeFit = themeCtrl.videoWholeFit;
    final pools = widget.colors.pools;
    final leftColor = pools.isNotEmpty ? pools.first : Colors.black;
    final rightColor = pools.length > 1 ? pools.last : Colors.black;

    final stage = ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Luz ambiental izquierda/derecha de la carátula.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [leftColor, rightColor],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
              ),
              // Carátula visual a pantalla completa.
              if (widget.artworkBytes != null)
                Image.memory(
                  widget.artworkBytes!,
                  fit: wholeFit ? BoxFit.contain : BoxFit.cover,
                  gaplessPlayback: true,
                )
              else
                const Center(
                  child: Icon(
                    Icons.music_note_rounded,
                    color: Colors.white30,
                    size: 96,
                  ),
                ),
              // Nota sutil de video mode cuando controles ocultos.
              if (!preview && !_controlsShown)
                Positioned(
                  top: 22,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Modo visual · Toca para ver controles',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              // Capa de gestos: toque para controles, doble toque ±10s.
              if (!preview)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleControls,
                    onDoubleTapDown: (d) {
                      final rightSide = d.localPosition.dx >= w / 2;
                      _seekBy(rightSide ? 10 : -10);
                    },
                  ),
                ),
              // Flash de ±10s.
              if (_seekFlashText != null)
                Align(
                  alignment: _seekFlashRight
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _seekFlashText!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              // Controles superpuestos (auto-ocultables).
              IgnorePointer(
                ignoring: !_controlsShown || preview,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 260),
                  opacity: (_controlsShown || preview) ? 1.0 : 0.0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.3, 0.6, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.black.withValues(alpha: 0.15),
                          Colors.black.withValues(alpha: 0.15),
                          Colors.black.withValues(alpha: 0.68),
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: Column(
                        children: [
                          // Barra superior.
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Cerrar',
                                color: Colors.white,
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 30,
                                ),
                                onPressed: preview
                                    ? null
                                    : widget.callbacks.onClose,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (!preview)
                                      MixingNoteBanner(
                                        isMixing: home.isCrossfadingListenable,
                                      ),
                                    Text(
                                      widget.song.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      widget.song.artist?.trim().isNotEmpty ==
                                              true
                                          ? widget.song.artist!
                                          : 'Artista desconocido',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: wholeFit
                                    ? 'Ampliar para llenar'
                                    : 'Mostrar completo',
                                color: Colors.white,
                                icon: Icon(
                                  wholeFit
                                      ? Icons.fit_screen_rounded
                                      : Icons.fullscreen_rounded,
                                ),
                                onPressed: preview
                                    ? null
                                    : () => themeCtrl.setVideoWholeFit(
                                        !wholeFit,
                                      ),
                              ),
                              IconButton(
                                tooltip: 'Cola',
                                color: Colors.white,
                                icon: const Icon(Icons.queue_music_rounded),
                                onPressed: preview
                                    ? null
                                    : widget.callbacks.onOpenQueue,
                              ),
                              StyleMenuButton(
                                callbacks: widget.callbacks,
                                size: 36,
                              ),
                            ],
                          ),
                          const Spacer(),
                          // Controles centrales.
                          if (!preview)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  iconSize: 38,
                                  color: Colors.white,
                                  icon: const Icon(Icons.skip_previous_rounded),
                                  onPressed: home.previous,
                                ),
                                const SizedBox(width: 24),
                                StreamBuilder<bool>(
                                  stream: home.audioService.player.playingStream,
                                  initialData:
                                      home.audioService.player.playing,
                                  builder: (context, snap) {
                                    final playing = snap.data ?? false;
                                    return Container(
                                      width: 58,
                                      height: 58,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: IconButton(
                                        iconSize: 34,
                                        color: Colors.black,
                                        icon: Icon(
                                          playing
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                        ),
                                        onPressed: home.togglePlayPause,
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 24),
                                IconButton(
                                  iconSize: 38,
                                  color: Colors.white,
                                  icon: const Icon(Icons.skip_next_rounded),
                                  onPressed: home.next,
                                ),
                              ],
                            ),
                          const Spacer(),
                          // Seekbar inferior.
                          if (!preview)
                            PlayerSeekBar(
                              player: home.audioService.player,
                              onSeek: home.audioService.seek,
                              minimal: true,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    final isLandscape = MediaQuery.sizeOf(context).width >
        MediaQuery.sizeOf(context).height;
    if (!isLandscape) {
      return RotatedBox(quarterTurns: 1, child: stage);
    }
    return stage;
  }
}
