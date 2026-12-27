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
import 'style_common.dart';

/// Colores de tinta nocturna para Mesita y Reloj grande (`BedsideInk`).
class _BedsideInk {
  const _BedsideInk({required this.main, required this.soft});
  final Color main;
  final Color soft;

  factory _BedsideInk.from({
    required BedsideTintStyle tint,
    required Color coverColor,
    required bool resting,
  }) {
    final base = switch (tint) {
      BedsideTintStyle.white => Colors.white,
      BedsideTintStyle.orange => const Color(0xFFFF8C42),
      BedsideTintStyle.cover => HSLColor.fromColor(coverColor)
          .withLightness(0.74)
          .withSaturation(0.55)
          .toColor(),
    };
    final dim = resting ? 0.42 : 1.0;
    return _BedsideInk(
      main: base.withValues(alpha: 0.96 * dim),
      soft: base.withValues(alpha: 0.56 * dim),
    );
  }
}

/// Tema "Mesita" (`BEDSIDE_TILES`) copiado de Mochy Music:
/// - Negro puro OLED.
/// - Empieza girado lateralmente (`startsSideways`) con dos mosaicos lado a
///   lado (o apilados si se gira vertical desde el menú):
///   - Mosaico de Música (2 páginas verticales): portada desvanecida a negro
///     con miniatura, título ("Mezclando…"), artista, me gusta, progreso y
///     controles; o tarjeta oscura `"REPRODUCIENDO AHORA"`.
///   - Mosaico de Info (4 páginas verticales): reloj gigante apilado, reloj
///     analógico con anillo, reloj pequeño + barras animadas y dial + barras.
class BedsideTilesPlayerStyle extends StatefulWidget {
  const BedsideTilesPlayerStyle({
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
  State<BedsideTilesPlayerStyle> createState() =>
      _BedsideTilesPlayerStyleState();
}

class _BedsideTilesPlayerStyleState extends State<BedsideTilesPlayerStyle> {
  final PageController _musicPager = PageController();
  final PageController _infoPager = PageController();
  int _musicPage = 0;
  int _infoPage = 0;
  bool _resting = false;
  Timer? _restTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    if (!widget.callbacks.preview) {
      _armRest();
      _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  void _armRest() {
    _restTimer?.cancel();
    if (_resting) setState(() => _resting = false);
    _restTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _resting = true);
    });
  }

  @override
  void dispose() {
    _restTimer?.cancel();
    _clockTimer?.cancel();
    _musicPager.dispose();
    _infoPager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    final turned = themeCtrl.bedsideTilesTurned;
    final ink = _BedsideInk.from(
      tint: themeCtrl.bedsideTint,
      coverColor: widget.colors.seed,
      resting: _resting && !widget.callbacks.preview,
    );
    final preview = widget.callbacks.preview;

    final body = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: preview ? null : (_) => _armRest(),
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > constraints.maxHeight;
            final musicTile = _BedsideMusicTile(
              song: widget.song,
              artworkBytes: widget.artworkBytes,
              ink: ink,
              tones: widget.colors.tones,
              pager: _musicPager,
              currentPage: _musicPage,
              onPageChanged: (p) => setState(() => _musicPage = p),
              wide: wide,
              preview: preview,
            );
            final infoTile = _BedsideInfoTile(
              now: _now,
              ink: ink,
              pager: _infoPager,
              currentPage: _infoPage,
              onPageChanged: (p) => setState(() => _infoPage = p),
              preview: preview,
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                if (wide)
                  Row(
                    children: [
                      Expanded(flex: 54, child: musicTile),
                      Expanded(flex: 46, child: infoTile),
                    ],
                  )
                else
                  Column(
                    children: [
                      Expanded(child: musicTile),
                      Expanded(child: infoTile),
                    ],
                  ),
                if (!preview)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 500),
                    opacity: _resting ? 0.15 : 1.0,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Cerrar',
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: ink.soft,
                                size: 28,
                              ),
                              onPressed: widget.callbacks.onClose,
                            ),
                            StyleMenuButton(
                              callbacks: widget.callbacks,
                              size: 34,
                              fillColor: Colors.white.withValues(alpha: 0.10),
                              iconColor: ink.main,
                              showRotate: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );

    final mq = MediaQuery.of(context);
    final isLandscapeScreen = mq.size.width > mq.size.height;
    if (turned && !isLandscapeScreen) {
      return RotatedBox(quarterTurns: 1, child: body);
    }
    return body;
  }
}

class _BedsideMusicTile extends StatefulWidget {
  const _BedsideMusicTile({
    required this.song,
    required this.artworkBytes,
    required this.ink,
    required this.tones,
    required this.pager,
    required this.currentPage,
    required this.onPageChanged,
    required this.wide,
    required this.preview,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final _BedsideInk ink;
  final StyleTones tones;
  final PageController pager;
  final int currentPage;
  final ValueChanged<int> onPageChanged;
  final bool wide;
  final bool preview;

  @override
  State<_BedsideMusicTile> createState() => _BedsideMusicTileState();
}

class _BedsideMusicTileState extends State<_BedsideMusicTile> {
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  final List<StreamSubscription<Object?>> _subs = [];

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
            if (mounted) setState(() => _position = p);
          }),
        )
        ..add(
          player.durationStream.listen((d) {
            if (mounted) setState(() => _duration = d ?? Duration.zero);
          }),
        );
    } else {
      _duration = Duration(milliseconds: widget.song.duration ?? 200000);
      _position = const Duration(minutes: 1, seconds: 10);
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
    final home = context.watch<HomeController>();
    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : 1;
    final frac = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final liked = home.isFavorite(widget.song.id);

    final pages = [
      // Página 0: Portada a sangre fundida en negro con controles abajo.
      Stack(
        fit: StackFit.expand,
        children: [
          if (widget.artworkBytes != null)
            Opacity(
              opacity: 0.72,
              child: Image.memory(
                widget.artworkBytes!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            )
          else
            ColoredBox(color: Colors.white.withValues(alpha: 0.06)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.25, 1.0],
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.90),
                ],
              ),
            ),
          ),
          if (widget.wide)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0.55, 1.0],
                  colors: [Colors.transparent, Colors.black],
                ),
              ),
            ),
          Positioned(
            left: 24,
            right: 22,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: widget.artworkBytes != null
                            ? Image.memory(
                                widget.artworkBytes!,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              )
                            : Container(
                                color: Colors.white12,
                                child: const Icon(
                                  Icons.music_note_rounded,
                                  color: Colors.white38,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!widget.preview)
                            MixingNoteBanner(
                              isMixing: home.isCrossfadingListenable,
                              baseColor: Colors.white60,
                            ),
                          Text(
                            widget.song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.song.artist?.trim().isNotEmpty == true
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
                      onPressed: widget.preview
                          ? null
                          : () => home.toggleFavoriteById(widget.song.id),
                      icon: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: liked ? Colors.white : Colors.white70,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _BedsideProgressBar(fraction: frac, color: Colors.white),
                const SizedBox(height: 10),
                Center(
                  child: StyleTransportCircles(
                    tones: widget.tones.copyWithWhite(),
                    size: 36,
                    spacing: 24,
                    preview: widget.preview,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      // Página 1: Tarjeta oscura redondeada ("REPRODUCIENDO AHORA").
      Center(
        child: Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1E),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'REPRODUCIENDO AHORA',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
              const SizedBox(height: 4),
              if (!widget.preview)
                MixingNoteBanner(
                  isMixing: home.isCrossfadingListenable,
                  baseColor: Colors.white60,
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
              const SizedBox(height: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 110,
                      height: 110,
                      child: widget.artworkBytes != null
                          ? Image.memory(
                              widget.artworkBytes!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            )
                          : Container(
                              color: Colors.white12,
                              child: const Icon(
                                Icons.music_note_rounded,
                                color: Colors.white38,
                                size: 40,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  StyleTransportCircles(
                    tones: widget.tones.copyWithWhite(),
                    size: 38,
                    spacing: 10,
                    vertical: true,
                    preview: widget.preview,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    formatStyleDuration(_position),
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BedsideProgressBar(
                      fraction: frac,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatStyleDuration(_duration),
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];

    if (widget.preview) return pages[0];

    return Stack(
      children: [
        PageView(
          controller: widget.pager,
          scrollDirection: Axis.vertical,
          onPageChanged: widget.onPageChanged,
          children: pages,
        ),
        Positioned(
          left: 10,
          top: 0,
          bottom: 0,
          child: Center(
            child: _PageDots(
              count: 2,
              current: widget.currentPage,
              vertical: true,
              color: widget.ink.main,
            ),
          ),
        ),
      ],
    );
  }
}

class _BedsideInfoTile extends StatefulWidget {
  const _BedsideInfoTile({
    required this.now,
    required this.ink,
    required this.pager,
    required this.currentPage,
    required this.onPageChanged,
    required this.preview,
  });

  final DateTime now;
  final _BedsideInk ink;
  final PageController pager;
  final int currentPage;
  final ValueChanged<int> onPageChanged;
  final bool preview;

  @override
  State<_BedsideInfoTile> createState() => _BedsideInfoTileState();
}

class _BedsideInfoTileState extends State<_BedsideInfoTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bars = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.preview) _bars.repeat();
  }

  @override
  void dispose() {
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = widget.now.hour.toString().padLeft(2, '0');
    final mm = widget.now.minute.toString().padLeft(2, '0');
    const weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
    final shortDate =
        '${weekdays[widget.now.weekday - 1]} ${widget.now.day}';

    final pages = [
      // Página 0: Reloj gigante apilado.
      Center(
        child: LayoutBuilder(
          builder: (context, c) {
            final line = math.min(c.maxHeight * 0.28, c.maxWidth * 0.34);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  shortDate,
                  style: TextStyle(
                    color: widget.ink.main,
                    fontSize: line * 0.22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hh,
                  style: TextStyle(
                    color: widget.ink.main,
                    fontSize: line,
                    fontWeight: FontWeight.w800,
                    height: 0.88,
                  ),
                ),
                Text(
                  mm,
                  style: TextStyle(
                    color: widget.ink.main,
                    fontSize: line,
                    fontWeight: FontWeight.w800,
                    height: 0.88,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      // Página 1: Reloj analógico de anillo.
      Center(
        child: LayoutBuilder(
          builder: (context, c) {
            final side = math.min(c.maxHeight * 0.72, c.maxWidth * 0.72);
            return CustomPaint(
              size: Size.square(side),
              painter: _AnalogDialPainter(now: widget.now, ink: widget.ink),
            );
          },
        ),
      ),
      // Página 2: Reloj en la esquina + barras musicales animadas.
      Stack(
        children: [
          Positioned(
            top: 28,
            right: 28,
            child: Text(
              '$hh:$mm',
              style: TextStyle(
                color: widget.ink.main,
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            height: 120,
            child: AnimatedBuilder(
              animation: _bars,
              builder: (context, _) => CustomPaint(
                painter: _BedsideBarsPainter(
                  phase: _bars.value * 2 * math.pi,
                  color: widget.ink.main,
                ),
              ),
            ),
          ),
        ],
      ),
    ];

    if (widget.preview) return pages[0];

    return Stack(
      children: [
        PageView(
          controller: widget.pager,
          scrollDirection: Axis.vertical,
          onPageChanged: widget.onPageChanged,
          children: pages,
        ),
        Positioned(
          right: 10,
          top: 0,
          bottom: 0,
          child: Center(
            child: _PageDots(
              count: pages.length,
              current: widget.currentPage,
              vertical: true,
              color: widget.ink.main,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tema "Reloj grande" (`BEDSIDE`) copiado de Mochy Music:
/// - Negro puro OLED.
/// - Dos secciones verticales (Reloj arriba, Reproductor de mesita abajo).
/// - Sección de Reloj con 4 esferas deslizables en horizontal: Grande,
///   Apilado, Analógico, Portada.
class BedsideClockPlayerStyle extends StatefulWidget {
  const BedsideClockPlayerStyle({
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
  State<BedsideClockPlayerStyle> createState() =>
      _BedsideClockPlayerStyleState();
}

class _BedsideClockPlayerStyleState extends State<BedsideClockPlayerStyle> {
  final PageController _verticalPager = PageController();
  late final PageController _facePager;
  int _section = 0;
  bool _resting = false;
  Timer? _restTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  final List<StreamSubscription<Object?>> _subs = [];

  @override
  void initState() {
    super.initState();
    final faceIdx = context.read<ThemeController>().bedsideClockFace.index;
    _facePager = PageController(initialPage: faceIdx);
    if (!widget.callbacks.preview) {
      _armRest();
      _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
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
    }
  }

  void _armRest() {
    _restTimer?.cancel();
    if (_resting) setState(() => _resting = false);
    _restTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _resting = true);
    });
  }

  @override
  void dispose() {
    _restTimer?.cancel();
    _clockTimer?.cancel();
    _verticalPager.dispose();
    _facePager.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeCtrl = context.watch<ThemeController>();
    final home = context.watch<HomeController>();
    final padding = MediaQuery.paddingOf(context);
    final preview = widget.callbacks.preview;
    final ink = _BedsideInk.from(
      tint: themeCtrl.bedsideTint,
      coverColor: widget.colors.seed,
      resting: _resting && !preview,
    );

    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    const days = [
      'lunes',
      'martes',
      'miércoles',
      'jueves',
      'viernes',
      'sábado',
      'domingo',
    ];
    final dateStr =
        '${days[_now.weekday - 1]}, ${_now.day} de ${months[_now.month - 1]}';

    Widget clockFace(BedsideClockFace face) {
      return switch (face) {
        BedsideClockFace.big => Center(
          child: LayoutBuilder(
            builder: (context, c) {
              final digits = math.min(c.maxHeight * 0.34, c.maxWidth / 3.1);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dateStr,
                    style: TextStyle(
                      color: ink.soft,
                      fontSize: (digits * 0.16).clamp(12.0, 20.0),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$hh:$mm',
                    style: TextStyle(
                      color: ink.main,
                      fontSize: digits,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                      letterSpacing: -2.0,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        BedsideClockFace.stacked => Center(
          child: LayoutBuilder(
            builder: (context, c) {
              final line = math.min(c.maxWidth * 0.44, c.maxHeight * 0.28);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hh,
                    style: TextStyle(
                      color: ink.main,
                      fontSize: line,
                      fontWeight: FontWeight.w700,
                      height: 0.86,
                    ),
                  ),
                  Text(
                    mm,
                    style: TextStyle(
                      color: ink.soft,
                      fontSize: line,
                      fontWeight: FontWeight.w700,
                      height: 0.86,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    dateStr,
                    style: TextStyle(
                      color: ink.soft,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        BedsideClockFace.analog => Center(
          child: LayoutBuilder(
            builder: (context, c) {
              final side = math.min(c.maxHeight * 0.56, c.maxWidth * 0.72);
              return CustomPaint(
                size: Size.square(side),
                painter: _AnalogDialPainter(now: _now, ink: ink),
              );
            },
          ),
        ),
        BedsideClockFace.cover => Stack(
          fit: StackFit.expand,
          children: [
            if (widget.artworkBytes != null)
              Opacity(
                opacity: 0.24,
                child: Image.memory(
                  widget.artworkBytes!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$hh:$mm',
                    style: TextStyle(
                      color: ink.main,
                      fontSize: 84,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    dateStr,
                    style: TextStyle(color: ink.soft, fontSize: 15),
                  ),
                ],
              ),
            ),
          ],
        ),
      };
    }

    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : 1;
    final frac = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    final nowPlayingSection = Padding(
      padding: EdgeInsets.fromLTRB(
        28,
        padding.top + 60,
        28,
        padding.bottom + 28,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 240,
                height: 240,
                child: widget.artworkBytes != null
                    ? Image.memory(
                        widget.artworkBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : Container(
                        color: Colors.white10,
                        child: const Icon(
                          Icons.music_note_rounded,
                          color: Colors.white38,
                          size: 72,
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '$hh:$mm',
            style: TextStyle(
              color: ink.soft,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (!preview)
            MixingNoteBanner(
              isMixing: home.isCrossfadingListenable,
              baseColor: ink.soft,
            ),
          Text(
            widget.song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink.main,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.song.artist?.trim().isNotEmpty == true
                ? widget.song.artist!
                : 'Artista desconocido',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: ink.soft, fontSize: 16),
          ),
          const SizedBox(height: 18),
          _BedsideProgressBar(fraction: frac, color: ink.main),
          const SizedBox(height: 18),
          StyleTransportCircles(
            tones: widget.colors.tones.copyWithWhite(),
            size: 46,
            spacing: 16,
            preview: preview,
          ),
        ],
      ),
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: preview ? null : (_) => _armRest(),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (preview)
              clockFace(themeCtrl.bedsideClockFace)
            else
              PageView(
                controller: _verticalPager,
                scrollDirection: Axis.vertical,
                onPageChanged: (s) => setState(() => _section = s),
                children: [
                  Stack(
                    children: [
                      PageView(
                        controller: _facePager,
                        onPageChanged: (i) => themeCtrl.setBedsideClockFace(
                          BedsideClockFace.values[i],
                        ),
                        children: [
                          for (final face in BedsideClockFace.values)
                            clockFace(face),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: padding.bottom + 20,
                        child: Center(
                          child: _PageDots(
                            count: BedsideClockFace.values.length,
                            current: themeCtrl.bedsideClockFace.index,
                            vertical: false,
                            color: ink.main,
                          ),
                        ),
                      ),
                    ],
                  ),
                  nowPlayingSection,
                ],
              ),
            if (!preview) ...[
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _PageDots(
                    count: 2,
                    current: _section,
                    vertical: true,
                    color: ink.main,
                  ),
                ),
              ),
              Positioned(
                top: padding.top + 14,
                left: 16,
                right: 16,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 500),
                  opacity: _resting ? 0.15 : 1.0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Material(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.callbacks.onClose,
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: ink.main,
                            ),
                          ),
                        ),
                      ),
                      StyleMenuButton(
                        callbacks: widget.callbacks,
                        size: 40,
                        fillColor: Colors.white.withValues(alpha: 0.12),
                        iconColor: ink.main,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BedsideProgressBar extends StatelessWidget {
  const _BedsideProgressBar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(2),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: fraction.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({
    required this.count,
    required this.current,
    required this.vertical,
    required this.color,
  });

  final int count;
  final int current;
  final bool vertical;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final children = [
      for (var i = 0; i < count; i++)
        Container(
          width: 6,
          height: 6,
          margin: EdgeInsets.symmetric(
            vertical: vertical ? 4 : 0,
            horizontal: vertical ? 0 : 4,
          ),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: i == current ? 0.92 : 0.28),
          ),
        ),
    ];
    return vertical
        ? Column(mainAxisSize: MainAxisSize.min, children: children)
        : Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}

class _AnalogDialPainter extends CustomPainter {
  _AnalogDialPainter({required this.now, required this.ink});

  final DateTime now;
  final _BedsideInk ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;

    canvas.drawCircle(
      center,
      radius - 2,
      Paint()
        ..color = ink.soft.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // 12 marcas de hora.
    for (var i = 0; i < 12; i++) {
      final a = (i * 30 - 90) * math.pi / 180;
      final r0 = radius * (i % 3 == 0 ? 0.80 : 0.86);
      final r1 = radius * 0.93;
      canvas.drawLine(
        center + Offset(math.cos(a) * r0, math.sin(a) * r0),
        center + Offset(math.cos(a) * r1, math.sin(a) * r1),
        Paint()
          ..color = ink.soft
          ..strokeWidth = i % 3 == 0 ? 2.5 : 1.5
          ..strokeCap = StrokeCap.round,
      );
    }

    final hourAngle =
        ((now.hour % 12 + now.minute / 60.0) * 30 - 90) * math.pi / 180;
    final minAngle = (now.minute * 6 - 90) * math.pi / 180;

    canvas.drawLine(
      center,
      center +
          Offset(math.cos(hourAngle) * radius * 0.48, math.sin(hourAngle) * radius * 0.48),
      Paint()
        ..color = ink.main
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center,
      center +
          Offset(math.cos(minAngle) * radius * 0.72, math.sin(minAngle) * radius * 0.72),
      Paint()
        ..color = ink.soft
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 5, Paint()..color = ink.main);
  }

  @override
  bool shouldRepaint(_AnalogDialPainter old) =>
      old.now.minute != now.minute ||
      old.now.hour != now.hour ||
      old.ink.main != ink.main;
}

class _BedsideBarsPainter extends CustomPainter {
  _BedsideBarsPainter({required this.phase, required this.color});

  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 8;
    const gap = 16.0;
    final barW = ((size.width - gap * (count - 1)) / count).clamp(6.0, 18.0);
    final totalW = count * barW + (count - 1) * gap;
    final startX = (size.width - totalW) / 2;

    for (var i = 0; i < count; i++) {
      final wave = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(phase + i * 0.9));
      final h = (size.height * wave).clamp(14.0, size.height);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(startX + i * (barW + gap), size.height - h, barW, h),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BedsideBarsPainter old) =>
      old.phase != phase || old.color != color;
}

extension on StyleTones {
  StyleTones copyWithWhite() => StyleTones(
    played: played,
    remaining: remaining,
    ink: Colors.white,
    inkSoft: Colors.white70,
    chip: Colors.white.withValues(alpha: 0.14),
  );
}
