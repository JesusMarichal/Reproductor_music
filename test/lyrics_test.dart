import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reproductor_music/models/lyrics.dart';
import 'package:reproductor_music/models/song.dart';
import 'package:reproductor_music/services/local_lyrics_reader.dart';
import 'package:reproductor_music/services/lyrics_repository.dart';

void main() {
  test('lee líneas LRC, varias marcas y palabras sincronizadas', () {
    final lyrics = LyricsParser.parse(
      '[offset:100]\n[00:01.20][00:03.20]<00:01.20>Uno <00:01.70>dos\n'
          '[00:05.00]Siguiente',
      'Prueba',
    )!;

    expect(lyrics.isTimed, isTrue);
    expect(lyrics.hasWordTiming, isTrue);
    expect(lyrics.lines.length, 3);
    expect(lyrics.lines.first.time, const Duration(milliseconds: 1300));
    expect(lyrics.lines.first.words.last.text, 'dos');
    expect(lyrics.activeIndex(const Duration(milliseconds: 3500)), 1);
    expect(
      lyrics.activeIndex(
        const Duration(milliseconds: 4900),
        offset: const Duration(milliseconds: 300),
      ),
      2,
    );
  });

  test('muestra texto sin marcas como letra no sincronizada', () {
    final lyrics = LyricsParser.parse(
      'Primera línea\nSegunda línea',
      'Prueba',
    )!;
    expect(lyrics.isTimed, isFalse);
    expect(lyrics.lines.map((line) => line.text), [
      'Primera línea',
      'Segunda línea',
    ]);
  });

  test('prioriza un archivo LRC junto al audio', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_lyrics_');
    addTearDown(() => directory.delete(recursive: true));
    final audio = File('${directory.path}${Platform.pathSeparator}demo.mp3');
    await audio.writeAsBytes([]);
    await File(
      '${directory.path}${Platform.pathSeparator}demo.lrc',
    ).writeAsString('[00:02.00]Línea local');

    final lyrics = await LocalLyricsReader().read(
      Song(id: '1', title: 'Demo', filePath: audio.path),
    );

    expect(lyrics?.source, 'Archivo local');
    expect(lyrics?.lines.single.text, 'Línea local');
  });

  test('lee USLT incrustado en un MP3', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_id3_');
    addTearDown(() => directory.delete(recursive: true));
    final audio = File('${directory.path}${Platform.pathSeparator}demo.mp3');
    final body = <int>[
      3,
      ...ascii.encode('eng'),
      0,
      ...utf8.encode('[00:04.00]Línea incrustada'),
    ];
    final frame = <int>[
      ...ascii.encode('USLT'),
      0,
      0,
      0,
      body.length,
      0,
      0,
      ...body,
    ];
    final size = frame.length;
    await audio.writeAsBytes([
      ...ascii.encode('ID3'),
      3,
      0,
      0,
      (size >> 21) & 0x7f,
      (size >> 14) & 0x7f,
      (size >> 7) & 0x7f,
      size & 0x7f,
      ...frame,
    ]);

    final lyrics = await LocalLyricsReader().read(
      Song(id: '1', title: 'Demo', filePath: audio.path),
    );

    expect(lyrics?.source, 'Audio local');
    expect(lyrics?.lines.single.text, 'Línea incrustada');
  });

  test('prefiere el comentario sincronizado de un FLAC', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_flac_');
    addTearDown(() => directory.delete(recursive: true));
    final audio = File('${directory.path}${Platform.pathSeparator}demo.flac');
    List<int> little(int value) => [
      value & 0xff,
      (value >> 8) & 0xff,
      (value >> 16) & 0xff,
      (value >> 24) & 0xff,
    ];
    final comments = [
      utf8.encode('LYRICS=Texto normal'),
      utf8.encode('SYNCEDLYRICS=[00:02.00]Texto sincronizado'),
    ];
    final block = <int>[
      ...little(0),
      ...little(comments.length),
      for (final comment in comments) ...[
        ...little(comment.length),
        ...comment,
      ],
    ];
    await audio.writeAsBytes([
      ...ascii.encode('fLaC'),
      0x84,
      (block.length >> 16) & 0xff,
      (block.length >> 8) & 0xff,
      block.length & 0xff,
      ...block,
    ]);

    final lyrics = await LocalLyricsReader().read(
      Song(id: '1', title: 'Demo', filePath: audio.path),
    );

    expect(lyrics?.isTimed, isTrue);
    expect(lyrics?.lines.single.text, 'Texto sincronizado');
  });

  test('lee letras incrustadas en Opus y M4A', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_other_tags_');
    addTearDown(() => directory.delete(recursive: true));
    List<int> little(int value) => [
      value & 0xff,
      (value >> 8) & 0xff,
      (value >> 16) & 0xff,
      (value >> 24) & 0xff,
    ];
    List<int> big(int value) => [
      (value >> 24) & 0xff,
      (value >> 16) & 0xff,
      (value >> 8) & 0xff,
      value & 0xff,
    ];
    List<int> atom(List<int> type, List<int> body) => [
      ...big(body.length + 8),
      ...type,
      ...body,
    ];

    final comment = utf8.encode('LYRICS=[00:03.00]Desde Opus');
    final packet = [
      ...ascii.encode('OpusTags'),
      ...little(0),
      ...little(1),
      ...little(comment.length),
      ...comment,
    ];
    final opus = File('${directory.path}${Platform.pathSeparator}demo.opus');
    await opus.writeAsBytes([
      ...ascii.encode('OggS'),
      ...List.filled(22, 0),
      1,
      packet.length,
      ...packet,
    ]);

    final data = atom(ascii.encode('data'), [
      ...List.filled(8, 0),
      ...utf8.encode('[00:04.00]Desde M4A'),
    ]);
    final lyric = atom([0xa9, ...ascii.encode('lyr')], data);
    final ilst = atom(ascii.encode('ilst'), lyric);
    final meta = atom(ascii.encode('meta'), [0, 0, 0, 0, ...ilst]);
    final udta = atom(ascii.encode('udta'), meta);
    final m4a = File('${directory.path}${Platform.pathSeparator}demo.m4a');
    await m4a.writeAsBytes(atom(ascii.encode('moov'), udta));

    final reader = LocalLyricsReader();
    final opusLyrics = await reader.read(
      Song(id: '1', title: 'Demo', filePath: opus.path),
    );
    final m4aLyrics = await reader.read(
      Song(id: '2', title: 'Demo', filePath: m4a.path),
    );
    expect(opusLyrics?.lines.single.text, 'Desde Opus');
    expect(m4aLyrics?.lines.single.text, 'Desde M4A');
  });

  test('consulta LRCLIB y conserva la letra para usarla sin red', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_cache_');
    addTearDown(() => directory.delete(recursive: true));
    final song = Song(
      id: '42',
      title: 'Canción de prueba',
      artist: 'Artista de prueba',
      duration: 120000,
    );
    var requests = 0;
    final online = LyricsRepository(
      cacheDirectory: directory,
      client: MockClient((request) async {
        requests++;
        expect(request.url.path, '/api/get');
        expect(request.url.queryParameters['duration'], '120');
        return http.Response(
          jsonEncode({
            'instrumental': false,
            'syncedLyrics': '[00:01.00]Línea de prueba',
            'plainLyrics': 'Línea de prueba',
          }),
          200,
        );
      }),
    );
    final fetched = await online.find(song);
    expect(fetched?.source, 'LRCLIB');
    expect(fetched?.isTimed, isTrue);
    expect(requests, 1);
    online.dispose();

    final offline = LyricsRepository(
      cacheDirectory: directory,
      client: MockClient((_) async => throw const SocketException('Sin red')),
    );
    final cached = await offline.find(song);
    expect(cached?.lines.single.text, 'Línea de prueba');
    offline.dispose();
  });

  test('permite elegir LRCLIB aunque exista una letra local', () async {
    final directory = await Directory.systemTemp.createTemp('kiss_source_');
    addTearDown(() => directory.delete(recursive: true));
    final audio = File('${directory.path}${Platform.pathSeparator}demo.mp3');
    await audio.writeAsBytes([]);
    await File(
      '${directory.path}${Platform.pathSeparator}demo.lrc',
    ).writeAsString('[00:01.00]Local');
    final song = Song(
      id: '99',
      title: 'Prueba',
      artist: 'Artista',
      filePath: audio.path,
    );
    final repository = LyricsRepository(
      cacheDirectory: directory,
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'syncedLyrics': '[00:01.00]Remota'}),
          200,
        ),
      ),
    );

    expect((await repository.find(song))?.lines.single.text, 'Local');
    expect(
      (await repository.find(song, source: 'remote'))?.lines.single.text,
      'Remota',
    );
    repository.dispose();
  });
}
