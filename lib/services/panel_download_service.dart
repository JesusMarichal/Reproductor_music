import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/youtube_track.dart';

class PanelDownloadException implements Exception {
  const PanelDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

class PanelDownloadService {
  PanelDownloadService(this.baseUrl);

  final String baseUrl;
  final http.Client _client = http.Client();

  Uri _uri(String path) => Uri.parse('$baseUrl/api/app$path');

  Future<Map<String, dynamic>> start(YouTubeTrack track) async {
    final payload = {
      'url': 'https://www.youtube.com/watch?v=${track.videoId}',
      'preset': 'audio-mp3',
      'source': 'app',
      'videoId': track.videoId,
      'title': track.title,
      'uploader': track.channel,
      'thumbnail': track.thumbnailUrl,
      'durationString': track.duration?.inSeconds.toString() ?? '',
      'allowPlaylist': false,
    };
    try {
      final response = await _client
          .post(
            _uri('/downloads'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));
      return _jsonResponse(response);
    } on PanelDownloadException {
      rethrow;
    } catch (_) {
      throw const PanelDownloadException(
        'No se pudo conectar con el panel. Revisa que esté abierto y la dirección configurada.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> list() async {
    try {
      final response = await _client
          .get(_uri('/downloads'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw PanelDownloadException(
          'El panel respondió ${response.statusCode}.',
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        throw const PanelDownloadException('Respuesta de descargas no válida.');
      }
      return decoded.whereType<Map<String, dynamic>>().toList();
    } on PanelDownloadException {
      rethrow;
    } catch (_) {
      throw const PanelDownloadException('No se pudo conectar con el panel.');
    }
  }

  Future<Map<String, dynamic>> retry(String id) async {
    try {
      final response = await _client
          .post(_uri('/downloads/${Uri.encodeComponent(id)}/retry'))
          .timeout(const Duration(seconds: 15));
      return _jsonResponse(response);
    } on PanelDownloadException {
      rethrow;
    } catch (_) {
      throw const PanelDownloadException('No se pudo reintentar la descarga.');
    }
  }

  Future<String> saveToDevice(
    String id,
    String? fileName,
    void Function(double) onProgress,
  ) async {
    if (!Platform.isAndroid) {
      throw const PanelDownloadException(
        'Guardar música está disponible en Android.',
      );
    }
    final safeName = _safeName(fileName, id);
    final tempDir = await getTemporaryDirectory();
    final temp = File('${tempDir.path}/kiss_$id.mp3');
    try {
      final request = http.Request(
        'GET',
        _uri('/downloads/${Uri.encodeComponent(id)}/file'),
      );
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw const PanelDownloadException(
          'El panel no tiene el archivo disponible todavía.',
        );
      }
      final sink = temp.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (response.contentLength != null && response.contentLength! > 0) {
            onProgress(received / response.contentLength!);
          }
        }
      } finally {
        await sink.close();
      }
      if (received == 0) {
        throw const PanelDownloadException(
          'El panel entregó un archivo vacío.',
        );
      }
      const channel = MethodChannel('kissmusic/media_store');
      final uri = await channel.invokeMethod<String>('saveAudio', {
        'path': temp.path,
        'name': safeName,
        'mimeType': _mimeType(safeName),
      });
      if (uri == null || uri.isEmpty) {
        throw const PanelDownloadException('No se pudo guardar el archivo.');
      }
      return uri;
    } on PanelDownloadException {
      rethrow;
    } catch (_) {
      throw const PanelDownloadException(
        'No se pudo transferir la canción al dispositivo.',
      );
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  static String _safeName(String? name, String id) {
    final base = (name ?? 'KISS $id.mp3')
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[<>:"|?*]'), '_')
        .trim();
    return base.isEmpty ? 'KISS $id.mp3' : base;
  }

  static String _mimeType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.opus')) return 'audio/opus';
    if (lower.endsWith('.flac')) return 'audio/flac';
    return 'audio/mpeg';
  }

  static Map<String, dynamic> _jsonResponse(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const PanelDownloadException('Respuesta del panel no válida.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PanelDownloadException(
        decoded['error'] as String? ??
            'El panel respondió ${response.statusCode}.',
      );
    }
    return decoded;
  }

  void dispose() => _client.close();
}
