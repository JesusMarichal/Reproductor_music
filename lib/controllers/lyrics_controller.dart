import 'package:flutter/foundation.dart';

import '../models/lyrics.dart';
import '../models/song.dart';
import '../services/lyrics_repository.dart';

class LyricsController extends ChangeNotifier {
  LyricsController({LyricsRepository? repository})
    : _repository = repository ?? LyricsRepository();

  final LyricsRepository _repository;
  Song? song;
  LyricsDocument? document;
  bool loading = false;
  bool failed = false;
  int offsetMs = 0;
  String sourceChoice = 'auto';
  int _generation = 0;

  Future<void> load(Song next, {bool refresh = false}) async {
    if (!refresh && song?.id == next.id) return;
    final generation = ++_generation;
    song = next;
    document = null;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      final selected = await _repository.selectedSource(next.id);
      if (generation != _generation) return;
      final results = await Future.wait<Object?>([
        _repository.find(next, refresh: refresh, source: selected),
        _repository.offsetMs(next.id),
      ]);
      if (generation != _generation) return;
      document = results[0] as LyricsDocument?;
      offsetMs = results[1] as int;
      sourceChoice = selected;
    } catch (_) {
      if (generation == _generation) failed = true;
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setOffset(int value) async {
    final current = song;
    if (current == null) return;
    offsetMs = value.clamp(-10000, 10000);
    notifyListeners();
    await _repository.setOffsetMs(current.id, offsetMs);
  }

  Future<void> saveManual(String text) async {
    final current = song;
    if (current == null) return;
    await _repository.saveManual(current, text);
    await _repository.setSelectedSource(current.id, 'manual');
    await load(current, refresh: true);
  }

  Future<void> clearManual() async {
    final current = song;
    if (current == null) return;
    await _repository.clearManual(current);
    await _repository.setSelectedSource(current.id, 'auto');
    await load(current, refresh: true);
  }

  Future<void> selectSource(String value) async {
    final current = song;
    if (current == null) return;
    await _repository.setSelectedSource(current.id, value);
    await load(current, refresh: true);
  }

  Future<String?> manualText() async {
    final current = song;
    return current == null ? null : _repository.manualText(current.id);
  }

  @override
  void dispose() {
    ++_generation;
    _repository.dispose();
    super.dispose();
  }
}
