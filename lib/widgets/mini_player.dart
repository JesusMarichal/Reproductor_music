import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../controllers/home_controller.dart';
import '../models/song.dart';
import '../services/artwork_cache.dart';
import '../services/crossfade_player.dart';
import '../theme/app_theme.dart';
import '../views/player_view.dart';
import 'mixing_note.dart';
import 'scrolling_text.dart';
import 'song_artwork.dart';

/// Mini reproductor fijo sobre la barra de pestañas.
///
/// Se monta una sola vez en el shell de la app (no una copia por vista), así
/// que sobrevive al cambio de pestaña y no puede desincronizarse consigo
/// mismo.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
    final song = controller.currentSong;
    final colors = context.colors;

    return AnimatedSize(
      duration: AppDuration.medium,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: song == null
          ? const SizedBox(width: double.infinity)
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _openPlayer(context),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Row(
                    children: [
                      Hero(
                        tag: 'artwork-${song.id}',
                        flightShuttleBuilder: artworkFlightShuttle(song),
                        child: _CurrentArtwork(
                          key: ValueKey(ArtworkCache.keyOf(song)),
                          song: song,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MixingNoteBanner(
                              isMixing: controller.isCrossfadingListenable,
                              baseColor: colors.textTertiary,
                              glowColor: colors.primary,
                              fontSize: 10,
                            ),
                            ScrollingText(
                              text: song.title,
                              style: context.texts.titleSmall!,
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              song.artist?.trim().isNotEmpty == true
                                  ? song.artist!
                                  : 'Artista desconocido',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.bodySmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _PlayPause(player: controller.audioService.player),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  void _openPlayer(BuildContext context) {
    final home = context.read<HomeController>();
    if (PlayerView.isOpen || home.playerViewOpen) return;
    home.playerViewOpen = true;
    final navigator = Navigator.of(context);

    navigator.push(buildPlayerRoute()).then((_) {
      home.playerViewOpen = false;
    });
  }
}

/// Carátula de la pista en curso.
///
/// Usa los mismos bytes en caché que el reproductor a pantalla completa: así
/// el Hero vuela entre dos imágenes idénticas y, al cambiar de pista, la
/// carátula se actualiza (el `QueryArtworkWidget` con `keepOldArtwork` se
/// quedaba con la de la canción anterior o con el marcador vacío).
class _CurrentArtwork extends StatelessWidget {
  const _CurrentArtwork({super.key, required this.song});

  final Song song;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    final cache = ArtworkCache.instance;
    // Ya resuelta (lo normal: HomeController la precarga al cambiar de
    // pista): se pinta sin pasar por un FutureBuilder.
    if (cache.contains(song)) return _image(cache.peek(song));
    return FutureBuilder<Uint8List?>(
      future: cache.load(song),
      builder: (context, snapshot) => _image(snapshot.data),
    );
  }

  Widget _image(Uint8List? bytes) {
    if (bytes == null) return SongArtwork(song: song, size: _size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Image.memory(
        bytes,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
    );
  }
}

class _PlayPause extends StatelessWidget {
  const _PlayPause({required this.player});

  final CrossfadePlayer player;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final playing = state?.playing ?? false;
        final waiting =
            state?.processingState == ProcessingState.loading ||
            state?.processingState == ProcessingState.buffering;

        return SizedBox.square(
          dimension: 48,
          child: IconButton(
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            iconSize: 30,
            tooltip: playing ? 'Pausar' : 'Reproducir',
            color: colors.primary,
            onPressed: waiting
                ? null
                : () => context.read<HomeController>().togglePlayPause(),
          ),
        );
      },
    );
  }
}
