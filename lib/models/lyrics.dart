class LyricWord {
  const LyricWord(this.time, this.text);

  final Duration time;
  final String text;
}

class LyricLine {
  const LyricLine({required this.text, this.time, this.words = const []});

  final String text;
  final Duration? time;
  final List<LyricWord> words;
}

class LyricsDocument {
  const LyricsDocument({required this.lines, required this.source});

  final List<LyricLine> lines;
  final String source;

  bool get isTimed => lines.any((line) => line.time != null);
  bool get hasWordTiming => lines.any((line) => line.words.isNotEmpty);

  int activeIndex(Duration position, {Duration offset = Duration.zero}) {
    if (!isTimed) return -1;
    final adjusted = position + offset;
    var low = 0;
    var high = lines.length - 1;
    var found = -1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final time = lines[middle].time;
      if (time == null || time > adjusted) {
        high = middle - 1;
      } else {
        found = middle;
        low = middle + 1;
      }
    }
    return found;
  }
}

class LyricsParser {
  static final _lineTime = RegExp(r'\[(\d+):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final _wordTime = RegExp(r'<(\d+):(\d{2})(?:[.:](\d{1,3}))?>');
  static final _metadata = RegExp(r'^\[[a-zA-Z]+:');

  static LyricsDocument? parse(String raw, String source) {
    final timed = <LyricLine>[];
    final plain = <LyricLine>[];
    var shift = Duration.zero;
    for (final rawLine in raw.replaceAll('\r', '').split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.toLowerCase().startsWith('[offset:')) {
        final value = RegExp(
          r'^\[offset:([+-]?\d+)\]',
          caseSensitive: false,
        ).firstMatch(line);
        if (value != null) {
          shift = Duration(milliseconds: int.parse(value.group(1)!));
        }
        continue;
      }
      final stamps = _lineTime.allMatches(line).toList();
      if (stamps.isEmpty) {
        if (!_metadata.hasMatch(line)) plain.add(LyricLine(text: line));
        continue;
      }
      final content = line.substring(stamps.last.end).trim();
      final words = <LyricWord>[];
      final wordStamps = _wordTime.allMatches(content).toList();
      if (wordStamps.isNotEmpty) {
        for (var i = 0; i < wordStamps.length; i++) {
          final start = wordStamps[i].end;
          final end = i + 1 < wordStamps.length
              ? wordStamps[i + 1].start
              : content.length;
          final word = content.substring(start, end);
          if (word.trim().isNotEmpty) {
            words.add(LyricWord(_time(wordStamps[i]) + shift, word));
          }
        }
      }
      final text = wordStamps.isEmpty
          ? content
          : content.replaceAll(_wordTime, '').trim();
      for (final stamp in stamps) {
        final difference = _time(stamp) - _time(stamps.first);
        timed.add(
          LyricLine(
            text: text,
            time: _time(stamp) + shift,
            words: difference == Duration.zero
                ? words
                : words
                      .map(
                        (word) => LyricWord(word.time + difference, word.text),
                      )
                      .toList(),
          ),
        );
      }
    }
    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.time!.compareTo(b.time!));
      return LyricsDocument(lines: timed, source: source);
    }
    if (plain.isNotEmpty) return LyricsDocument(lines: plain, source: source);
    return null;
  }

  static Duration _time(RegExpMatch match) {
    final fraction = match.group(3) ?? '0';
    final ms = int.parse(fraction.padRight(3, '0'));
    return Duration(
      minutes: int.parse(match.group(1)!),
      seconds: int.parse(match.group(2)!),
      milliseconds: ms,
    );
  }
}
