import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/lyrics.dart';
import '../models/song.dart';
import 'local_lyrics_reader.dart';

class LyricsRepository {
  LyricsRepository({
    http.Client? client,
    LocalLyricsReader? localReader,
    Directory? cacheDirectory,
  }) : _cacheDirectory = cacheDirectory,
       _client = client ?? http.Client(),
       _localReader = localReader ?? LocalLyricsReader();

  final Directory? _cacheDirectory;
  final http.Client _client;
  final LocalLyricsReader _localReader;
  final Map<String, Future<LyricsDocument?>> _inFlight = {};

  Future<LyricsDocument?> find(
    Song song, {
    bool refresh = false,
    String source = 'auto',
  }) {
    final key = '${song.id}|$source';
    if (refresh) _inFlight.remove(key);
    return _inFlight.putIfAbsent(
      key,
      () => _find(song, refresh: refresh, source: source),
    );
  }

  Future<LyricsDocument?> _find(
    Song song, {
    required bool refresh,
    required String source,
  }) async {
    if (source == 'manual' || source == 'auto') {
      final override = await _readSaved(song.id, 'manual');
      if (override != null || source == 'manual') return override;
    }
    if (source == 'local' || source == 'auto') {
      final local = await _localReader.read(song);
      if (local != null || source == 'local') return local;
    }
    if (!refresh) {
      final cached = await _readSaved(song.id, 'remote');
      if (cached != null) return cached;
    }
    final result = await _fetchLrcLib(song);
    if (result != null) await _save(song.id, 'remote', result);
    return result;
  }

  Future<void> saveManual(Song song, String text) async {
    final parsed = LyricsParser.parse(text, 'Letra personalizada');
    if (parsed == null) throw const FormatException('La letra está vacía');
    await _save(song.id, 'manual', parsed, raw: text);
    _inFlight.removeWhere((key, _) => key.startsWith('${song.id}|'));
  }

  Future<void> clearManual(Song song) async {
    final file = await _file(song.id, 'manual');
    if (await file.exists()) await file.delete();
    _inFlight.removeWhere((key, _) => key.startsWith('${song.id}|'));
  }

  Future<String> selectedSource(String songId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lyrics_source_$songId') ?? 'auto';
  }

  Future<void> setSelectedSource(String songId, String source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lyrics_source_$songId', source);
  }

  Future<int> offsetMs(String songId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('lyrics_offset_$songId') ?? 0;
  }

  Future<void> setOffsetMs(String songId, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lyrics_offset_$songId', value.clamp(-10000, 10000));
  }

  Future<String?> manualText(String songId) async {
    final file = await _file(songId, 'manual');
    try {
      if (!await file.exists()) return null;
      return (jsonDecode(await file.readAsString()) as Map)['raw'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<LyricsDocument?> _fetchLrcLib(Song song) async {
    final artist = song.artist?.trim();
    if (artist == null || artist.isEmpty || song.title.trim().isEmpty) {
      return null;
    }
    final parameters = {
      'track_name': song.title.trim(),
      'artist_name': artist,
      if (song.duration != null && song.duration! > 0)
        'duration': (song.duration! / 1000).round().toString(),
    };
    try {
      final exact = await _client
          .get(
            Uri.https('lrclib.net', '/api/get', parameters),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 7));
      if (exact.statusCode == 200) {
        final record = jsonDecode(exact.body);
        if (record is Map<String, dynamic>) {
          final document = _fromRecord(record);
          if (document != null) return document;
        }
      }
      if (exact.statusCode != 404 && exact.statusCode != 200) return null;
      final search = await _client
          .get(
            Uri.https('lrclib.net', '/api/search', {
              'track_name': song.title.trim(),
              'artist_name': artist,
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 7));
      if (search.statusCode != 200) return null;
      final records = jsonDecode(search.body);
      if (records is! List) return null;
      final candidates = records
          .whereType<Map<String, dynamic>>()
          .where((record) => _matches(song, record) && _rank(song, record) >= 0)
          .toList();
      candidates.sort((a, b) => _rank(song, b).compareTo(_rank(song, a)));
      for (final record in candidates) {
        final document = _fromRecord(record);
        if (document != null) return document;
      }
    } catch (_) {
      // Offline playback still works and a later manual refresh can retry.
    }
    return null;
  }

  static const _headers = {
    'User-Agent': 'KissMusic/1.1.1 (contact: Jesusmarichal0@gmail.com)',
    'Accept': 'application/json',
  };

  static LyricsDocument? _fromRecord(Map<String, dynamic> record) {
    if (record['instrumental'] == true) return null;
    final synced = record['syncedLyrics'] as String?;
    final plain = record['plainLyrics'] as String?;
    return LyricsParser.parse(
      synced?.trim().isNotEmpty == true ? synced! : plain ?? '',
      'LRCLIB',
    );
  }

  static bool _matches(Song song, Map<String, dynamic> record) {
    final title = _normalized(record['trackName'] as String? ?? '');
    final artist = _normalized(record['artistName'] as String? ?? '');
    return title == _normalized(song.title) &&
        artist.contains(_normalized(song.artist ?? ''));
  }

  static int _rank(Song song, Map<String, dynamic> record) {
    var score = (record['syncedLyrics'] as String?)?.isNotEmpty == true
        ? 10
        : 0;
    final duration = (record['duration'] as num?)?.toDouble();
    if (duration != null && song.duration != null) {
      final delta = ((song.duration! / 1000) - duration).abs();
      if (delta > 10) return -100;
      score += (10 - delta).round();
    }
    return score;
  }

  static String _normalized(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^]]*\]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  Future<LyricsDocument?> _readSaved(String songId, String kind) async {
    final file = await _file(songId, kind);
    try {
      if (!await file.exists()) return null;
      final data = jsonDecode(await file.readAsString()) as Map;
      return LyricsParser.parse(
        data['raw'] as String? ?? '',
        kind == 'manual' ? 'Letra personalizada' : 'LRCLIB',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(
    String songId,
    String kind,
    LyricsDocument document, {
    String? raw,
  }) async {
    final file = await _file(songId, kind);
    await file.parent.create(recursive: true);
    final source =
        raw ??
        document.lines
            .map((line) {
              final stamp = line.time;
              if (stamp == null) return line.text;
              final minutes = stamp.inMinutes.toString().padLeft(2, '0');
              final seconds = (stamp.inSeconds % 60).toString().padLeft(2, '0');
              final centiseconds = ((stamp.inMilliseconds % 1000) ~/ 10)
                  .toString()
                  .padLeft(2, '0');
              if (line.words.isEmpty) {
                return '[$minutes:$seconds.$centiseconds]${line.text}';
              }
              final words = line.words.map((word) {
                final at = word.time;
                final minute = at.inMinutes.toString().padLeft(2, '0');
                final second = (at.inSeconds % 60).toString().padLeft(2, '0');
                final centisecond = ((at.inMilliseconds % 1000) ~/ 10)
                    .toString()
                    .padLeft(2, '0');
                return '<$minute:$second.$centisecond>${word.text}';
              }).join();
              return '[$minutes:$seconds.$centiseconds]$words';
            })
            .join('\n');
    await file.writeAsString(jsonEncode({'raw': source}));
  }

  Future<File> _file(String songId, String kind) async {
    final root = _cacheDirectory ?? await getApplicationSupportDirectory();
    final key = base64Url.encode(utf8.encode(songId));
    return File(
      '${root.path}${Platform.pathSeparator}lyrics${Platform.pathSeparator}${kind}_$key.json',
    );
  }

  void dispose() => _client.close();
}
