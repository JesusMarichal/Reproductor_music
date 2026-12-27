// Nuevo servicio basado en audio_service para notificación y controles del sistema.
// Conservamos la interfaz anterior (métodos play/pause/etc) para minimizar cambios
// en controladores y vistas existentes.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart' as a;
import 'package:audio_session/audio_session.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/song.dart';
import 'crossfade_player.dart';
import 'notification_artwork.dart';

const AudioLoadConfiguration _audioLoadConfiguration = AudioLoadConfiguration(
  androidLoadControl: AndroidLoadControl(
    // Buffer mínimo (12s) para gestión balanceada
    minBufferDuration: Duration(seconds: 12),
    maxBufferDuration: Duration(seconds: 40),
    // INICIO RÁPIDO: Solo 500ms para empezar a sonar
    bufferForPlaybackDuration: Duration(milliseconds: 500),
    // RECUPERACIÓN RÁPIDA: Solo 1s para volver a sonar si se traba
    bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1000),
    prioritizeTimeOverSizeThresholds: true,
    backBufferDuration: Duration(seconds: 20),
  ),
  darwinLoadControl: DarwinLoadControl(
    preferredForwardBufferDuration: Duration(seconds: 10),
  ),
);

/// Handler que integra JustAudio con audio_service para exponer estado a
/// notificaciones del sistema (Android) y controles externos.
class _MyAudioHandler extends a.BaseAudioHandler
    with a.QueueHandler, a.SeekHandler {
  // Dos reproductores internos que se alternan para mezclar una pista con la
  // siguiente (crossfade). La interfaz sigue hablando con `_player` igual que
  // antes: siempre representa al reproductor que está sonando.
  final CrossfadePlayer _player = CrossfadePlayer(
    createPlayer: () =>
        AudioPlayer(audioLoadConfiguration: _audioLoadConfiguration),
  );
  String? _lastQueueSignature; // Para evitar reconstituir la cola idéntica.

  /// Se incrementa en cada `setQueueFromSongs`: sólo la llamada más reciente
  /// puede dar por buena la cola o limpiarla si falla. Una llamada anterior
  /// que se interrumpe no debe vaciar la cola que montó la siguiente.
  int _queueGeneration = 0;
  bool _playingBeforeInterruption = false;
  bool _resettingAfterQueueEnd = false;

  /// La cola de audio se identifica por URI, pero la carátula incrustada se
  /// consulta por id de MediaStore: hace falta el puente entre ambos.
  final Map<String, String> _songIdByUri = {};

  /// Carátula remota (iTunes) ya conocida, por URI de la pista.
  final Map<String, String> _remoteArtByUri = {};

  // Callbacks y estado para favoritos
  Future<void> Function(String)? onFavoriteToggled;
  Set<String> _favorites = {};

  static const _favoriteAction = a.MediaControl(
    androidIcon: 'drawable/ic_action_favorite_border',
    label: 'Favorito',
    action: a.MediaAction.custom,
    customAction: a.CustomMediaAction(name: 'favorite'),
  );

  static const _unfavoriteAction = a.MediaControl(
    androidIcon: 'drawable/ic_action_favorite',
    label: 'Quitar favorito',
    action: a.MediaAction.custom,
    customAction: a.CustomMediaAction(name: 'unfavorite'),
  );

  _MyAudioHandler() {
    _notifyPlaybackEvents();
    _listenForDurationChanges();
    _listenForCurrentSongChanges();
    _initSession();
    // logs y monitor debug opcional desactivado para release.
  }

  void updateFavorites(Set<String> favs) {
    _favorites = favs;
    _broadcastState();
  }

  Future<void> _initSession() async {
    try {
      final session = await AudioSession.instance;
      // Configuración afinada para reproducción de música (convenience preset).
      await session.configure(const AudioSessionConfiguration.music());

      // Asegurar atributos directos para Android (latencia estable / routing adecuado).
      await _player.setAndroidAudioAttributes(
        const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media,
        ),
      );

      // Pausar cuando se desconectan auriculares / salida cambia.
      session.becomingNoisyEventStream.listen((_) {
        if (_player.playing) {
          pause();
        }
      });

      // Manejo básico de interrupciones (llamadas, alarmas, etc.).
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              if (_player.playing) {
                _playingBeforeInterruption = true;
                pause();
              }
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              if (_playingBeforeInterruption) {
                play();
                _playingBeforeInterruption = false;
              }
              break;
          }
        }
      });
    } catch (e) {
      debugPrint('AudioSession init error: $e');
    }
  }

  // Mapea eventos del reproductor a PlaybackState para que audio_service
  // construya una notificación con controles dinámicos.
  void _notifyPlaybackEvents() {
    // Log ligero de estados (útil para depurar bloqueos de buffer/ready)
    _player.playerStateStream.listen(
      (state) {
        debugPrint(
          'PlayerState -> playing=${state.playing} processing=${state.processingState}',
        );
        if (state.playing &&
            state.processingState != ProcessingState.completed &&
            state.processingState != ProcessingState.idle) {
          WakelockPlus.enable();
        } else {
          WakelockPlus.disable();
        }

        // Al acabar la última pista, just_audio deja `playing == true` y la
        // posición clavada al final: la interfaz se queda como si la canción
        // estuviese terminando indefinidamente. Rebobinamos al principio de
        // la cola y en pausa, que es el estado en reposo esperado.
        if (state.processingState == ProcessingState.completed &&
            _player.loopMode == LoopMode.off) {
          _resetAfterQueueEnd();
        }

        _broadcastState();
      },
      onError: (Object e, StackTrace st) {
        debugPrint('playerStateStream error: $e');
        debugPrint('$st');
      },
    );

    // Saltos de posición / cambios de pista: refrescan la barra de la notificación.
    _player.positionDiscontinuityStream.listen((_) => _broadcastState());
  }

  /// Deja el reproductor listo para volver a empezar tras terminar la cola.
  ///
  /// Se protege con una bandera porque el propio `seek` vuelve a emitir
  /// estados y volveríamos a entrar aquí.
  Future<void> _resetAfterQueueEnd() async {
    if (_resettingAfterQueueEnd) return;
    _resettingAfterQueueEnd = true;
    try {
      await _player.pause();
      // Con una cola de varias pistas volvemos a la primera; con una sola
      // fuente basta con rebobinar.
      if (_player.sequence.isNotEmpty) {
        await _player.seek(Duration.zero, index: 0);
      } else {
        await _player.seek(Duration.zero);
      }
    } catch (e) {
      debugPrint('No se pudo reiniciar la cola al terminar: $e');
    } finally {
      _resettingAfterQueueEnd = false;
      _broadcastState();
    }
  }

  void _broadcastState() {
    final playing = _player.playing;
    final processingState = () {
      switch (_player.processingState) {
        case ProcessingState.idle:
          return a.AudioProcessingState.idle;
        case ProcessingState.loading:
          return a.AudioProcessingState.loading;
        case ProcessingState.buffering:
          return a.AudioProcessingState.buffering;
        case ProcessingState.ready:
          return a.AudioProcessingState.ready;
        case ProcessingState.completed:
          return a.AudioProcessingState.completed;
      }
    }();

    // Determinar ícono de favorito. El id del MediaItem es la URI del
    // archivo; los favoritos se guardan por id de canción.
    final currentId = _currentSongId();
    final isFav = currentId != null && _favorites.contains(currentId);

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          // Layout: [Prev] [Play/Pause] [Next] [Favorite]
          a.MediaControl.skipToPrevious,
          if (playing) a.MediaControl.pause else a.MediaControl.play,
          a.MediaControl.skipToNext,
          if (currentId != null) (isFav ? _unfavoriteAction : _favoriteAction),
        ],
        // Indices para la vista compacta (notificación colapsada)
        // Mostramos: Prev, Play/Pause, Next
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: {
          a.MediaAction.seek, // Habilita la barra de búsqueda (seeking)
          a.MediaAction.seekForward,
          a.MediaAction.seekBackward,
        },
        processingState: processingState,
        playing: playing,
        speed: _player.speed,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        queueIndex: _player.currentIndex,
      ),
    );
  }

  /// Id de canción (el mismo con el que se guardan los favoritos) de la pista
  /// en curso, o null si no se conoce.
  String? _currentSongId() {
    final index = _player.currentIndex;
    if (index == null || index < 0 || index >= queue.value.length) return null;
    return _songIdByUri[queue.value[index].id];
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    debugPrint('AudioService customAction: $name');
    if (name == 'favorite' || name == 'unfavorite') {
      final id = _currentSongId();
      if (id != null && onFavoriteToggled != null) {
        await onFavoriteToggled!(id);
      }
    }
    super.customAction(name, extras);
  }

  void _listenForDurationChanges() {
    _player.durationStream.listen((duration) {
      final index = _player.currentIndex;
      if (index == null || index < 0 || index >= queue.value.length) return;
      final oldItem = queue.value[index];
      final newItem = oldItem.copyWith(duration: duration);
      final newQueue = [...queue.value];
      newQueue[index] = newItem;
      queue.add(newQueue);
      mediaItem.add(newItem);
    });
  }

  void _listenForCurrentSongChanges() {
    _player.currentIndexStream.listen((index) {
      if (index == null || index < 0 || index >= queue.value.length) return;
      final item = queue.value[index];
      mediaItem.add(item);
      _broadcastState(); // Update favorites state when song changes
      _attachArtwork(index, item);
    });
  }

  /// Resuelve la carátula de la pista en curso a un fichero que Android pueda
  /// abrir y la publica en la notificación.
  ///
  /// Se hace aquí, y no al montar la cola, para no leer la carátula de cada
  /// canción de la biblioteca: sólo interesa la que se está escuchando.
  Future<void> _attachArtwork(int index, a.MediaItem item) async {
    final songId = _songIdByUri[item.id];
    if (songId == null) return;

    final uri = await NotificationArtwork.instance.resolve(
      songId,
      remoteArtworkUrl: _remoteArtByUri[item.id],
    );
    if (uri == null || uri == item.artUri) return;

    // La pista puede haber cambiado mientras se resolvía.
    if (_player.currentIndex != index) return;
    if (index >= queue.value.length || queue.value[index].id != item.id) return;

    final updated = item.copyWith(artUri: uri);
    final newQueue = [...queue.value];
    newQueue[index] = updated;
    queue.add(newQueue);
    mediaItem.add(updated);
  }

  // ---- Métodos de control ----
  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    return super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async => _player.seekToNext();

  @override
  Future<void> skipToPrevious() async => _player.seekToPrevious();

  /// Activa o desactiva la mezcla entre canciones y su duración.
  void setCrossfade({required bool enabled, required Duration duration}) {
    _player.configureCrossfade(enabled: enabled, duration: duration);
  }

  // ---- Manejo de la cola ----
  Future<void> setQueueFromUris(List<String> uris) async {
    try {
      final items = <a.MediaItem>[
        for (final uri in uris)
          a.MediaItem(
            id: uri,
            title: _fileNameFallback(uri),
            artist: 'Desconocido',
          ),
      ];
      queue.add(items);

      List<AudioSource> buildChildren() => [
        for (final i in items)
          AudioSource.uri(
            Uri.parse(i.id),
            tag:
                i, // Tag MediaItem para poder identificar pista actual fuera de índice fijo.
          ),
      ];

      final currentIndex = _player.currentIndex;
      final currentPosition = _player.position;
      if (currentIndex != null &&
          currentIndex >= 0 &&
          currentIndex < items.length) {
        await _player.setQueue(
          buildChildren,
          initialIndex: currentIndex,
          initialPosition: currentPosition,
          preload: true,
        );
        // Prepara el primer frame para inicio instantáneo
        await _player.load();
      } else {
        await _player.setQueue(buildChildren, preload: true);
        await _player.load();
      }
    } catch (e) {
      debugPrint('AudioHandler.setQueueFromUris error: $e');
    }
  }

  /// Construye la cola con metadatos ricos desde Song para notificación.
  Future<void> setQueueFromSongs(List<Song> songs) async {
    final playable = songs.where((s) => s.uri != null).toList();
    final signature = playable.map((s) => s.uri!).join('|');
    // Evitar reconstruir la cola si es idéntica (reduce cortes / buffering al volver a vistas).
    if (_lastQueueSignature == signature &&
        queue.value.length == playable.length) {
      return;
    }
    final generation = ++_queueGeneration;
    _songIdByUri.clear();
    _remoteArtByUri.clear();
    for (final s in playable) {
      _songIdByUri[s.uri!] = s.id;
      final art = s.artworkUrl;
      if (art != null && art.isNotEmpty) _remoteArtByUri[s.uri!] = art;
    }

    final items = <a.MediaItem>[
      for (final s in playable)
        a.MediaItem(
          id: s.uri!,
          title: s.title,
          // Mismo texto que muestra la app: MediaStore devuelve '<unknown>',
          // que ya se normaliza a null en el repositorio.
          artist: s.artist ?? 'Artista desconocido',
          album: s.album,
          // La carátula no se pone aquí: la URI de MediaStore falla cuando el
          // archivo no lleva imagen incrustada. La resuelve `_attachArtwork`
          // para la pista en curso, con respaldo al logo de la app.
          duration: s.duration != null
              ? Duration(milliseconds: s.duration!)
              : null,
        ),
    ];
    queue.add(items);

    List<AudioSource> buildChildren() => [
      for (final i in items)
        AudioSource.uri(
          Uri.parse(i.id),
          tag:
              i, // Tag MediaItem para mapear favoritos incluso si la cola es subset.
        ),
    ];
    try {
      await _player.setQueue(buildChildren, preload: true);
      // Preparar en background para que el primer play sea inmediato.
      await _player.load();
      if (generation == _queueGeneration) _lastQueueSignature = signature;
    } catch (e) {
      // Interrumpida por una cola más nueva: no es un error real.
      if (generation != _queueGeneration) return;
      debugPrint(
        'AudioHandler.setQueueFromSongs: failed to set audio source: $e',
      );
      // Limpia la cola para evitar estado inconsistente y propaga el error
      // para que los controladores superiores decidan qué hacer.
      queue.add([]);
      _lastQueueSignature = null;
      // Re-throw para que los callers que esperan un error lo reciban.
      rethrow;
    }
  }

  Future<void> playIndex(int index) async {
    try {
      await _player.playIndex(index);
    } catch (e) {
      debugPrint('AudioHandler.playIndex error: $e');
    }
  }

  /// Mueve una pista dentro de la cola, en el reproductor y en la cola que
  /// publica la notificación, para que ambas sigan alineadas por índice.
  Future<void> moveQueueItem(int from, int to) async {
    final items = [...queue.value];
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= items.length ||
        to >= items.length) {
      return;
    }
    items.insert(to, items.removeAt(from));
    queue.add(items);
    // La cola ya no coincide con la lista original: si se vuelve a pedir,
    // se reconstruye.
    _lastQueueSignature = null;
    try {
      await _player.moveAudioSource(from, to);
    } catch (e) {
      debugPrint('AudioHandler.moveQueueItem error: $e');
    }
  }

  Future<void> removeSongFromQueue(String? uri) async {
    if (uri == null) return;
    final items = [...queue.value];
    final index = items.indexWhere((item) => item.id == uri);
    if (index == -1) return;
    try {
      await _player.removeAudioSourceAt(index);
      items.removeAt(index);
      queue.add(items);
      _lastQueueSignature = null;
      _songIdByUri.remove(uri);
      _remoteArtByUri.remove(uri);
    } catch (error) {
      debugPrint('No se pudo quitar la canción de la cola: $error');
    }
  }

  Future<void> playUri(String uri) async {
    try {
      final item = a.MediaItem(
        id: uri,
        title: _fileNameFallback(uri),
        artist: 'Artista desconocido',
      );
      queue.add([item]);
      mediaItem.add(item);
      _lastQueueSignature = null;
      await _player.setQueue(
        () => [AudioSource.uri(Uri.parse(uri), tag: item)],
        preload: true,
      );
      await _player.load();
      await _player.play();
    } catch (e) {
      debugPrint('AudioHandler.playUri error: $e');
    }
  }

  String _fileNameFallback(String uri) {
    try {
      final parts = Uri.parse(uri).pathSegments;
      if (parts.isNotEmpty) return parts.last;
    } catch (_) {}
    return 'Pista';
  }

  Future<void> dispose() async {
    // _stallTimer no existe en release.
    await _player.dispose();
  }
}

/// Fachada para mantener compatibilidad con el controlador existente.
/// Internamente usa audio_service para mostrar la notificación.
class AudioService {
  static a.AudioHandler? _handler; // Singleton una vez inicializado.
  final _MyAudioHandler _internalHandler;

  AudioService._(this._internalHandler);

  factory AudioService() {
    if (_handler is _MyAudioHandler) {
      return AudioService._(_handler as _MyAudioHandler);
    }
    throw StateError('El servicio de audio aún no está inicializado.');
  }

  static Future<void> initForNotifications() async {
    if (_handler != null) return; // Ya inicializado.
    _handler = await AudioServiceInit.init(builder: () => _MyAudioHandler());
  }

  CrossfadePlayer get player => (_internalHandler)._player;

  Future<void> setQueue(List<String> uris) =>
      _internalHandler.setQueueFromUris(uris);
  Future<void> setQueueFromSongs(List<Song> songs) =>
      _internalHandler.setQueueFromSongs(songs);
  void setCrossfade({required bool enabled, required Duration duration}) =>
      _internalHandler.setCrossfade(enabled: enabled, duration: duration);
  Future<void> removeSongFromQueue(String? uri) =>
      _internalHandler.removeSongFromQueue(uri);
  Future<void> playIndex(int index) => _internalHandler.playIndex(index);
  Future<void> moveQueueItem(int from, int to) =>
      _internalHandler.moveQueueItem(from, to);
  Future<void> playUri(String uri) => _internalHandler.playUri(uri);
  Future<void> pause() => _internalHandler.pause();
  Future<void> play() => _internalHandler.play();
  Future<void> seek(Duration position) => _internalHandler.seek(position);
  Future<void> next() => _internalHandler.skipToNext();
  Future<void> previous() => _internalHandler.skipToPrevious();
  Future<void> stop() => _internalHandler.stop();
  Future<void> dispose() => _internalHandler.dispose();

  void updateFavorites(Set<String> favs) =>
      _internalHandler.updateFavorites(favs);
  void setFavoriteCallback(Future<void> Function(String) callback) {
    _internalHandler.onFavoriteToggled = callback;
  }
}

/// Wrapper para inicialización con configuración de notificación.
class AudioServiceInit {
  static Future<a.AudioHandler> init({
    required a.AudioHandler Function() builder,
  }) {
    return a.AudioService.init(
      builder: builder,
      config: const a.AudioServiceConfig(
        androidNotificationChannelId: 'com.kissmusic.playback',
        androidNotificationChannelName: 'Kiss Music',
        // Mantiene el servicio en primer plano tras una pausa breve. Android
        // puede matar un servicio cuya prioridad baja en segundo plano y
        // bloquear su reinicio desde la notificación.
        androidStopForegroundOnPause: false,
        // Usar un icono de notificación dedicado (blanco y fondo transparente)
        // para evitar que el launcher adaptive icon muestre un recuadro/forma
        // alrededor del icono en la notificación.
        androidNotificationIcon: 'drawable/ic_stat_music',
      ),
    );
  }
}
