import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/home_controller.dart';
import '../../controllers/playlist_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../widgets/mixing_note.dart';
import '../../widgets/scrolling_text.dart';
import 'style_common.dart';

/// Tema "iPod" (`IPOD`) copiado de Mochy Music:
/// - Cuerpo clásico de iPod (Plateado / Negro / U2 / Negro puro).
/// - Pantalla superior con barra de título metálica, estado de reproducción e
///   indicador de batería.
/// - Vista `En reproducción` con carátula inclinada en perspectiva y reflejo,
///   título (con "Mezclando…"), artista, álbum y barra de progreso clásica.
/// - Menú navegable real (`Música`, `Canciones`, `Listas`, `Favoritos`,
///   `En reproducción`, `Aleatorio`) manejado con la Click Wheel táctil!
class IpodPlayerStyle extends StatefulWidget {
  const IpodPlayerStyle({
    super.key,
    required this.song,
    required this.artworkBytes,
    required this.callbacks,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final PlayerStyleCallbacks callbacks;

  @override
  State<IpodPlayerStyle> createState() => _IpodPlayerStyleState();
}

enum _IpodPage { root, music, songs, playlists, favorites, nowPlaying }

enum _IpodBarMode { progress, volume, scrub }

class _IpodMenuEntry {
  const _IpodMenuEntry({
    required this.label,
    required this.onActivate,
    this.hasArrow = true,
  });

  final String label;
  final VoidCallback onActivate;
  final bool hasArrow;
}

class _IpodPlayerStyleState extends State<IpodPlayerStyle> {
  final List<(_IpodPage, int)> _stack = [(_IpodPage.nowPlaying, 0)];
  _IpodBarMode _barMode = _IpodBarMode.progress;
  double _volume = 0.75;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration? _scrubPos;
  bool _playing = false;
  Timer? _barTimeout;
  final List<StreamSubscription<Object?>> _subs = [];

  _IpodPage get _currentPage => _stack.last.$1;
  int get _selectedIndex => _stack.last.$2;

  set _selectedIndex(int value) {
    _stack[_stack.length - 1] = (_currentPage, value);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      final player = context.read<HomeController>().audioService.player;
      _position = player.position;
      _duration = player.duration ?? Duration.zero;
      _playing = player.playing;
      _volume = player.volume.clamp(0.0, 1.0);
      _subs
        ..add(
          player.positionStream.listen((p) {
            if (mounted && _scrubPos == null) setState(() => _position = p);
          }),
        )
        ..add(
          player.durationStream.listen((d) {
            if (mounted) setState(() => _duration = d ?? Duration.zero);
          }),
        )
        ..add(
          player.playingStream.listen((p) {
            if (mounted) setState(() => _playing = p);
          }),
        );
    } else {
      _duration = Duration(milliseconds: widget.song.duration ?? 210000);
      _position = const Duration(minutes: 1, seconds: 12);
    }
  }

  @override
  void dispose() {
    _barTimeout?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _scheduleBarReset() {
    _barTimeout?.cancel();
    _barTimeout = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() {
        _barMode = _IpodBarMode.progress;
        _scrubPos = null;
      });
    });
  }

  List<_IpodMenuEntry> _entriesFor(_IpodPage page) {
    final home = context.read<HomeController>();
    final playlistCtrl = context.read<PlaylistController>();
    switch (page) {
      case _IpodPage.root:
        return [
          _IpodMenuEntry(
            label: 'Música',
            onActivate: () => _push(_IpodPage.music),
          ),
          _IpodMenuEntry(
            label: 'Canciones',
            onActivate: () => _push(_IpodPage.songs),
          ),
          _IpodMenuEntry(
            label: 'Listas',
            onActivate: () => _push(_IpodPage.playlists),
          ),
          _IpodMenuEntry(
            label: 'Favoritos',
            onActivate: () => _push(_IpodPage.favorites),
          ),
          _IpodMenuEntry(
            label: 'Aleatorio',
            hasArrow: false,
            onActivate: () {
              home.toggleShuffle();
              _push(_IpodPage.nowPlaying);
            },
          ),
          _IpodMenuEntry(
            label: 'En reproducción',
            onActivate: () => _push(_IpodPage.nowPlaying),
          ),
        ];
      case _IpodPage.music:
        return [
          _IpodMenuEntry(
            label: 'Todas las canciones',
            onActivate: () => _push(_IpodPage.songs),
          ),
          _IpodMenuEntry(
            label: 'Listas de reproducción',
            onActivate: () => _push(_IpodPage.playlists),
          ),
          _IpodMenuEntry(
            label: 'Canciones que te gustan',
            onActivate: () => _push(_IpodPage.favorites),
          ),
        ];
      case _IpodPage.songs:
        return [
          for (var i = 0; i < home.songs.length; i++)
            _IpodMenuEntry(
              label: home.songs[i].title,
              hasArrow: false,
              onActivate: () {
                home.playAt(i);
                _push(_IpodPage.nowPlaying);
              },
            ),
        ];
      case _IpodPage.playlists:
        return [
          for (final pl in playlistCtrl.playlists)
            _IpodMenuEntry(
              label: pl.title,
              hasArrow: false,
              onActivate: () {
                final items = playlistCtrl.aggregatedSongs(pl);
                if (items.isNotEmpty) {
                  home.playSubset(items, 0, title: pl.title);
                  _push(_IpodPage.nowPlaying);
                }
              },
            ),
        ];
      case _IpodPage.favorites:
        final favs = home.songs
            .where((s) => home.favorites.contains(s.id))
            .toList();
        return [
          for (var i = 0; i < favs.length; i++)
            _IpodMenuEntry(
              label: favs[i].title,
              hasArrow: false,
              onActivate: () {
                home.playSubset(favs, i, title: 'Favoritos');
                _push(_IpodPage.nowPlaying);
              },
            ),
        ];
      case _IpodPage.nowPlaying:
        return const [];
    }
  }

  void _push(_IpodPage page) {
    setState(() {
      if (_currentPage == page) return;
      _stack.add((page, 0));
    });
  }

  void _onWheelRotate(int steps) {
    if (steps == 0 || widget.callbacks.preview) return;
    if (_currentPage == _IpodPage.nowPlaying) {
      if (_barMode == _IpodBarMode.scrub) {
        final total = _duration.inMilliseconds;
        if (total <= 0) return;
        final current = (_scrubPos ?? _position).inMilliseconds;
        final next = (current + steps * 2500).clamp(0, total);
        setState(() => _scrubPos = Duration(milliseconds: next));
        _scheduleBarReset();
      } else {
        final nextVol = (_volume + steps * 0.04).clamp(0.0, 1.0);
        setState(() {
          _barMode = _IpodBarMode.volume;
          _volume = nextVol;
        });
        context.read<HomeController>().audioService.player.setVolume(nextVol);
        _scheduleBarReset();
      }
      return;
    }

    final count = _entriesFor(_currentPage).length;
    if (count == 0) return;
    final next = (_selectedIndex + steps).clamp(0, count - 1);
    if (next != _selectedIndex) {
      setState(() => _selectedIndex = next);
    }
  }

  void _onMenuTap() {
    if (widget.callbacks.preview) return;
    if (_stack.length > 1) {
      setState(() => _stack.removeLast());
    } else if (_currentPage == _IpodPage.nowPlaying) {
      setState(() => _stack.add((_IpodPage.root, 0)));
    }
  }

  void _onMenuHold() {
    if (widget.callbacks.preview) return;
    setState(() {
      _stack
        ..clear()
        ..add((_IpodPage.root, 0));
    });
  }

  Future<void> _onCenterTap() async {
    if (widget.callbacks.preview) return;
    if (_currentPage == _IpodPage.nowPlaying) {
      if (_barMode == _IpodBarMode.scrub && _scrubPos != null) {
        final target = _scrubPos!;
        setState(() {
          _barMode = _IpodBarMode.progress;
          _scrubPos = null;
          _position = target;
        });
        await context.read<HomeController>().audioService.seek(target);
      } else {
        setState(() {
          _barMode = _barMode == _IpodBarMode.scrub
              ? _IpodBarMode.progress
              : _IpodBarMode.scrub;
          _scrubPos = _barMode == _IpodBarMode.scrub ? _position : null;
        });
        if (_barMode == _IpodBarMode.scrub) _scheduleBarReset();
      }
      return;
    }

    final entries = _entriesFor(_currentPage);
    if (_selectedIndex >= 0 && _selectedIndex < entries.length) {
      entries[_selectedIndex].onActivate();
    }
  }

  String _pageTitle(_IpodPage page) => switch (page) {
    _IpodPage.root => 'iPod',
    _IpodPage.music => 'Música',
    _IpodPage.songs => 'Canciones',
    _IpodPage.playlists => 'Listas',
    _IpodPage.favorites => 'Favoritos',
    _IpodPage.nowPlaying => 'En reproducción',
  };

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    final look = _IpodLook.of(themeCtrl.ipodTheme);
    final home = context.watch<HomeController>();
    final padding = MediaQuery.paddingOf(context);
    final preview = widget.callbacks.preview;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [look.bodyTop, look.bodyBottom],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            final sidePad = (w * 0.045).clamp(12.0, 28.0);
            final screenH = (h * 0.44).clamp(180.0, 360.0);
            final wheelDiameter = math.min(w * 0.72, h - screenH - 56);

            return Column(
              children: [
                // Chevron discreto arriba para cerrar o abrir menú del reproductor.
                SizedBox(
                  height: 30,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: look.chevron,
                          size: 24,
                        ),
                        onPressed: preview ? null : widget.callbacks.onClose,
                      ),
                      if (!preview)
                        IconButton(
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: look.chevron,
                            size: 20,
                          ),
                          onPressed: () => StyleMenuButton.openSheet(
                            context,
                            widget.callbacks,
                          ),
                        ),
                    ],
                  ),
                ),
                // Pantalla LCD del iPod.
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: sidePad),
                  child: Container(
                    height: screenH,
                    decoration: BoxDecoration(
                      color: look.bezel,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: ColoredBox(
                        color: look.screenBg,
                        child: Column(
                          children: [
                            _IpodHeaderBar(
                              title: _pageTitle(_currentPage),
                              isPlaying: _playing,
                              look: look,
                            ),
                            Expanded(
                              child: _currentPage == _IpodPage.nowPlaying
                                  ? _IpodNowPlayingBody(
                                      song: widget.song,
                                      artworkBytes: widget.artworkBytes,
                                      look: look,
                                      barMode: _barMode,
                                      volume: _volume,
                                      position: _scrubPos ?? _position,
                                      duration: _duration,
                                      isMixing: home.isCrossfadingListenable,
                                      preview: preview,
                                    )
                                  : _IpodMenuList(
                                      entries: _entriesFor(_currentPage),
                                      selectedIndex: _selectedIndex,
                                      look: look,
                                      onTap: (index) {
                                        setState(() => _selectedIndex = index);
                                        _onCenterTap();
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                // Click Wheel clásica del iPod.
                SizedBox(
                  width: wheelDiameter,
                  height: wheelDiameter,
                  child: _IpodClickWheel(
                    look: look,
                    enabled: !preview,
                    onRotate: _onWheelRotate,
                    onMenu: _onMenuTap,
                    onMenuHold: _onMenuHold,
                    onCenter: _onCenterTap,
                    onNext: home.next,
                    onPrevious: home.previous,
                    onPlayPause: home.togglePlayPause,
                  ),
                ),
                SizedBox(height: math.max(16.0, padding.bottom + 8)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _IpodLook {
  const _IpodLook({
    required this.bodyTop,
    required this.bodyBottom,
    required this.chevron,
    required this.bezel,
    required this.wheelFace,
    required this.wheelEdge,
    required this.wheelInk,
    required this.centerFill,
    required this.screenBg,
    required this.screenInk,
    required this.screenSoftInk,
    required this.headerColors,
    required this.headerLine,
    required this.darkScreen,
  });

  final Color bodyTop;
  final Color bodyBottom;
  final Color chevron;
  final Color bezel;
  final Color wheelFace;
  final Color wheelEdge;
  final Color wheelInk;
  final Color centerFill;
  final Color screenBg;
  final Color screenInk;
  final Color screenSoftInk;
  final List<Color> headerColors;
  final Color headerLine;
  final bool darkScreen;

  factory _IpodLook.of(IpodThemeStyle style) {
    final dark = style == IpodThemeStyle.trueDark;
    final (bodyTop, bodyBottom, chevron, bezel) = switch (style) {
      IpodThemeStyle.silver => (
        const Color(0xFFE9E9E9),
        const Color(0xFFD9D9D9),
        const Color(0xFF555555),
        const Color(0xFF8A8A8A),
      ),
      IpodThemeStyle.black || IpodThemeStyle.u2 => (
        const Color(0xFF7D7C7D),
        const Color(0xFF1E1E1E),
        const Color(0xFFE0E0E0),
        const Color(0xFF0E0E0E),
      ),
      IpodThemeStyle.trueDark => (
        Colors.black,
        Colors.black,
        const Color(0xFF5E5E5E),
        const Color(0xFF1C1C1C),
      ),
    };
    final (wheelFace, wheelEdge, wheelInk, centerFill) = switch (style) {
      IpodThemeStyle.silver => (
        Colors.white,
        const Color(0xFFB9B9B9),
        const Color(0xFFAFAFAF),
        const Color(0xFFE6E6E6),
      ),
      IpodThemeStyle.black => (
        const Color(0xFF2A2A2A),
        const Color(0xFF1A1A1A),
        Colors.white,
        const Color(0xFF7D7C7D),
      ),
      IpodThemeStyle.u2 => (
        const Color(0xFFDE2029),
        const Color(0xFF1A1A1A),
        Colors.white,
        const Color(0xFF5D5C5D),
      ),
      IpodThemeStyle.trueDark => (
        const Color(0xFF121212),
        const Color(0xFF242424),
        const Color(0xFF8A8A8A),
        const Color(0xFF050505),
      ),
    };

    return _IpodLook(
      bodyTop: bodyTop,
      bodyBottom: bodyBottom,
      chevron: chevron,
      bezel: bezel,
      wheelFace: wheelFace,
      wheelEdge: wheelEdge,
      wheelInk: wheelInk,
      centerFill: centerFill,
      screenBg: dark ? const Color(0xFF0B0B0B) : Colors.white,
      screenInk: dark ? const Color(0xFFF2F2F2) : Colors.black,
      screenSoftInk: dark ? const Color(0xFF9C9C9C) : const Color(0xFF6F6F6F),
      headerColors: dark
          ? const [Color(0xFF3A3A3A), Color(0xFF242424), Color(0xFF151515)]
          : const [Color(0xFFFDFDFD), Color(0xFFE2E4E6), Color(0xFFA9AEB3)],
      headerLine: dark ? const Color(0xFF2E2E2E) : const Color(0xFF8C8C8C),
      darkScreen: dark,
    );
  }
}

class _IpodHeaderBar extends StatelessWidget {
  const _IpodHeaderBar({
    required this.title,
    required this.isPlaying,
    required this.look,
  });

  final String title;
  final bool isPlaying;
  final _IpodLook look;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: look.headerColors,
        ),
        border: Border(bottom: BorderSide(color: look.headerLine, width: 1)),
      ),
      child: Row(
        children: [
          Icon(
            isPlaying ? Icons.play_arrow_rounded : Icons.pause_rounded,
            size: 14,
            color: const Color(0xFF3A7BD5),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: look.screenInk,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // Icono clásico de batería verde.
          Container(
            width: 18,
            height: 9,
            padding: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              border: Border.all(color: look.screenSoftInk, width: 1),
              borderRadius: BorderRadius.circular(1.5),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.85,
              child: Container(color: const Color(0xFF4CD964)),
            ),
          ),
        ],
      ),
    );
  }
}

class _IpodNowPlayingBody extends StatelessWidget {
  const _IpodNowPlayingBody({
    required this.song,
    required this.artworkBytes,
    required this.look,
    required this.barMode,
    required this.volume,
    required this.position,
    required this.duration,
    required this.isMixing,
    required this.preview,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final _IpodLook look;
  final _IpodBarMode barMode;
  final double volume;
  final Duration position;
  final Duration duration;
  final ValueListenable<bool> isMixing;
  final bool preview;

  String _clock(Duration d) {
    final total = d.inSeconds.clamp(0, 359999);
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = duration.inMilliseconds > 0 ? duration.inMilliseconds : 1;
    final frac = (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final remaining = (duration - position).isNegative
        ? Duration.zero
        : (duration - position);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                // Carátula con inclinación 3D clásica del iPod y reflejo inferior.
                Expanded(
                  flex: 5,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 0.9,
                      child: Column(
                        children: [
                          Expanded(
                            flex: 5,
                            child: Transform(
                              alignment: Alignment.centerLeft,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0022)
                                ..rotateY(0.28),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: look.darkScreen
                                      ? const Color(0xFF222222)
                                      : const Color(0xFFD9D9D9),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 6,
                                      offset: const Offset(2, 3),
                                    ),
                                  ],
                                ),
                                child: artworkBytes != null
                                    ? Image.memory(
                                        artworkBytes!,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                      )
                                    : Icon(
                                        Icons.music_note_rounded,
                                        color: look.screenSoftInk,
                                        size: 36,
                                      ),
                              ),
                            ),
                          ),
                          // Reflejo espejo sutil debajo de la carátula.
                          Expanded(
                            flex: 1,
                            child: Opacity(
                              opacity: 0.22,
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.0022)
                                  ..rotateY(0.28)
                                  ..scaleByDouble(1.0, -1.0, 1.0, 1.0),
                                child: ShaderMask(
                                  shaderCallback: (rect) => LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.white,
                                      Colors.white.withValues(alpha: 0.0),
                                    ],
                                  ).createShader(rect),
                                  blendMode: BlendMode.dstIn,
                                  child: artworkBytes != null
                                      ? Image.memory(
                                          artworkBytes!,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Título, artista, álbum + Mezclando.
                Expanded(
                  flex: 6,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!preview)
                        MixingNoteBanner(
                          isMixing: isMixing,
                          baseColor: look.screenSoftInk,
                          glowColor: look.screenInk,
                          fontSize: 10,
                        ),
                      if (preview)
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: look.screenInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else
                        ScrollingText(
                          text: song.title,
                          style: TextStyle(
                            color: look.screenInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        song.artist?.trim().isNotEmpty == true
                            ? song.artist!
                            : 'Artista desconocido',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: look.screenSoftInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (song.album?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 2),
                        Text(
                          song.album!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: look.screenSoftInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Barra inferior clásica: Progreso / Volumen / Scrub.
          SizedBox(
            height: 22,
            child: barMode == _IpodBarMode.volume
                ? Row(
                    children: [
                      Icon(
                        Icons.volume_down_rounded,
                        size: 16,
                        color: look.screenInk,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _IpodClassicBar(
                          fraction: volume,
                          look: look,
                          scrubDiamond: false,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.volume_up_rounded,
                        size: 16,
                        color: look.screenInk,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Text(
                        _clock(position),
                        style: TextStyle(
                          color: look.screenInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _IpodClassicBar(
                          fraction: frac,
                          look: look,
                          scrubDiamond: barMode == _IpodBarMode.scrub,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '-${_clock(remaining)}',
                        style: TextStyle(
                          color: look.screenInk,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _IpodClassicBar extends StatelessWidget {
  const _IpodClassicBar({
    required this.fraction,
    required this.look,
    required this.scrubDiamond,
  });

  final double fraction;
  final _IpodLook look;
  final bool scrubDiamond;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final fillW = w * fraction.clamp(0.0, 1.0);
        return Stack(
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 11,
              decoration: BoxDecoration(
                color: look.darkScreen
                    ? const Color(0xFF1E1E1E)
                    : const Color(0xFFE6E6E6),
                border: Border.all(color: look.headerLine, width: 0.8),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: fillW,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF7CB7F9),
                        Color(0xFF3E8BE8),
                        Color(0xFF286ECA),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (scrubDiamond)
              Positioned(
                left: (fillW - 5).clamp(0.0, math.max(0.0, w - 10)),
                child: Transform.rotate(
                  angle: math.pi / 4,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: const Color(0xFF286ECA),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _IpodMenuList extends StatelessWidget {
  const _IpodMenuList({
    required this.entries,
    required this.selectedIndex,
    required this.look,
    required this.onTap,
  });

  final List<_IpodMenuEntry> entries;
  final int selectedIndex;
  final _IpodLook look;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Text(
          'Sin elementos',
          style: TextStyle(color: look.screenSoftInk, fontSize: 13),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.zero,
      itemExtent: 26,
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final selected = index == selectedIndex;
        final item = entries[index];
        return InkWell(
          onTap: () => onTap(index),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: selected
                ? const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF5FA2F2), Color(0xFF2B74D6)],
                    ),
                  )
                : null,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : look.screenInk,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (item.hasArrow)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: selected ? Colors.white : look.screenSoftInk,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _IpodClickWheel extends StatefulWidget {
  const _IpodClickWheel({
    required this.look,
    required this.enabled,
    required this.onRotate,
    required this.onMenu,
    required this.onMenuHold,
    required this.onCenter,
    required this.onNext,
    required this.onPrevious,
    required this.onPlayPause,
  });

  final _IpodLook look;
  final bool enabled;
  final ValueChanged<int> onRotate;
  final VoidCallback onMenu;
  final VoidCallback onMenuHold;
  final VoidCallback onCenter;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onPlayPause;

  @override
  State<_IpodClickWheel> createState() => _IpodClickWheelState();
}

enum _WheelZone { menu, next, play, previous }

class _IpodClickWheelState extends State<_IpodClickWheel> {
  double? _lastAngle;
  double _accumAngle = 0;
  bool _spinning = false;
  Offset? _downPos;
  Timer? _menuHoldTimer;
  bool _menuHeld = false;
  _WheelZone? _activeZone;
  bool _centerDown = false;

  static const double _centerRatio = 0.35;
  static const double _stepAngle = 0.24; // ~14 grados por paso

  void _handleDown(Offset pos, Size size) {
    if (!widget.enabled) return;
    final middle = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final delta = pos - middle;
    final dist = delta.distance;
    if (dist > outer) return;

    _downPos = pos;
    _spinning = false;
    _accumAngle = 0;
    _menuHeld = false;

    if (dist < outer * _centerRatio) {
      setState(() => _centerDown = true);
      HapticFeedback.selectionClick();
      return;
    }

    final zone = _zoneFor(delta);
    setState(() => _activeZone = zone);
    _lastAngle = math.atan2(delta.dy, delta.dx);

    if (zone == _WheelZone.menu) {
      _menuHoldTimer?.cancel();
      _menuHoldTimer = Timer(const Duration(milliseconds: 520), () {
        if (!mounted || _spinning) return;
        _menuHeld = true;
        HapticFeedback.mediumImpact();
        widget.onMenuHold();
      });
    }
  }

  void _handleMove(Offset pos, Size size) {
    if (!widget.enabled || _centerDown || _downPos == null) return;
    final middle = size.center(Offset.zero);
    final delta = pos - middle;
    if (!_spinning && (pos - _downPos!).distance > 10) {
      _spinning = true;
      _menuHoldTimer?.cancel();
      setState(() => _activeZone = null);
    }
    if (!_spinning) return;

    final angle = math.atan2(delta.dy, delta.dx);
    if (_lastAngle != null) {
      var diff = angle - _lastAngle!;
      if (diff > math.pi) diff -= 2 * math.pi;
      if (diff < -math.pi) diff += 2 * math.pi;
      _accumAngle += diff;
      while (_accumAngle.abs() >= _stepAngle) {
        final step = _accumAngle > 0 ? 1 : -1;
        _accumAngle -= step * _stepAngle;
        HapticFeedback.selectionClick();
        widget.onRotate(step);
      }
    }
    _lastAngle = angle;
  }

  void _handleUp() {
    _menuHoldTimer?.cancel();
    if (!widget.enabled) return;

    if (_centerDown) {
      setState(() => _centerDown = false);
      widget.onCenter();
      return;
    }

    final zone = _activeZone;
    setState(() => _activeZone = null);
    if (!_spinning && !_menuHeld && zone != null) {
      HapticFeedback.selectionClick();
      switch (zone) {
        case _WheelZone.menu:
          widget.onMenu();
          break;
        case _WheelZone.next:
          widget.onNext();
          break;
        case _WheelZone.play:
          widget.onPlayPause();
          break;
        case _WheelZone.previous:
          widget.onPrevious();
          break;
      }
    }
    _spinning = false;
    _downPos = null;
    _lastAngle = null;
  }

  _WheelZone _zoneFor(Offset delta) {
    final deg = (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 90 + 360) % 360;
    if (deg < 45 || deg >= 315) return _WheelZone.menu;
    if (deg < 135) return _WheelZone.next;
    if (deg < 225) return _WheelZone.play;
    return _WheelZone.previous;
  }

  @override
  void dispose() {
    _menuHoldTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => _handleDown(d.localPosition, size),
          onPanUpdate: (d) => _handleMove(d.localPosition, size),
          onPanEnd: (_) => _handleUp(),
          onPanCancel: _handleUp,
          child: CustomPaint(
            size: size,
            painter: _ClickWheelPainter(
              look: widget.look,
              centerRatio: _centerRatio,
              activeZone: _activeZone,
              centerDown: _centerDown,
            ),
          ),
        );
      },
    );
  }
}

class _ClickWheelPainter extends CustomPainter {
  _ClickWheelPainter({
    required this.look,
    required this.centerRatio,
    required this.activeZone,
    required this.centerDown,
  });

  final _IpodLook look;
  final double centerRatio;
  final _WheelZone? activeZone;
  final bool centerDown;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final middle = size.center(Offset.zero);

    canvas.drawCircle(middle, radius, Paint()..color = look.wheelFace);
    canvas.drawCircle(
      middle,
      radius - 0.6,
      Paint()
        ..color = look.wheelEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    if (activeZone != null) {
      final startDeg = switch (activeZone!) {
        _WheelZone.menu => -135.0,
        _WheelZone.next => -45.0,
        _WheelZone.play => 45.0,
        _WheelZone.previous => 135.0,
      };
      final sector = Path()
        ..arcTo(
          Rect.fromCircle(center: middle, radius: radius),
          startDeg * math.pi / 180,
          math.pi / 2,
          true,
        )
        ..arcTo(
          Rect.fromCircle(center: middle, radius: radius * centerRatio),
          (startDeg + 90) * math.pi / 180,
          -math.pi / 2,
          false,
        )
        ..close();
      canvas.drawPath(
        sector,
        Paint()..color = look.wheelInk.withValues(alpha: 0.14),
      );
    }

    // Etiqueta MENU arriba.
    final tp = TextPainter(
      text: TextSpan(
        text: 'MENU',
        style: TextStyle(
          color: look.wheelInk,
          fontSize: radius * 0.105,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(middle.xOffset(tp.width), middle.dy - radius * 0.80 - tp.height / 2),
    );

    // Iconos de siguiente, anterior y play/pausa en la rueda.
    _drawWheelIcons(canvas, middle, radius, look.wheelInk);

    // Botón central.
    final centerColor = centerDown
        ? Color.lerp(look.centerFill, Colors.black, 0.12)!
        : look.centerFill;
    canvas.drawCircle(middle, radius * centerRatio, Paint()..color = centerColor);
    canvas.drawCircle(
      middle,
      radius * centerRatio - 0.6,
      Paint()
        ..color = look.wheelEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawWheelIcons(Canvas canvas, Offset m, double r, Color ink) {
    final p = Paint()..color = ink;
    final h = r * 0.095;

    // Siguiente (derecha).
    _drawSkip(canvas, Offset(m.dx + r * 0.78, m.dy), h, true, p);
    // Anterior (izquierda).
    _drawSkip(canvas, Offset(m.dx - r * 0.78, m.dy), h, false, p);
    // Play/Pausa (abajo).
    final py = m.dy + r * 0.78;
    final pw = h * 1.9;
    final left = m.dx - pw / 2;
    final top = py - h / 2;
    final tri = Path()
      ..moveTo(left, top)
      ..lineTo(left + h * 0.85, py)
      ..lineTo(left, top + h)
      ..close();
    canvas.drawPath(tri, p);
    canvas.drawRect(Rect.fromLTWH(left + h * 1.1, top, h * 0.25, h), p);
    canvas.drawRect(Rect.fromLTWH(left + h * 1.55, top, h * 0.25, h), p);
  }

  void _drawSkip(Canvas canvas, Offset c, double h, bool forward, Paint p) {
    final w = h * 1.9;
    final l = c.dx - w / 2;
    final t = c.dy - h / 2;
    double x(double f) => forward ? l + f * w : l + w - f * w;
    final path = Path()
      ..moveTo(x(0.0), t)
      ..lineTo(x(0.42), c.dy)
      ..lineTo(x(0.0), t + h)
      ..close()
      ..moveTo(x(0.42), t)
      ..lineTo(x(0.84), c.dy)
      ..lineTo(x(0.42), t + h)
      ..close();
    canvas.drawPath(path, p);
    canvas.drawRect(
      Rect.fromLTWH(forward ? x(0.86) : x(1.0), t, w * 0.14, h),
      p,
    );
  }

  @override
  bool shouldRepaint(_ClickWheelPainter old) =>
      old.activeZone != activeZone ||
      old.centerDown != centerDown ||
      old.look.wheelFace != look.wheelFace;
}

extension on Offset {
  double xOffset(double childWidth) => dx - childWidth / 2;
}
