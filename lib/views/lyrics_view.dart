import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/home_controller.dart';
import '../controllers/lyrics_controller.dart';
import '../models/lyrics.dart';
import '../models/song.dart';

class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.tint});

  final Color tint;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final _scroll = ScrollController();
  List<GlobalKey> _lineKeys = [];
  LyricsDocument? _keyedDocument;
  int _lastActive = -2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final song = context.read<HomeController>().currentSong;
      if (song != null) context.read<LyricsController>().load(song);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _recenter(int index) {
    if (index < 0 || index >= _lineKeys.length || index == _lastActive) return;
    _lastActive = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _lineKeys[index].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          alignment: 0.38,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final lyrics = context.watch<LyricsController>();
    final song = home.currentSong;
    if (song != null && lyrics.song?.id != song.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) lyrics.load(song);
      });
    }
    final document = lyrics.song?.id == song?.id ? lyrics.document : null;
    if (document != _keyedDocument) {
      _keyedDocument = document;
      _lineKeys = List.generate(
        document?.lines.length ?? 0,
        (_) => GlobalKey(),
      );
      _lastActive = -2;
    }
    final player = home.audioService.player;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [widget.tint, const Color(0xFF141319), Colors.black],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Volver al reproductor',
                      color: Colors.white,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song?.title ?? 'Letra',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            song?.artist ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Ajustar sincronía',
                      color: Colors.white,
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: document?.isTimed == true
                          ? () => _showOffset(context, lyrics)
                          : null,
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Opciones de letra',
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: Colors.white,
                      ),
                      onSelected: (value) {
                        if (value == 'retry' && song != null) {
                          lyrics.load(song, refresh: true);
                        } else if (value == 'edit') {
                          _showEditor(context, lyrics);
                        } else if (value == 'clear') {
                          lyrics.clearManual();
                        } else if (value.startsWith('source:')) {
                          lyrics.selectSource(value.substring(7));
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          enabled: false,
                          child: Text('Fuente de letra'),
                        ),
                        const PopupMenuItem(
                          value: 'source:auto',
                          child: Text('Automática'),
                        ),
                        const PopupMenuItem(
                          value: 'source:local',
                          child: Text('Archivo local'),
                        ),
                        const PopupMenuItem(
                          value: 'source:remote',
                          child: Text('LRCLIB'),
                        ),
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: 'retry',
                          child: Text('Buscar de nuevo'),
                        ),
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Pegar o editar letra'),
                        ),
                        if (document?.source == 'Letra personalizada')
                          const PopupMenuItem(
                            value: 'clear',
                            child: Text('Quitar letra personalizada'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: song == null
                    ? const Center(child: Text('No hay canción seleccionada'))
                    : lyrics.loading
                    ? const Center(child: CircularProgressIndicator())
                    : document == null
                    ? _EmptyLyrics(
                        failed: lyrics.failed,
                        onRetry: () => lyrics.load(song, refresh: true),
                        onEdit: () => _showEditor(context, lyrics),
                      )
                    : StreamBuilder<Duration>(
                        stream: player.positionStream,
                        initialData: player.position,
                        builder: (context, snapshot) {
                          final position = snapshot.data ?? Duration.zero;
                          final active = document.activeIndex(
                            position,
                            offset: Duration(milliseconds: lyrics.offsetMs),
                          );
                          _recenter(active);
                          return SingleChildScrollView(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(26, 68, 26, 190),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var i = 0; i < document.lines.length; i++)
                                  Padding(
                                    key: _lineKeys[i],
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: document.lines[i].time == null
                                          ? null
                                          : () {
                                              final target =
                                                  document.lines[i].time! -
                                                  Duration(
                                                    milliseconds:
                                                        lyrics.offsetMs,
                                                  );
                                              home.audioService.seek(
                                                target < Duration.zero
                                                    ? Duration.zero
                                                    : target,
                                              );
                                            },
                                      child: _LyricText(
                                        line: document.lines[i],
                                        position:
                                            position +
                                            Duration(
                                              milliseconds: lyrics.offsetMs,
                                            ),
                                        active: i == active,
                                        dimmed: document.isTimed && i != active,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (document != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 8, 26, 18),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.music_note_rounded,
                        color: Colors.white54,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        document.source,
                        style: const TextStyle(color: Colors.white60),
                      ),
                      const Spacer(),
                      if (document.isTimed)
                        const Text(
                          'Toca una línea para saltar',
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showOffset(
    BuildContext context,
    LyricsController lyrics,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF24222A),
      builder: (_) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Ajustar sincronía',
                  style: TextStyle(color: Colors.white, fontSize: 20),
                ),
                const SizedBox(height: 12),
                Text(
                  '${lyrics.offsetMs > 0 ? '+' : ''}${lyrics.offsetMs} ms',
                  style: const TextStyle(color: Colors.white70),
                ),
                Slider(
                  value: lyrics.offsetMs.toDouble(),
                  min: -10000,
                  max: 10000,
                  divisions: 400,
                  onChanged: (value) {
                    lyrics.setOffset(value.round());
                    update(() {});
                  },
                ),
                TextButton(
                  onPressed: () {
                    lyrics.setOffset(0);
                    update(() {});
                  },
                  child: const Text('Restablecer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showEditor(
    BuildContext context,
    LyricsController lyrics,
  ) async {
    var draft = await lyrics.manualText() ?? '';
    if (!context.mounted) return;
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Letra personalizada'),
        content: SizedBox(
          width: 520,
          child: TextFormField(
            initialValue: draft,
            onChanged: (value) => draft = value,
            autofocus: true,
            maxLines: 16,
            minLines: 8,
            decoration: const InputDecoration(
              hintText: '[00:12.50] Primera línea\n[00:18.20] Segunda línea',
              helperText: 'Acepta LRC sincronizado o texto normal',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, draft),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (text == null) return;
    try {
      await lyrics.saveManual(text);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la letra')),
        );
      }
    }
  }
}

class _LyricText extends StatelessWidget {
  const _LyricText({
    required this.line,
    required this.position,
    required this.active,
    required this.dimmed,
  });

  final LyricLine line;
  final Duration position;
  final bool active;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: dimmed ? Colors.white54 : Colors.white,
      fontFamily: 'Manrope',
      fontSize: 29,
      height: 1.23,
      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
    );
    if (line.words.isEmpty || !active) {
      return AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 220),
        style: style,
        child: Text(line.text.isEmpty ? '♪' : line.text),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          for (final word in line.words)
            TextSpan(
              text: word.text,
              style: TextStyle(
                color: position >= word.time ? Colors.white : Colors.white54,
              ),
            ),
        ],
      ),
      style: style,
    );
  }
}

class _EmptyLyrics extends StatelessWidget {
  const _EmptyLyrics({
    required this.failed,
    required this.onRetry,
    required this.onEdit,
  });

  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lyrics_outlined, color: Colors.white54, size: 48),
          const SizedBox(height: 14),
          Text(
            failed ? 'No se pudo cargar la letra' : 'Letra no disponible',
            style: const TextStyle(color: Colors.white, fontSize: 20),
          ),
          const SizedBox(height: 16),
          TextButton(onPressed: onRetry, child: const Text('Buscar de nuevo')),
          TextButton(onPressed: onEdit, child: const Text('Pegar letra')),
        ],
      ),
    ),
  );
}

class LyricsStageExcerpt extends StatelessWidget {
  const LyricsStageExcerpt({
    super.key,
    required this.song,
    required this.color,
  });

  final Song song;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final lyrics = context.watch<LyricsController>();
    final document = lyrics.song?.id == song.id ? lyrics.document : null;
    if (document == null) {
      return Text(
        lyrics.loading ? 'Buscando letra…' : 'Toca para ver la letra',
        style: TextStyle(
          color: color,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      );
    }
    if (!document.isTimed) {
      return Text(
        document.lines.take(3).map((line) => line.text).join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
      );
    }
    final player = context.read<HomeController>().audioService.player;
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      initialData: player.position,
      builder: (context, snapshot) {
        final index = document.activeIndex(
          snapshot.data ?? Duration.zero,
          offset: Duration(milliseconds: lyrics.offsetMs),
        );
        final current = index < 0 ? 0 : index;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              document.lines[current].text.isEmpty
                  ? '♪'
                  : document.lines[current].text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 27,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (current + 1 < document.lines.length)
              Text(
                document.lines[current + 1].text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color.withValues(alpha: 0.55),
                  fontSize: 19,
                ),
              ),
          ],
        );
      },
    );
  }
}
