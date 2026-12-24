import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/youtube_track.dart';

class YouTubeException implements Exception {
  const YouTubeException(this.message, {this.needsKey = false});
  final String message;
  final bool needsKey;

  @override
  String toString() => message;
}

/// La clave de YouTube permanece en el servidor; la app solo recibe resultados.
class YouTubeService {
  YouTubeService._();
  static final YouTubeService instance = YouTubeService._();

  final Map<String, List<YouTubeTrack>> _cache = {};
  String _cacheKey(String baseUrl, String query) =>
      '${baseUrl.toLowerCase()}|${query.trim().toLowerCase()}';

  List<YouTubeTrack>? cached(String query, {required String baseUrl}) =>
      _cache[_cacheKey(baseUrl, query)];

  Future<List<YouTubeTrack>> search(
    String query, {
    required String baseUrl,
  }) async {
    final key = _cacheKey(baseUrl, query);
    final hit = _cache[key];
    if (hit != null) return hit;
    final uri = Uri.parse(
      '$baseUrl/api/app/search',
    ).replace(queryParameters: {'q': query.trim()});
    final http.Response response;
    try {
      response = await http.get(uri).timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const YouTubeException(
        'No se pudo conectar con el panel. Revisa tu conexión.',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const YouTubeException(
        'El panel devolvió una respuesta no válida.',
      );
    }
    if (response.statusCode != 200) {
      final message = decoded is Map<String, dynamic>
          ? decoded['error'] as String?
          : null;
      throw YouTubeException(
        message ?? 'La búsqueda falló (${response.statusCode}).',
      );
    }
    if (decoded is! List) {
      throw const YouTubeException(
        'El panel devolvió una respuesta no válida.',
      );
    }
    final tracks = decoded
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => YouTubeTrack(
            videoId: item['videoId'] as String? ?? '',
            title: item['title'] as String? ?? '',
            channel: item['channel'] as String? ?? '',
            thumbnailUrl: item['thumbnailUrl'] as String? ?? '',
            duration: _parseDuration(item['duration'] as String?),
          ),
        )
        .where((track) => track.videoId.isNotEmpty)
        .toList();
    _cache[key] = tracks;
    return tracks;
  }

  static Duration? _parseDuration(String? iso) {
    if (iso == null) return null;
    final match = RegExp(
      r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$',
    ).firstMatch(iso);
    if (match == null) return null;
    int part(int i) => int.tryParse(match.group(i) ?? '') ?? 0;
    return Duration(hours: part(1), minutes: part(2), seconds: part(3));
  }
}
