import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart' as a;

import '../models/song.dart';
import 'base_controller.dart';
import '../repositories/music_repository.dart';
import '../repositories/favorites_repository.dart';
import '../services/artwork_cache.dart';
import '../services/audio_service.dart';
import '../services/metadata_service.dart';

class HomeController extends BaseController {
  List<Song> songs = [];
  Song? currentSong;
  int currentIndex = -1;
  bool isLoading = false;
  bool permissionGranted = true;
  // Identificador de playlist mixta actualmente en reproducción (si aplica)
  String? currentMixedPlaylistId;
  String? currentMixedPlaylistTitle;

  /// Origen de la cola en curso ("Todas las canciones", el nombre de la
  /// lista...). Lo muestra el reproductor en "Reproduciendo desde".
  String? queueTitle;
  // Flag para evitar abrir múltiples instancias de PlayerView
  bool playerViewOpen = false;

  /// Carga inicial de canciones. Notifica a los listeners para que la UI
  /// pueda actualizarse sin reconstruir widgets enteros innecesariamente.
  final MusicRepository _repo = MusicRepository();
  final FavoritesRepository _favRepo = FavoritesRepository();
  Set<String> favorites = {};
  Map<String, String> _renamedSongs =
      {}; // Mapa para persistencia: ID -> Nuevo Título
  final AudioService audioService = AudioService();

  // Mezcla entre canciones (crossfade), al estilo de Mochy Music.
  static const String _crossfadeEnabledKey = 'crossfade_enabled';
  static const String _crossfadeSecondsKey = 'crossfade_duration_seconds';
  bool crossfadeEnabled = true;
  int crossfadeSeconds = 5;

  /// Indica en tiempo real si dos canciones se están mezclando en este instante.
  bool get isCrossfading => audioService.player.isCrossfading;

  /// Escuchable para mostrar el indicador "Mezclando…" sin reconstruir vistas.
  ValueListenable<bool> get isCrossfadingListenable =>
      audioService.player.isCrossfadingListenable;

  StreamSubscription<SequenceState?>? _currentIndexSub;
  StreamSubscription? _playerStateSub;

  HomeController() {
    // Bind to the player's streams so the controller stays in sync when the
    // user uses next/previous or the player advances automatically.
    _bindPlayer();
    _loadFavorites();
    _loadRenamedSongs();
    _loadAudioSettings();
  }

  Future<void> _loadAudioSettings() async {
    final prefs = await SharedPreferences.getInstance();
    crossfadeEnabled = prefs.getBool(_crossfadeEnabledKey) ?? true;
    crossfadeSeconds = (prefs.getInt(_crossfadeSecondsKey) ?? 5).clamp(1, 30);
    audioService.setCrossfade(
      enabled: crossfadeEnabled,
      duration: Duration(seconds: crossfadeSeconds),
    );
    notifyListeners();
  }

  /// Activa o desactiva la mezcla suave al pasar de una canción a la siguiente.
  Future<void> setCrossfadeEnabled(bool enabled) async {
    crossfadeEnabled = enabled;
    audioService.setCrossfade(
      enabled: crossfadeEnabled,
      duration: Duration(seconds: crossfadeSeconds),
    );
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_crossfadeEnabledKey, enabled);
  }

  /// Duración de la mezcla en segundos (1–30).
  Future<void> setCrossfadeSeconds(int seconds) async {
    final clamped = seconds.clamp(1, 30);
    if (clamped == crossfadeSeconds) return;
    crossfadeSeconds = clamped;
    audioService.setCrossfade(
      enabled: crossfadeEnabled,
      duration: Duration(seconds: crossfadeSeconds),
    );
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_crossfadeSecondsKey, crossfadeSeconds);
  }

  Future<void> _loadRenamedSongs() async {
    final prefs = await SharedPreferences.getInstance();
    final String? stored = prefs.getString('renamed_songs_map');
    if (stored != null) {
      try {
        _renamedSongs = Map<String, String>.from(jsonDecode(stored));
      } catch (e) {
        debugPrint('Error cargando nombres renombrados: $e');
      }
    }
  }

  Future<void> _saveRenamedSongs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('renamed_songs_map', jsonEncode(_renamedSongs));
  }

  Future<void> _loadFavorites() async {
    favorites = await _favRepo.loadFavorites();
    audioService.updateFavorites(favorites);
    notifyListeners();
  }

  void _bindPlayer() {
    final player = audioService.player;

    // Configurar callback para toggle desde notificación
    audioService.setFavoriteCallback((id) => toggleFavoriteById(id));
    // Inicializar favoritos en el servicio
    audioService.updateFavorites(favorites);

    // Mapea canción actual basándonos en la etiqueta MediaItem (id = uri),
    // para que funcione aunque la cola activa sea un subconjunto (favoritos).
    _currentIndexSub = player.sequenceStateStream.listen((seqState) {
      try {
        final tag = seqState.currentSource?.tag;
        if (tag is a.MediaItem) {
          final uri = tag.id;
          final idx = songs.indexWhere((s) => s.uri == uri);
          currentIndex =
              idx; // puede ser -1 si la cola no pertenece a "songs" completa
          currentSong = idx != -1 ? songs[idx] : null;
          // Precarga la carátula grande: así el reproductor la tiene lista
          // al abrirse y no aparece a mitad de la transición.
          if (currentSong != null) ArtworkCache.instance.load(currentSong!);
          notifyListeners();
        }
      } catch (_) {
        // Fallback: mantener estado actual
      }
    });

    // Keep UI updated for play/pause state changes.
    _playerStateSub = player.playerStateStream.listen((_) {
      notifyListeners();
    });
  }

  bool isFavorite(String id) => favorites.contains(id);

  Future<void> toggleFavoriteById(String id) async {
    if (id.isEmpty) return;
    if (favorites.contains(id)) {
      favorites.remove(id);
    } else {
      favorites.add(id);
    }
    await _favRepo.saveFavorites(favorites);
    audioService.updateFavorites(favorites);
    notifyListeners();
  }

  Future<void> loadSongs() async {
    isLoading = true;
    notifyListeners();
    // First try to obtain permission status; we will request if needed but
    // keep the UI responsive while the permission dialog is shown.
    final granted = await _repo.ensurePermissions();
    permissionGranted = granted;

    // Fetch songs (the repository may request permissions internally if needed).
    songs = await _repo.fetchAll();

    // If we got songs, prepare the audio queue so playback is immediate and
    // seamless (avoids blocking later when starting playback).
    if (songs.isNotEmpty) {
      // Aplicar renombrados guardados
      if (_renamedSongs.isNotEmpty) {
        for (int i = 0; i < songs.length; i++) {
          if (_renamedSongs.containsKey(songs[i].id)) {
            songs[i] = songs[i].copyWith(title: _renamedSongs[songs[i].id]);
          }
        }
      }
    }

    // La lista se muestra ya: preparar la cola carga la primera pista en el
    // reproductor y puede tardar varios segundos, y antes se esperaba a que
    // terminase para quitar el indicador de carga. Si el usuario toca una
    // canción antes, `playAt` vuelve a montar la cola igualmente.
    isLoading = false;
    notifyListeners();

    // Una actualización de la biblioteca no debe reemplazar la fuente de
    // audio que está sonando (ni la cola que quedó pausada).
    if (songs.isNotEmpty && audioService.player.sequence.isEmpty) {
      audioService.setQueueFromSongs(songs).catchError((Object e) {
        debugPrint('No se pudo preparar la cola: $e');
      });
    }

    // Iniciar mejora de carátulas en segundo plano (Metadata - No AI)
    _startArtworkEnhancement();
  }

  /// Incorpora archivos recién guardados sin reconstruir la cola que suena.
  Future<void> refreshDownloadedSongs() async {
    final updated = await _repo.fetchAll();
    for (var i = 0; i < updated.length; i++) {
      final renamed = _renamedSongs[updated[i].id];
      if (renamed != null) {
        updated[i] = updated[i].copyWith(title: renamed);
      }
    }
    songs = updated;
    if (currentSong != null) {
      currentIndex = songs.indexWhere((song) => song.uri == currentSong!.uri);
      if (currentIndex != -1) currentSong = songs[currentIndex];
    }
    notifyListeners();
  }

  /// Tarea en segundo plano que usa MetadataService para buscar carátulas faltantes
  Future<void> _startArtworkEnhancement() async {
    // Evitamos re-procesar si ya tenemos imágenes
    final missingArt = songs.where((s) => s.albumId == null).toList();
    if (missingArt.isEmpty) return;

    // Procesamos en lotes pequeños para no saturar
    final metadataService = MetadataService();

    for (final song in missingArt) {
      if (!permissionGranted) break; // Detener si se revocan permisos

      // Construimos término de búsqueda: "Artista - Título"
      final query = '${song.artist ?? ""} ${song.title}'.trim();
      if (query.isEmpty) continue;

      final result = await metadataService.fetchMetadata(query);
      if (result != null && result.artworkUrl != null) {
        // Encontramos carátula HD!
        // Nota: Idealmente guardaríamos esto en disco o base de datos local.
        // Por ahora lo asignamos en memoria (se perderá al reiniciar app,
        // pero sirve para demostrar la funcionalidad "en vivo").

        // Como Song es immutable, reemplazamos en la lista
        final index = songs.indexOf(song);
        if (index != -1) {
          songs[index] = song.copyWith(artworkUrl: result.artworkUrl);
          // La pista en curso es otra instancia: sin esto el reproductor y la
          // notificación seguirían con la carátula vieja.
          if (currentSong?.id == song.id) {
            currentSong = songs[index];
            ArtworkCache.instance.load(currentSong!);
          }
          // Notificar actualización visual
          notifyListeners();

          debugPrint(
            'Metadata: Carátula encontrada para "${song.title}": ${result.artworkUrl}',
          );
        }
      }
      // Pequeña pausa para no floodear la API
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= songs.length) return;
    final song = songs[index];
    if (song.uri == null) return;
    // Si se reproduce directamente desde la vista general, limpiar indicador mixto
    currentMixedPlaylistId = null;
    currentMixedPlaylistTitle = null;
    queueTitle = 'Todas las canciones';
    // Configurar cola completa de canciones y reproducir desde índice dado.
    try {
      await audioService.setQueueFromSongs(songs);
      await audioService.playIndex(index);
    } catch (_) {
      await audioService.playUri(song.uri!);
    }
  }

  /// Alterna el modo aleatorio (shuffle). Cuando se activa, también mezcla
  /// la lista para evitar patrones predecibles.
  Future<void> toggleShuffle() async {
    final player = audioService.player;
    try {
      final enabled = player.shuffleModeEnabled;
      if (!enabled) {
        await player.setShuffleModeEnabled(true);
        await player.shuffle();
      } else {
        await player.setShuffleModeEnabled(false);
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Cicla el modo de repetición: off -> all -> one -> off
  Future<void> cycleRepeatMode() async {
    final player = audioService.player;
    try {
      final current = player.loopMode;
      LoopMode next;
      if (current == LoopMode.off) {
        next = LoopMode.all;
      } else if (current == LoopMode.all) {
        next = LoopMode.one;
      } else {
        next = LoopMode.off;
      }
      await player.setLoopMode(next);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> togglePlayPause() async {
    if (audioService.player.playing) {
      await audioService.pause();
    } else {
      await audioService.play();
    }
    notifyListeners();
  }

  Future<void> next() async {
    await audioService.next();
  }

  Future<void> previous() async {
    await audioService.previous();
  }

  /// Renombra una canción permanentemente (persistencia en app).
  /// Útil para correcciones manuales
  Future<void> renameSong(String id, String newTitle) async {
    final index = songs.indexWhere((s) => s.id == id);
    if (index != -1) {
      // Guardar persistencia
      _renamedSongs[id] = newTitle;
      await _saveRenamedSongs();

      // Guardar en memoria
      songs[index] = songs[index].copyWith(title: newTitle);

      // Si es la canción actual, actualizar referencia
      if (currentSong?.id == id) {
        currentSong = songs[index];
      }
      notifyListeners();
    }
  }

  Future<bool> deleteSong(Song song) async {
    final deleted = await _repo.deleteSong(song.id);
    if (!deleted) return false;
    if (currentSong?.id == song.id) {
      await audioService.stop();
      currentSong = null;
      currentIndex = -1;
    }
    await audioService.removeSongFromQueue(song.uri);
    songs.removeWhere((s) => s.id == song.id);
    if (currentSong != null) {
      currentIndex = songs.indexWhere((s) => s.id == currentSong!.id);
    }
    _renamedSongs.remove(song.id);
    await _saveRenamedSongs();
    if (favorites.remove(song.id)) {
      await _favRepo.saveFavorites(favorites);
      audioService.updateFavorites(favorites);
    }
    notifyListeners();
    return true;
  }

  /// Configura la cola a partir de un subconjunto de canciones (playlist normal o mixta)
  /// y reproduce desde el índice dado. Permite marcar si la fuente es una playlist mixta.
  Future<void> playSubset(
    List<Song> subset,
    int startIndex, {
    bool mixed = false,
    String? mixedId,
    String? mixedTitle,
    String? title,
  }) async {
    if (subset.isEmpty || startIndex < 0 || startIndex >= subset.length) return;
    try {
      await audioService.setQueueFromSongs(subset);
      await audioService.playIndex(startIndex);
    } catch (_) {
      final song = subset[startIndex];
      if (song.uri != null) {
        await audioService.playUri(song.uri!);
      }
    }
    currentMixedPlaylistId = mixed ? mixedId : null;
    currentMixedPlaylistTitle = mixed ? mixedTitle : null;
    queueTitle = title ?? currentMixedPlaylistTitle;
    notifyListeners();
  }

  @override
  void dispose() {
    _currentIndexSub?.cancel();
    _playerStateSub?.cancel();
    // No debemos disponer el servicio de audio aquí: `AudioService` es una
    // fachada/singleton usada por toda la app y su ciclo de vida debe
    // gestionarse a nivel de la aplicación. Disponerlo al destruir el
    // `HomeController` puede cerrar el `AudioPlayer` inesperadamente cuando
    // la UI navega entre vistas (por ejemplo abrir/cerrar `PlayerView`).
    //audioService.dispose();
    super.dispose();
  }
}
