import 'dart:async';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Ganancia de la pista que sale durante una mezcla de potencia constante.
///
/// Con [progress] de 0 a 1, la salida va de 1 a 0 y la entrada de 0 a 1 con
/// curvas coseno/seno (la suma de sus cuadrados es 1, así el volumen percibido
/// no baja en el punto medio). Es la misma curva que usa Mochy Music para su
/// crossfade al final de la pista.
double crossfadeOutGain(double progress) =>
    math.cos(progress.clamp(0.0, 1.0) * math.pi / 2);

/// Ganancia de la pista que entra durante una mezcla de potencia constante.
double crossfadeInGain(double progress) =>
    math.sin(progress.clamp(0.0, 1.0) * math.pi / 2);

/// Orden aleatorio fijo: permite que el reproductor que entra use exactamente
/// el mismo orden de reproducción (aleatorio) que el reproductor activo.
class FixedShuffleOrder extends ShuffleOrder {
  FixedShuffleOrder(List<int> desiredOrder) : _desired = List.of(desiredOrder);

  final List<int> _desired;

  @override
  final indices = <int>[];

  @override
  void shuffle({int? initialIndex}) {
    // El orden ya viene elegido por el reproductor activo.
  }

  @override
  void insert(int index, int count) {
    if (indices.isEmpty && _desired.length == count) {
      indices.addAll(_desired);
      return;
    }
    // Inserción genérica (no se usa en la mezcla, pero mantiene el contrato).
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] >= index) indices[i] += count;
    }
    for (var i = 0; i < count; i++) {
      indices.add(index + i);
    }
  }

  @override
  void removeRange(int start, int end) {
    final count = end - start;
    final removed = List.generate(count, (i) => start + i).toSet();
    indices.removeWhere(removed.contains);
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] >= end) indices[i] -= count;
    }
  }

  @override
  void clear() => indices.clear();
}

/// Reproductor con mezcla (crossfade) entre canciones.
///
/// Mantiene dos [AudioPlayer] internos y alterna entre ellos: mientras uno
/// suena, el otro se prepara en silencio con la misma cola en la pista
/// siguiente. Al acercarse el final de la pista actual, el reproductor en
/// espera empieza a sonar y los volúmenes se cruzan con [crossfadeOutGain] y
/// [crossfadeInGain]; después el que sonaba se detiene y queda listo para la
/// siguiente mezcla.
///
/// Hacia fuera expone la misma interfaz de solo lectura/control que la app ya
/// usaba de `AudioPlayer`, pero siempre referida al reproductor activo, de modo
/// que la interfaz, la notificación y los controladores no notan el cambio.
class CrossfadePlayer {
  CrossfadePlayer({required AudioPlayer Function() createPlayer}) {
    _first = createPlayer();
    _second = createPlayer();
    _active = _first;
    _standby = _second;

    _playing = _ProxyStream<bool>(
      this,
      (p) => p.playingStream,
      (p) => p.playing,
      _first,
      _second,
    );
    _playerState = _ProxyStream<PlayerState>(
      this,
      (p) => p.playerStateStream,
      (p) => p.playerState,
      _first,
      _second,
    );
    _position = _ProxyStream<Duration>(
      this,
      (p) => p.positionStream,
      (p) => p.position,
      _first,
      _second,
    );
    _duration = _ProxyStream<Duration?>(
      this,
      (p) => p.durationStream,
      (p) => p.duration,
      _first,
      _second,
    );
    _bufferedPosition = _ProxyStream<Duration>(
      this,
      (p) => p.bufferedPositionStream,
      (p) => p.bufferedPosition,
      _first,
      _second,
    );
    _sequenceState = _ProxyStream<SequenceState>(
      this,
      (p) => p.sequenceStateStream,
      (p) => p.sequenceState,
      _first,
      _second,
    );
    _currentIndex = _ProxyStream<int?>(
      this,
      (p) => p.currentIndexStream,
      (p) => p.currentIndex,
      _first,
      _second,
    );
    _shuffleModeEnabled = _ProxyStream<bool>(
      this,
      (p) => p.shuffleModeEnabledStream,
      (p) => p.shuffleModeEnabled,
      _first,
      _second,
    );
    _loopMode = _ProxyStream<LoopMode>(
      this,
      (p) => p.loopModeStream,
      (p) => p.loopMode,
      _first,
      _second,
    );
    _positionDiscontinuity = _EventProxyStream<PositionDiscontinuity>(
      this,
      (p) => p.positionDiscontinuityStream,
      _first,
      _second,
    );

    // Comprueba cada pocos milisegundos si toca preparar o iniciar la mezcla.
    _monitor = Timer.periodic(
      const Duration(milliseconds: 120),
      (_) => _onTick(),
    );
  }

  late final AudioPlayer _first;
  late final AudioPlayer _second;
  late AudioPlayer _active;
  late AudioPlayer _standby;

  late final _ProxyStream<bool> _playing;
  late final _ProxyStream<PlayerState> _playerState;
  late final _ProxyStream<Duration> _position;
  late final _ProxyStream<Duration?> _duration;
  late final _ProxyStream<Duration> _bufferedPosition;
  late final _ProxyStream<SequenceState> _sequenceState;
  late final _ProxyStream<int?> _currentIndex;
  late final _ProxyStream<bool> _shuffleModeEnabled;
  late final _ProxyStream<LoopMode> _loopMode;
  late final _EventProxyStream<PositionDiscontinuity> _positionDiscontinuity;

  Timer? _monitor;
  bool _disposed = false;

  // Ajustes de la mezcla.
  bool _crossfadeEnabled = true;
  Duration _crossfadeDuration = const Duration(seconds: 5);
  double _targetVolume = 1.0;

  // Cola lógica compartida por los dos reproductores.
  List<AudioSource> Function()? _createSources;
  int _revision = 0;

  // Estado de la preparación del reproductor en espera.
  int _prepGeneration = 0;
  bool _prepInFlight = false;
  bool _standbyReady = false;
  int? _standbyFromIndex;
  int? _standbyIndex;
  int _standbyRevision = -1;

  _Fade? _fade;
  final ValueNotifier<bool> _isCrossfadingNotifier = ValueNotifier<bool>(false);

  /// Tiempo máximo de espera a que la pista entrante empiece a sonar.
  static const Duration _startWaitTimeout = Duration(seconds: 12);

  // ---- Streams unificados (siempre los del reproductor activo) ----

  Stream<bool> get playingStream => _playing.stream;
  Stream<PlayerState> get playerStateStream => _playerState.stream;
  Stream<Duration> get positionStream => _position.stream;
  Stream<Duration?> get durationStream => _duration.stream;
  Stream<Duration> get bufferedPositionStream => _bufferedPosition.stream;
  Stream<SequenceState> get sequenceStateStream => _sequenceState.stream;
  Stream<int?> get currentIndexStream => _currentIndex.stream;
  Stream<bool> get shuffleModeEnabledStream => _shuffleModeEnabled.stream;
  Stream<LoopMode> get loopModeStream => _loopMode.stream;
  Stream<PositionDiscontinuity> get positionDiscontinuityStream =>
      _positionDiscontinuity.stream;

  // ---- Propiedades del reproductor activo ----

  bool get playing => _active.playing;
  PlayerState get playerState => _active.playerState;
  ProcessingState get processingState => _active.processingState;
  Duration get position => _active.position;
  Duration? get duration => _active.duration;
  Duration get bufferedPosition => _active.bufferedPosition;
  List<IndexedAudioSource> get sequence => _active.sequence;
  SequenceState get sequenceState => _active.sequenceState;
  int? get currentIndex => _active.currentIndex;
  bool get shuffleModeEnabled => _active.shuffleModeEnabled;
  LoopMode get loopMode => _active.loopMode;
  double get volume => _active.volume;
  double get speed => _active.speed;
  bool get hasNext => _active.hasNext;
  int? get nextIndex => _active.nextIndex;
  int? get previousIndex => _active.previousIndex;

  /// Indica si hay una mezcla en curso (útil para diagnósticos e UI).
  bool get isCrossfading => _fade != null;

  /// Notifica en tiempo real cuándo comienza y termina una mezcla entre pistas.
  ValueListenable<bool> get isCrossfadingListenable => _isCrossfadingNotifier;

  void _setCrossfading(bool value) {
    if (_disposed) return;
    if (_isCrossfadingNotifier.value != value) {
      _isCrossfadingNotifier.value = value;
    }
  }

  // ---- Configuración ----

  /// Activa o desactiva la mezcla y fija su duración.
  void configureCrossfade({required bool enabled, required Duration duration}) {
    _crossfadeEnabled = enabled;
    _crossfadeDuration = duration < const Duration(seconds: 1)
        ? const Duration(seconds: 1)
        : duration;
    if (!enabled) {
      _cancelFade();
      _dropStandby();
    }
  }

  /// Solo para pruebas/diagnóstico: duración efectiva configurada.
  Duration get crossfadeDuration => _crossfadeDuration;
  bool get crossfadeEnabled => _crossfadeEnabled;

  // ---- Control básico ----

  Future<void> play() {
    final fade = _fade;
    if (fade != null) {
      final other = identical(_active, fade.incoming)
          ? fade.outgoing
          : fade.incoming;
      unawaited(other.play().catchError((Object _) {}));
    }
    return _active.play();
  }

  Future<void> pause() async {
    final fade = _fade;
    if (fade != null) {
      final other = identical(_active, fade.incoming)
          ? fade.outgoing
          : fade.incoming;
      await Future.wait([
        _active.pause().catchError((Object _) {}),
        other.pause().catchError((Object _) {}),
      ]);
      return;
    }
    await _active.pause();
  }

  Future<void> stop() async {
    _cancelFade();
    _dropStandby();
    final standby = _standby;
    await Future.wait([
      _active.stop().catchError((Object _) {}),
      standby.stop().catchError((Object _) {}),
    ]);
    await _active.setVolume(_targetVolume).catchError((Object _) {});
  }

  Future<void> seek(Duration? position, {int? index}) async {
    _cancelFade();
    _dropStandby();
    await _active.setVolume(_targetVolume).catchError((Object _) {});
    await _active.seek(position, index: index);
  }

  Future<void> seekToNext() async {
    _cancelFade();
    _dropStandby();
    await _active.setVolume(_targetVolume).catchError((Object _) {});
    await _active.seekToNext();
  }

  Future<void> seekToPrevious() async {
    _cancelFade();
    _dropStandby();
    await _active.setVolume(_targetVolume).catchError((Object _) {});
    await _active.seekToPrevious();
  }

  Future<void> setVolume(double volume) async {
    _targetVolume = volume.clamp(0.0, 1.0);
    await _active.setVolume(_targetVolume).catchError((Object _) {});
  }

  Future<void> setSpeed(double speed) async {
    await _active.setSpeed(speed);
    _invalidateStandby();
  }

  Future<void> setLoopMode(LoopMode mode) async {
    await _active.setLoopMode(mode);
    _invalidateStandby();
  }

  Future<void> setShuffleModeEnabled(bool enabled) async {
    await _active.setShuffleModeEnabled(enabled);
    _invalidateStandby();
  }

  Future<void> shuffle() async {
    await _active.shuffle();
    _invalidateStandby();
  }

  Future<void> setAndroidAudioAttributes(
    AndroidAudioAttributes attributes,
  ) async {
    await Future.wait([
      _first.setAndroidAudioAttributes(attributes).catchError((Object _) {}),
      _second.setAndroidAudioAttributes(attributes).catchError((Object _) {}),
    ]);
  }

  // ---- Cola ----

  /// Reemplaza la cola del reproductor activo. [createSources] debe devolver
  /// fuentes nuevas en cada llamada: el reproductor en espera recibe su propia
  /// copia para poder preparar la pista siguiente.
  Future<void> setQueue(
    List<AudioSource> Function() createSources, {
    int? initialIndex,
    Duration? initialPosition,
    bool preload = true,
  }) async {
    _cancelFade();
    _dropStandby();
    _createSources = createSources;
    _revision++;
    await _active.setVolume(_targetVolume).catchError((Object _) {});
    await _active.setAudioSources(
      createSources(),
      initialIndex: initialIndex,
      initialPosition: initialPosition,
      preload: preload,
    );
  }

  Future<Duration?> load() => _active.load();

  Future<void> playIndex(int index) async {
    _cancelFade();
    _dropStandby();
    await _active.setVolume(_targetVolume).catchError((Object _) {});
    await _active.seek(Duration.zero, index: index);
    await _active.play();
  }

  Future<void> moveAudioSource(int from, int to) async {
    _cancelFade();
    _dropStandby();
    _revision++;
    await _active.moveAudioSource(from, to);
  }

  Future<void> removeAudioSourceAt(int index) async {
    _cancelFade();
    _dropStandby();
    _revision++;
    await _active.removeAudioSourceAt(index);
  }

  // ---- Mezcla automática al final de la pista ----

  void _onTick() {
    if (_disposed || _fade != null) return;
    if (!_crossfadeEnabled) return;
    final active = _active;
    if (!active.playing) return;
    if (active.loopMode == LoopMode.one) return;
    final duration = active.duration;
    if (duration == null || duration <= Duration.zero) return;
    final currentIndex = active.currentIndex;
    final nextIndex = active.nextIndex;
    if (currentIndex == null || nextIndex == null) return;
    if (nextIndex == currentIndex) return;
    if (_createSources == null) return;

    final speed = active.speed > 0 ? active.speed : 1.0;
    final remainingMs =
        (duration.inMilliseconds - active.position.inMilliseconds) / speed;
    final fadeMs = _crossfadeDuration.inMilliseconds;
    if (fadeMs <= 0 || remainingMs <= 350) return;

    final readyForThis =
        _standbyReady &&
        _standbyFromIndex == currentIndex &&
        _standbyIndex == nextIndex &&
        _standbyRevision == _revision;
    if (readyForThis) {
      if (remainingMs <= fadeMs) {
        // Termina un poco antes del final real para que la pista saliente se
        // detenga antes de que el reproductor la haga avanzar por su cuenta.
        final effectiveMs = math.min(
          fadeMs.toDouble(),
          math.max(remainingMs - 120, 250),
        );
        _startFade(Duration(milliseconds: effectiveMs.round()));
      }
      return;
    }

    // Si la espera quedó obsoleta (cambió la pista o la cola), se descarta.
    // Se prepara con antelación para que la pista entrante ya esté lista
    // cuando empiece la mezcla.
    const prepareLeadMs = 8000;
    if (remainingMs <= fadeMs + prepareLeadMs && !_prepInFlight) {
      _prepareStandby(currentIndex, nextIndex);
    }
  }

  Future<void> _prepareStandby(int currentIndex, int nextIndex) async {
    final createSources = _createSources;
    if (createSources == null || _disposed) return;
    final gen = ++_prepGeneration;
    _prepInFlight = true;
    _standbyReady = false;
    final standby = _standby;
    final revision = _revision;
    final active = _active;
    final shuffleEnabled = active.shuffleModeEnabled;
    final shuffleIndices = List<int>.from(active.shuffleIndices);
    final loopMode = active.loopMode;
    final speed = active.speed;
    try {
      if (standby.playing) {
        await standby.pause();
      }
      if (gen != _prepGeneration || _disposed) return;
      await standby.setVolume(0);
      await standby.setLoopMode(loopMode);
      if (speed != 1.0) await standby.setSpeed(speed);
      final order = shuffleEnabled && shuffleIndices.isNotEmpty
          ? FixedShuffleOrder(shuffleIndices)
          : null;
      await standby.setAudioSources(
        createSources(),
        initialIndex: nextIndex,
        initialPosition: Duration.zero,
        preload: true,
        shuffleOrder: order,
      );
      if (gen != _prepGeneration || _disposed) return;
      if (shuffleEnabled != standby.shuffleModeEnabled) {
        await standby.setShuffleModeEnabled(shuffleEnabled);
      }
      if (gen != _prepGeneration ||
          _disposed ||
          revision != _revision ||
          !identical(_active, active)) {
        return;
      }
      _standbyReady = true;
      _standbyFromIndex = currentIndex;
      _standbyIndex = nextIndex;
      _standbyRevision = revision;
    } catch (e) {
      debugPrint('Crossfade: no se pudo preparar la siguiente pista: $e');
      _standbyReady = false;
    } finally {
      if (gen == _prepGeneration) _prepInFlight = false;
    }
  }

  Future<void> _startFade(Duration duration) async {
    final outgoing = _active;
    final incoming = _standby;
    final outgoingIndex = outgoing.currentIndex;
    final fade = _Fade(
      outgoing: outgoing,
      incoming: incoming,
      duration: duration,
      outgoingIndex: outgoingIndex,
    );
    // Bloquea nuevas preparaciones mientras arranca la mezcla.
    _prepGeneration++;
    _prepInFlight = false;
    _standbyReady = false;
    _fade = fade;
    try {
      await incoming.setVolume(0);
      if (_disposed || !identical(_fade, fade)) return;
      unawaited(
        incoming.play().catchError((Object e) {
          debugPrint('Crossfade: no se pudo iniciar la pista entrante: $e');
        }),
      );
      final started = await _waitUntilStarted(fade);
      if (!started ||
          _disposed ||
          !identical(_fade, fade) ||
          !identical(_active, outgoing) ||
          !outgoing.playing) {
        if (identical(_fade, fade)) {
          _fade = null;
          fade.cancel();
          unawaited(incoming.pause().catchError((Object _) {}));
          unawaited(incoming.setVolume(0).catchError((Object _) {}));
        }
        return;
      }

      // Intercambio: la pista entrante pasa a ser la activa (la interfaz y la
      // notificación muestran ya la nueva canción mientras la anterior se apaga).
      _active = incoming;
      _standby = outgoing;
      _setCrossfading(true);
      for (final proxy in _allProxies) {
        proxy.emitActive();
      }
      await _runFade(fade);
    } catch (e) {
      debugPrint('Crossfade: error durante la mezcla: $e');
      if (identical(_fade, fade)) {
        _fade = null;
        _setCrossfading(false);
        fade.cancel();
        if (identical(_active, incoming)) {
          unawaited(
            incoming.setVolume(_targetVolume).catchError((Object _) {}),
          );
          unawaited(outgoing.setVolume(0).catchError((Object _) {}));
          unawaited(outgoing.stop().catchError((Object _) {}));
        } else {
          unawaited(incoming.pause().catchError((Object _) {}));
          unawaited(incoming.setVolume(0).catchError((Object _) {}));
        }
      }
    }
  }

  Future<bool> _waitUntilStarted(_Fade fade) async {
    final incoming = fade.incoming;
    final outgoing = fade.outgoing;
    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < _startWaitTimeout) {
      if (_disposed || !identical(_fade, fade)) return false;
      if (!incoming.playing) return false;
      if (incoming.processingState == ProcessingState.completed) return false;
      if (incoming.processingState == ProcessingState.ready) {
        return outgoing.playing &&
            outgoing.processingState != ProcessingState.completed &&
            outgoing.currentIndex == fade.outgoingIndex;
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    return false;
  }

  Future<void> _runFade(_Fade fade) async {
    final incoming = fade.incoming;
    final outgoing = fade.outgoing;
    final durationMs = fade.duration.inMilliseconds.toDouble();
    final outStart = _targetVolume;
    var heardMs = 0.0;
    var lastPos = incoming.position;
    var lastClock = DateTime.now();
    var outgoingStopped = false;
    const tick = Duration(milliseconds: 25);

    while (identical(_fade, fade) && !_disposed && heardMs < durationMs) {
      if (!incoming.playing) {
        // Pausa a mitad de mezcla: se congela el avance hasta reanudar o cancelar.
        lastPos = incoming.position;
        lastClock = DateTime.now();
        await Future.any([
          incoming.playingStream.firstWhere((p) => p),
          fade.cancelled.future,
        ]);
        if (!identical(_fade, fade) || _disposed) return;
        lastPos = incoming.position;
        lastClock = DateTime.now();
        continue;
      }
      await Future<void>.delayed(tick);
      if (!identical(_fade, fade) || _disposed) return;

      final now = DateTime.now();
      final pos = incoming.position;
      final wallMs = now.difference(lastClock).inMilliseconds.toDouble();
      final movedMs = (pos - lastPos).inMilliseconds.toDouble();
      if (incoming.playing && outgoing.playing) {
        final speed = incoming.speed > 0 ? incoming.speed : 1.0;
        if (movedMs > 0 && movedMs <= wallMs * 4 + 250) {
          heardMs += movedMs / speed;
        } else {
          heardMs += wallMs;
        }
      }
      lastPos = pos;
      lastClock = now;

      // Si la pista saliente se acabó antes de tiempo y avanzó sola, se corta.
      if (!outgoingStopped &&
          (outgoing.currentIndex != fade.outgoingIndex ||
              outgoing.processingState == ProcessingState.completed)) {
        outgoingStopped = true;
        unawaited(outgoing.stop().catchError((Object _) {}));
      }

      final progress = (heardMs / durationMs).clamp(0.0, 1.0);
      final inGain = crossfadeInGain(progress);
      final outGain = outgoingStopped ? 0.0 : crossfadeOutGain(progress);
      unawaited(
        incoming.setVolume(_targetVolume * inGain).catchError((Object _) {}),
      );
      if (!outgoingStopped) {
        unawaited(
          outgoing.setVolume(outStart * outGain).catchError((Object _) {}),
        );
      }
    }

    if (!identical(_fade, fade) || _disposed) return;

    // Fin de la mezcla: la entrante queda a volumen normal y la saliente se libera.
    unawaited(incoming.setVolume(_targetVolume).catchError((Object _) {}));
    unawaited(outgoing.setVolume(0).catchError((Object _) {}));
    try {
      await outgoing.stop();
    } catch (_) {}
    if (identical(_fade, fade)) {
      _fade = null;
      _setCrossfading(false);
    }
  }

  void _cancelFade() {
    final fade = _fade;
    if (fade == null) {
      _setCrossfading(false);
      return;
    }
    _fade = null;
    _setCrossfading(false);
    fade.cancel();
    final incomingWasSwapped = identical(_active, fade.incoming);
    if (!incomingWasSwapped) {
      // La mezcla aún no había intercambiado los reproductores.
      unawaited(fade.incoming.pause().catchError((Object _) {}));
      unawaited(fade.incoming.setVolume(0).catchError((Object _) {}));
      unawaited(
        fade.outgoing.setVolume(_targetVolume).catchError((Object _) {}),
      );
    } else {
      unawaited(
        fade.incoming.setVolume(_targetVolume).catchError((Object _) {}),
      );
      unawaited(fade.outgoing.setVolume(0).catchError((Object _) {}));
      unawaited(fade.outgoing.stop().catchError((Object _) {}));
    }
    _invalidateStandby();
  }

  /// Marca la preparación en espera como no válida (sin detener el reproductor
  /// activo). La próxima mezcla volverá a preparar el reproductor en espera.
  void _invalidateStandby() {
    _prepGeneration++;
    _prepInFlight = false;
    _standbyReady = false;
    _standbyFromIndex = null;
    _standbyIndex = null;
    _standbyRevision = -1;
  }

  /// Descarta la preparación y además detiene y silencia el reproductor en espera.
  void _dropStandby() {
    _invalidateStandby();
    final standby = _standby;
    unawaited(
      standby
          .stop()
          .then((_) => standby.setVolume(0))
          .catchError((Object _) {}),
    );
  }

  List<_ActiveProxy> get _allProxies => [
    _playing,
    _playerState,
    _position,
    _duration,
    _bufferedPosition,
    _sequenceState,
    _currentIndex,
    _shuffleModeEnabled,
    _loopMode,
    _positionDiscontinuity,
  ];

  Future<void> dispose() async {
    _disposed = true;
    _monitor?.cancel();
    _monitor = null;
    _cancelFade();
    _isCrossfadingNotifier.dispose();
    for (final proxy in _allProxies) {
      await proxy.close();
    }
    await _first.dispose();
    await _second.dispose();
  }
}

abstract class _ActiveProxy {
  void emitActive();
  Future<void> close();
}

/// Reenvía a quien escucha los eventos del reproductor que esté activo en
/// cada momento. Al cambiar de reproductor se emite el estado actual del nuevo.
class _ProxyStream<T> implements _ActiveProxy {
  _ProxyStream(
    this._owner,
    Stream<T> Function(AudioPlayer) open,
    T Function(AudioPlayer) read,
    AudioPlayer first,
    AudioPlayer second,
  ) : _read = read {
    _controller = StreamController<T>.broadcast();
    _subFirst = open(first).listen((value) {
      if (identical(_owner._active, first)) _add(value);
    });
    _subSecond = open(second).listen((value) {
      if (identical(_owner._active, second)) _add(value);
    });
  }

  final CrossfadePlayer _owner;
  final T Function(AudioPlayer) _read;
  late final StreamController<T> _controller;
  late final StreamSubscription<T> _subFirst;
  late final StreamSubscription<T> _subSecond;

  // Cada oyente recibe primero el valor actual del reproductor activo (igual
  // que los streams de just_audio) y después los cambios.
  Stream<T> get stream => Stream<T>.multi((listener) {
    listener.add(_read(_owner._active));
    final sub = _controller.stream.listen(
      listener.add,
      onError: listener.addError,
      onDone: listener.close,
    );
    listener.onCancel = () => sub.cancel();
  }, isBroadcast: true);

  void _add(T value) {
    if (!_controller.isClosed) _controller.add(value);
  }

  @override
  void emitActive() => _add(_read(_owner._active));

  @override
  Future<void> close() async {
    await _subFirst.cancel();
    await _subSecond.cancel();
    await _controller.close();
  }
}

/// Como [_ProxyStream] pero para streams de eventos sin un valor legible.
class _EventProxyStream<T> implements _ActiveProxy {
  _EventProxyStream(
    this._owner,
    Stream<T> Function(AudioPlayer) open,
    AudioPlayer first,
    AudioPlayer second,
  ) {
    _controller = StreamController<T>.broadcast();
    _subFirst = open(first).listen((value) {
      if (identical(_owner._active, first)) _add(value);
    });
    _subSecond = open(second).listen((value) {
      if (identical(_owner._active, second)) _add(value);
    });
  }

  final CrossfadePlayer _owner;
  late final StreamController<T> _controller;
  late final StreamSubscription<T> _subFirst;
  late final StreamSubscription<T> _subSecond;

  Stream<T> get stream => _controller.stream;

  void _add(T value) {
    if (!_controller.isClosed) _controller.add(value);
  }

  @override
  void emitActive() {
    // No hay un valor actual que reemitir; los streams de estado ya avisan.
  }

  @override
  Future<void> close() async {
    await _subFirst.cancel();
    await _subSecond.cancel();
    await _controller.close();
  }
}

class _Fade {
  _Fade({
    required this.outgoing,
    required this.incoming,
    required this.duration,
    required this.outgoingIndex,
  });

  final AudioPlayer outgoing;
  final AudioPlayer incoming;
  final Duration duration;
  final int? outgoingIndex;
  final Completer<void> cancelled = Completer<void>();

  void cancel() {
    if (!cancelled.isCompleted) cancelled.complete();
  }
}
