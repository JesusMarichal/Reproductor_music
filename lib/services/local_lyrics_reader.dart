import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/lyrics.dart';
import '../models/song.dart';

class LocalLyricsReader {
  Future<LyricsDocument?> read(Song song) async {
    final path = song.filePath;
    if (path == null || path.isEmpty) return null;
    final audio = File(path);
    final dot = path.lastIndexOf('.');
    if (dot > path.lastIndexOf(Platform.pathSeparator)) {
      final stem = path.substring(0, dot);
      for (final extension in const ['.lrc', '.LRC', '.txt']) {
        final sidecar = File('$stem$extension');
        try {
          if (await sidecar.exists()) {
            final raw = await sidecar.readAsString();
            final document = LyricsParser.parse(raw, 'Archivo local');
            if (document != null) return document;
          }
        } catch (_) {
          // The media file may be readable even when a sidecar is not.
        }
      }
    }
    try {
      if (!await audio.exists()) return null;
      final name = path.toLowerCase();
      final raw = name.endsWith('.mp3')
          ? await _readId3(audio)
          : name.endsWith('.flac')
          ? await _readFlac(audio)
          : name.endsWith('.ogg') || name.endsWith('.opus')
          ? await _readOgg(audio)
          : name.endsWith('.m4a') || name.endsWith('.mp4')
          ? await _readM4a(audio)
          : null;
      return raw == null ? null : LyricsParser.parse(raw, 'Audio local');
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readId3(File file) async {
    final reader = await file.open();
    try {
      final header = await reader.read(10);
      if (header.length < 10 || ascii.decode(header.sublist(0, 3)) != 'ID3') {
        return null;
      }
      final version = header[3];
      if (version != 3 && version != 4) return null;
      final size = _syncsafe(header, 6);
      if (size <= 0 || size > 2 * 1024 * 1024) return null;
      final tag = await reader.read(size);
      var index = 0;
      String? fallback;
      while (index + 10 <= tag.length) {
        final id = ascii.decode(
          tag.sublist(index, index + 4),
          allowInvalid: true,
        );
        if (id.codeUnits.every((unit) => unit == 0)) break;
        final length = version == 4
            ? _syncsafe(tag, index + 4)
            : _be32(tag, index + 4);
        index += 10;
        if (length <= 0 || index + length > tag.length) break;
        if (id == 'USLT' || id == 'TXXX') {
          final body = tag.sublist(index, index + length);
          final encoding = body.first;
          final skip = id == 'USLT' ? 4 : 1;
          if (body.length > skip) {
            final text = _decodeText(body.sublist(skip), encoding);
            final separator = text.indexOf('\u0000');
            final lyrics = separator >= 0
                ? text.substring(separator + 1)
                : text;
            if (id == 'USLT' && lyrics.trim().isNotEmpty) return lyrics;
            if (id == 'TXXX' &&
                text
                    .substring(0, separator < 0 ? 0 : separator)
                    .toLowerCase()
                    .contains('lyric')) {
              fallback = lyrics;
            }
          }
        }
        index += length;
      }
      return fallback;
    } finally {
      await reader.close();
    }
  }

  Future<String?> _readFlac(File file) async {
    final reader = await file.open();
    try {
      final marker = await reader.read(4);
      if (ascii.decode(marker, allowInvalid: true) != 'fLaC') return null;
      while (true) {
        final header = await reader.read(4);
        if (header.length < 4) return null;
        final last = header[0] & 0x80 != 0;
        final type = header[0] & 0x7f;
        final length = (header[1] << 16) | (header[2] << 8) | header[3];
        if (type == 4 && length <= 2 * 1024 * 1024) {
          final block = await reader.read(length);
          if (block.length != length) return null;
          return _vorbisComments(block, 0);
        } else {
          await reader.setPosition(await reader.position() + length);
        }
        if (last) return null;
      }
    } finally {
      await reader.close();
    }
  }

  Future<String?> _readOgg(File file) async {
    final reader = await file.open();
    try {
      final packet = BytesBuilder(copy: false);
      for (var page = 0; page < 80; page++) {
        final header = await reader.read(27);
        if (header.length < 27 ||
            ascii.decode(header.sublist(0, 4), allowInvalid: true) != 'OggS') {
          return null;
        }
        final lacing = await reader.read(header[26]);
        if (lacing.length != header[26]) return null;
        for (final segmentLength in lacing) {
          final segment = await reader.read(segmentLength);
          if (segment.length != segmentLength) return null;
          packet.add(segment);
          if (packet.length > 2 * 1024 * 1024) return null;
          if (segmentLength < 255) {
            final bytes = packet.takeBytes();
            if (bytes.length >= 8 &&
                ascii.decode(bytes.sublist(0, 8), allowInvalid: true) ==
                    'OpusTags') {
              return _vorbisComments(bytes, 8);
            }
            if (bytes.length >= 7 &&
                bytes[0] == 3 &&
                ascii.decode(bytes.sublist(1, 7), allowInvalid: true) ==
                    'vorbis') {
              return _vorbisComments(bytes, 7);
            }
          }
        }
      }
      return null;
    } finally {
      await reader.close();
    }
  }

  Future<String?> _readM4a(File file) async {
    final reader = await file.open();
    try {
      final fileSize = await reader.length();
      Future<String?> search(int start, int end, int depth, bool lyrics) async {
        if (depth > 8) return null;
        var cursor = start;
        while (cursor + 8 <= end) {
          await reader.setPosition(cursor);
          final header = await reader.read(8);
          if (header.length < 8) return null;
          var size = _be32(header, 0);
          var headerLength = 8;
          if (size == 1) {
            final extra = await reader.read(8);
            if (extra.length < 8) return null;
            size = ByteData.sublistView(
              Uint8List.fromList(extra),
            ).getUint64(0, Endian.big);
            headerLength = 16;
          } else if (size == 0) {
            size = end - cursor;
          }
          if (size < headerLength || cursor + size > end) return null;
          final type = latin1.decode(header.sublist(4, 8));
          final bodyStart = cursor + headerLength;
          final bodyEnd = cursor + size;
          if (lyrics &&
              type == 'data' &&
              bodyEnd - bodyStart > 8 &&
              bodyEnd - bodyStart <= 1024 * 1024) {
            await reader.setPosition(bodyStart + 8);
            return utf8
                .decode(
                  await reader.read(bodyEnd - bodyStart - 8),
                  allowMalformed: true,
                )
                .replaceAll('\u0000', '')
                .trim();
          }
          if (const {
            'moov',
            'udta',
            'meta',
            'ilst',
            '\u00a9lyr',
          }.contains(type)) {
            final nestedStart = bodyStart + (type == 'meta' ? 4 : 0);
            final result = await search(
              nestedStart,
              bodyEnd,
              depth + 1,
              lyrics || type == '\u00a9lyr',
            );
            if (result != null && result.isNotEmpty) return result;
          }
          cursor = bodyEnd;
        }
        return null;
      }

      return await search(0, fileSize, 0, false);
    } finally {
      await reader.close();
    }
  }

  static String? _vorbisComments(List<int> block, int offset) {
    final data = ByteData.sublistView(Uint8List.fromList(block));
    var cursor = offset;
    int? nextLength() {
      if (cursor + 4 > block.length) return null;
      final value = data.getUint32(cursor, Endian.little);
      cursor += 4;
      return value;
    }

    final vendor = nextLength();
    if (vendor == null || cursor + vendor > block.length) return null;
    cursor += vendor;
    final count = nextLength();
    if (count == null) return null;
    String? fallback;
    for (var i = 0; i < count && i < 1000; i++) {
      final size = nextLength();
      if (size == null || cursor + size > block.length) return null;
      final entry = utf8.decode(
        block.sublist(cursor, cursor + size),
        allowMalformed: true,
      );
      cursor += size;
      final separator = entry.indexOf('=');
      if (separator <= 0) continue;
      final key = entry.substring(0, separator).toUpperCase();
      if (key == 'SYNCEDLYRICS') return entry.substring(separator + 1);
      if (key == 'LYRICS' || key == 'UNSYNCEDLYRICS') {
        fallback = entry.substring(separator + 1);
      }
    }
    return fallback;
  }

  static String _decodeText(List<int> bytes, int encoding) {
    if (encoding == 0) return latin1.decode(bytes);
    if (encoding == 3) return utf8.decode(bytes, allowMalformed: true);
    if (bytes.length < 2) return '';
    var little = encoding == 1;
    var start = 0;
    if (bytes[0] == 0xff && bytes[1] == 0xfe) {
      little = true;
      start = 2;
    } else if (bytes[0] == 0xfe && bytes[1] == 0xff) {
      little = false;
      start = 2;
    }
    final units = <int>[];
    for (var i = start; i + 1 < bytes.length; i += 2) {
      units.add(
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
      );
    }
    return String.fromCharCodes(units);
  }

  static int _syncsafe(List<int> bytes, int index) =>
      (bytes[index] << 21) |
      (bytes[index + 1] << 14) |
      (bytes[index + 2] << 7) |
      bytes[index + 3];

  static int _be32(List<int> bytes, int index) =>
      (bytes[index] << 24) |
      (bytes[index + 1] << 16) |
      (bytes[index + 2] << 8) |
      bytes[index + 3];
}
