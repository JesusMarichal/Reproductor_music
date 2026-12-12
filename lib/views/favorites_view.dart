import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/home_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/now_playing_indicator.dart';
import '../widgets/song_artwork.dart';
import 'home_view.dart' show formatDuration;

class FavoritesView extends StatelessWidget {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
    final favs = controller.favorites;
    final favoriteSongs = controller.songs
        .where((s) => s.id.isNotEmpty && favs.contains(s.id))
        .toList();

    if (favoriteSongs.isEmpty) {
      return const AppEmptyState(
        icon: Icons.favorite_border_rounded,
        title: 'Todavía no tienes favoritos',
        message: 'Marca una canción con el corazón y aparecerá aquí.',
      );
    }

    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
          child: Row(
            children: [
              Icon(Icons.favorite_rounded, color: colors.primary, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tus favoritos', style: context.texts.titleLarge),
                    Text(
                      '${favoriteSongs.length} canciones',
                      style: context.texts.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Reproducir favoritos',
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    controller.queueTitle = 'Música que te gustó';
                    await controller.audioService.setQueueFromSongs(
                      favoriteSongs,
                    );
                    await controller.audioService.playIndex(0);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          'Reproduciendo ${favoriteSongs.length} favoritos',
                        ),
                      ),
                    );
                  } catch (_) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Error al reproducir favoritos'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        for (final song in favoriteSongs)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () async {
                  final isSame = controller.currentSong?.id == song.id;
                  if (isSame) {
                    await controller.togglePlayPause();
                    return;
                  }
                  final startIndex = favoriteSongs.indexWhere(
                    (s) => s.id == song.id,
                  );
                  if (startIndex == -1) return;
                  try {
                    controller.queueTitle = 'Música que te gustó';
                    await controller.audioService.setQueueFromSongs(
                      favoriteSongs,
                    );
                    await controller.audioService.playIndex(startIndex);
                  } catch (_) {
                    if (song.uri != null) {
                      await controller.audioService.playUri(song.uri!);
                    }
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      SongArtwork(song: song, size: 52, radius: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.titleSmall?.copyWith(
                                color: controller.currentSong?.id == song.id
                                    ? colors.primary
                                    : colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${song.artist ?? 'Desconocido'}${(song.album != null && song.album!.isNotEmpty) ? ' • ${song.album}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.bodySmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatDuration(song.duration),
                        style: context.texts.bodySmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                      if (controller.currentSong?.id == song.id)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: StreamBuilder<bool>(
                            stream:
                                controller.audioService.player.playingStream,
                            initialData: controller.audioService.player.playing,
                            builder: (context, snap) => NowPlayingIndicator(
                              isPlaying: snap.data ?? false,
                              barWidth: 3,
                              minHeight: 3,
                              maxHeight: 12,
                              color: colors.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
