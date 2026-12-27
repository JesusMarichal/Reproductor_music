import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/mixing_note.dart';
import '../../widgets/player_seekbar.dart';
import 'bedside_styles.dart';
import 'ipod_style.dart';
import 'poster_timeline_lyrics_styles.dart';
import 'style_common.dart';
import 'turntable_style.dart';
import 'video_style.dart';

/// Renderiza cualquiera de los temas alternativos de Mochy Music (o una vista
/// previa fiel del tema Flagship para las tarjetas del selector).
class PlayerStyleRenderer extends StatelessWidget {
  const PlayerStyleRenderer({
    super.key,
    required this.style,
    required this.song,
    required this.artworkBytes,
    required this.colors,
    required this.callbacks,
    this.flagshipBuilder,
  });

  final PlayerStyle style;
  final Song song;
  final Uint8List? artworkBytes;
  final ExtractedArtworkColors colors;
  final PlayerStyleCallbacks callbacks;

  /// Constructor del reproductor Flagship en vivo (lo aporta `PlayerView`).
  final WidgetBuilder? flagshipBuilder;

  @override
  Widget build(BuildContext context) {
    switch (style) {
      case PlayerStyle.flagship:
        if (!callbacks.preview && flagshipBuilder != null) {
          return flagshipBuilder!(context);
        }
        return _FlagshipPreviewCard(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
        );
      case PlayerStyle.turntable:
        return TurntablePlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.video:
        return VideoPlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.ipod:
        return IpodPlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          callbacks: callbacks,
        );
      case PlayerStyle.bedsideTiles:
        return BedsideTilesPlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.bedside:
        return BedsideClockPlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.poster:
        return PosterPlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.timeline:
        return TimelinePlayerStyle(
          song: song,
          artworkBytes: artworkBytes,
          colors: colors,
          callbacks: callbacks,
        );
      case PlayerStyle.lyrics:
        return LyricsStagePlayerStyle(
          song: song,
          colors: colors,
          callbacks: callbacks,
        );
    }
  }
}

/// Tarjeta de previsualización de Flagship dentro del selector de estilos.
class _FlagshipPreviewCard extends StatelessWidget {
  const _FlagshipPreviewCard({
    required this.song,
    required this.artworkBytes,
    required this.colors,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final ExtractedArtworkColors colors;

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final themeCtrl = context.watch<ThemeController>();
    final padding = MediaQuery.paddingOf(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        MochyBackdrop(
          colors: colors,
          style: themeCtrl.flagshipBgStyle,
          animate: false,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            padding.top + 42,
            24,
            padding.bottom + 38,
          ),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.white.withValues(alpha: 0.08),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: artworkBytes != null
                          ? Image.memory(
                              artworkBytes!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            )
                          : const Icon(
                              Icons.music_note_rounded,
                              size: 72,
                              color: Colors.white38,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MixingNoteBanner(isMixing: home.isCrossfadingListenable),
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      song.artist?.trim().isNotEmpty == true
                          ? song.artist!
                          : 'Artista desconocido',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodyLarge?.copyWith(
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PlayerSeekBar(
                player: home.audioService.player,
                onSeek: (_) async {},
                minimal: true,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: const [
                  Icon(Icons.shuffle_rounded, color: Colors.white60, size: 24),
                  Icon(
                    Icons.skip_previous_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.white,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.black,
                      size: 38,
                    ),
                  ),
                  Icon(Icons.skip_next_rounded, color: Colors.white, size: 38),
                  Icon(Icons.repeat_rounded, color: Colors.white60, size: 24),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
