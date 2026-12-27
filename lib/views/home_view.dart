import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/home_controller.dart';
import '../models/song.dart';
import '../theme/app_theme.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/music_loader.dart';
import '../widgets/now_playing_indicator.dart';
import '../widgets/song_artwork.dart';
import '../widgets/mochy_motion.dart';
import 'player_view.dart';

/// Formatea milisegundos como `m:ss`. Compartido por varias vistas.
String formatDuration(int? ms) {
  if (ms == null || ms <= 0) return '';
  final totalSeconds = (ms / 1000).round();
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.onDiscover,
    required this.onProfile,
    required this.onDownloads,
  });

  final VoidCallback onDiscover;
  final VoidCallback onProfile;
  final VoidCallback onDownloads;

  @override
  State<HomeView> createState() => HomeViewState();
}

class HomeViewState extends State<HomeView> with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  final _seen = <String>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<HomeController>().loadSongs();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<HomeController>();

    if (controller.isLoading) {
      return const Center(child: MusicLoader());
    }

    if (!controller.permissionGranted) {
      return _emptyHome(
        controller,
        AppEmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Sin acceso a tu música',
          message:
              'Kiss Music necesita permiso para leer los archivos de audio '
              'del dispositivo. Puedes concederlo desde los ajustes del sistema.',
          actionLabel: 'Conceder permiso',
          onAction: controller.loadSongs,
        ),
      );
    }

    if (controller.songs.isEmpty) {
      return _emptyHome(
        controller,
        AppEmptyState(
          icon: Icons.library_music_outlined,
          title: 'Todavía no tienes canciones',
          message: 'Añade música a tu dispositivo para verla en tu biblioteca.',
          actionLabel: 'Actualizar biblioteca',
          onAction: controller.loadSongs,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: controller.loadSongs,
      child: Scrollbar(
        controller: _scrollController,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: MochyReveal(
                animate: _seen.add('hero'),
                child: _HomeHero(
                  song: controller.currentSong ?? controller.songs.first,
                  controller: controller,
                  onDiscover: widget.onDiscover,
                  onProfile: widget.onProfile,
                  onDownloads: widget.onDownloads,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: MochyReveal(
                animate: _seen.add('shelf'),
                order: 1,
                child: _HomeShelf(
                  title: 'Para ti',
                  songs: controller.songs.take(10).toList(),
                  controller: controller,
                ),
              ),
            ),
            if (controller.favorites.isNotEmpty)
              SliverToBoxAdapter(
                child: MochyReveal(
                  animate: _seen.add('favorites'),
                  order: 2,
                  child: _HomeShelf(
                    title: 'Tus favoritas',
                    songs: controller.songs
                        .where((song) => controller.isFavorite(song.id))
                        .take(10)
                        .toList(),
                    controller: controller,
                  ),
                ),
              ),
            SliverToBoxAdapter(child: _LibraryHeader(controller: controller)),
            SliverList.builder(
              itemCount: controller.songs.length,
              itemBuilder: (context, index) => MochyReveal(
                key: ValueKey('home-song-${controller.songs[index].id}'),
                animate: _seen.add('song-${controller.songs[index].id}'),
                order: index % 5,
                child: _SongTile(
                  song: controller.songs[index],
                  index: index,
                  controller: controller,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
          ],
        ),
      ),
    );
  }

  Widget _emptyHome(HomeController controller, Widget message) {
    return RefreshIndicator(
      onRefresh: controller.loadSongs,
      child: ListView(
        children: [
          _HomeHero(
            song: null,
            controller: controller,
            onDiscover: widget.onDiscover,
            onProfile: widget.onProfile,
            onDownloads: widget.onDownloads,
          ),
          message,
        ],
      ),
    );
  }
}

class _HomeHero extends StatelessWidget {
  const _HomeHero({
    required this.song,
    required this.controller,
    required this.onDiscover,
    required this.onProfile,
    required this.onDownloads,
  });

  final Song? song;
  final HomeController controller;
  final VoidCallback onDiscover;
  final VoidCallback onProfile;
  final VoidCallback onDownloads;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.maxWidth.clamp(320.0, 600.0);
      return SizedBox(
        height: 390,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (song != null)
              Align(
                alignment: Alignment.topCenter,
                child: Opacity(
                  opacity: 0.7,
                  child: SongArtwork(song: song!, size: side, radius: 0),
                ),
              )
            else
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF3F2028),
                      Color(0xFF181719),
                      Colors.black,
                    ],
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.38, 0.77, 1],
                  colors: [
                    Color(0x66000000),
                    Color(0x11000000),
                    Color(0xDD000000),
                    Colors.black,
                  ],
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 10,
              left: 24,
              right: 24,
              child: Row(
                children: [
                  Image.asset('assets/kiss_lips.png', width: 38, height: 38),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Descargas',
                    color: Colors.white,
                    onPressed: onDownloads,
                    icon: const Icon(Icons.download_rounded),
                  ),
                  IconButton(
                    tooltip: 'Perfil',
                    color: Colors.white,
                    onPressed: onProfile,
                    icon: const Icon(Icons.person_outline_rounded),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 28,
              right: 28,
              bottom: 30,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TU MÚSICA, A TU MANERA',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    song?.title ?? 'Tu música empieza aquí',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 29,
                      height: 1.08,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    song?.artist ?? 'Descubre música y crea tu biblioteca',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 17),
                  Row(
                    children: [
                      if (song != null)
                        MochyPress(
                          onTap: () {
                            final index = controller.songs.indexWhere(
                              (item) => item.id == song!.id,
                            );
                            if (index >= 0) controller.playAt(index);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Escuchar',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.black,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (song != null) const SizedBox(width: 12),
                      TextButton(
                        onPressed: onDiscover,
                        child: const Text(
                          'Descubrir',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _HomeShelf extends StatelessWidget {
  const _HomeShelf({
    required this.title,
    required this.songs,
    required this.controller,
  });

  final String title;
  final List<Song> songs;
  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, size: 22),
              ],
            ),
          ),
          SizedBox(
            height: 205,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: songs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final song = songs[index];
                return MochyPress(
                  onTap: () {
                    final songIndex = controller.songs.indexWhere(
                      (item) => item.id == song.id,
                    );
                    if (songIndex >= 0) controller.playAt(songIndex);
                  },
                  child: SizedBox(
                    width: 146,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SongArtwork(song: song, size: 146, radius: 25),
                        const SizedBox(height: 8),
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          song.artist ?? 'Artista desconocido',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.colors.textTertiary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Cabecera de la biblioteca: recuento y acciones rápidas.
class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = controller.songs.length;
    final shuffleOn = controller.audioService.player.shuffleModeEnabled;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tu biblioteca', style: context.texts.headlineSmall),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  count == 1 ? '1 canción' : '$count canciones',
                  style: context.texts.bodySmall?.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.shuffle_rounded),
            tooltip: shuffleOn
                ? 'Desactivar aleatorio'
                : 'Reproducir aleatorio',
            isSelected: shuffleOn,
            color: shuffleOn ? colors.primary : colors.textSecondary,
            onPressed: () async {
              await controller.toggleShuffle();
              if (controller.currentIndex == -1 &&
                  controller.songs.isNotEmpty) {
                await controller.playAt(0);
              }
            },
          ),
          const SizedBox(width: AppSpacing.xs),
          FilledButton.icon(
            onPressed: () => controller.playAt(0),
            icon: const Icon(Icons.play_arrow_rounded, size: 20),
            label: const Text('Reproducir'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            ),
          ),
        ],
      ),
    );
  }
}

class _SongTile extends StatelessWidget {
  const _SongTile({
    required this.song,
    required this.index,
    required this.controller,
  });

  final Song song;
  final int index;
  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isCurrent = index == controller.currentIndex;
    final isPlaying = isCurrent && controller.audioService.player.playing;
    final isFavorite = controller.isFavorite(song.id);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => _onTap(context),
          onLongPress: () => _showOptions(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                SongArtwork(song: song, size: 52, radius: 26),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleSmall?.copyWith(
                          color: isCurrent
                              ? colors.primary
                              : colors.textPrimary,
                        ),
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
                // Ancho reservado para que la fila no salte al empezar a sonar.
                SizedBox(
                  width: 44,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: isPlaying
                        ? NowPlayingIndicator(
                            isPlaying: true,
                            barWidth: 2.5,
                            minHeight: 4,
                            maxHeight: 14,
                            color: colors.primary,
                          )
                        : Text(
                            formatDuration(song.duration),
                            style: context.texts.bodySmall?.copyWith(
                              color: colors.textTertiary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                  ),
                ),
                if (isFavorite)
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.sm),
                    child: Icon(
                      Icons.favorite_rounded,
                      size: 16,
                      color: colors.primary,
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.more_vert_rounded),
                  iconSize: 20,
                  tooltip: 'Opciones',
                  color: colors.textTertiary,
                  onPressed: () => _showOptions(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onTap(BuildContext context) async {
    final isSame = index == controller.currentIndex;
    final playing = controller.audioService.player.playing;

    // Con el reproductor a pantalla completa abierto, tocar la pista actual no
    // debe pausarla: sólo cambiamos de canción si es otra.
    if (PlayerView.isOpen || controller.playerViewOpen) {
      if (!isSame) {
        await controller.playAt(index);
      } else if (!playing) {
        await controller.togglePlayPause();
      }
      return;
    }

    if (isSame) {
      await controller.togglePlayPause();
    } else {
      await controller.playAt(index);
    }
  }

  void _showOptions(BuildContext context) {
    final isFavorite = controller.isFavorite(song.id);

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Row(
                children: [
                  SongArtwork(song: song, size: 56, radius: 28),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          song.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: sheetContext.texts.titleSmall,
                        ),
                        Text(
                          song.artist ?? 'Artista desconocido',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sheetContext.texts.bodySmall?.copyWith(
                            color: sheetContext.colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: sheetContext.colors.border),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Reproducir'),
              onTap: () {
                Navigator.pop(sheetContext);
                controller.playAt(index);
              },
            ),
            ListTile(
              leading: Icon(
                isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isFavorite ? sheetContext.colors.primary : null,
              ),
              title: Text(
                isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                controller.toggleFavoriteById(song.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline_rounded),
              title: const Text('Renombrar'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showRenameDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Eliminar canción'),
              onTap: () {
                Navigator.pop(sheetContext);
                _confirmDelete(context);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar canción'),
        content: Text('¿Eliminar "${song.title}" del dispositivo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final deleted = await controller.deleteSong(song);
      if (!context.mounted || deleted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se eliminó la canción.')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar la canción.')),
      );
    }
  }

  void _showRenameDialog(BuildContext context) {
    final textController = TextEditingController(text: song.title);

    showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Renombrar canción'),
        content: TextField(
          controller: textController,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Título'),
          onSubmitted: (_) => Navigator.pop(dialogContext, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ).then((confirmed) {
      final newTitle = textController.text.trim();
      if (confirmed == true && newTitle.isNotEmpty && newTitle != song.title) {
        controller.renameSong(song.id, newTitle);
      }
      textController.dispose();
    });
  }
}
