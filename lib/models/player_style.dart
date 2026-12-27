import 'package:flutter/material.dart';

/// Temas del reproductor copiados tal cual de Mochy Music (`PlayerStyle`).
///
/// El orden de columnas y variantes coincide con `PlayerStyle.selectorColumns`:
/// - Columna 1: Flagship
/// - Columna 2: Tocadiscos
/// - Columna 3: Video completo
/// - Columna 4: iPod
/// - Columna 5: Mesita (variante debajo: Reloj grande)
/// - Columna 6: Poster
/// - Columna 7: Timeline (variante debajo: Escenario de letras)
enum PlayerStyle {
  flagship(
    key: 'FLAGSHIP',
    displayName: 'Flagship',
    editable: true,
    turnable: false,
    startsSideways: false,
  ),
  turntable(
    key: 'TURNTABLE',
    displayName: 'Tocadiscos',
    editable: true,
    turnable: false,
    startsSideways: false,
  ),
  video(
    key: 'VIDEO',
    displayName: 'Video completo',
    editable: true,
    turnable: false,
    startsSideways: true,
  ),
  ipod(
    key: 'IPOD',
    displayName: 'iPod',
    editable: true,
    turnable: false,
    startsSideways: false,
  ),
  bedsideTiles(
    key: 'BEDSIDE_TILES',
    displayName: 'Mesita',
    editable: true,
    turnable: true,
    startsSideways: true,
  ),
  bedside(
    key: 'BEDSIDE',
    displayName: 'Reloj grande',
    editable: true,
    turnable: true,
    startsSideways: false,
  ),
  poster(
    key: 'POSTER',
    displayName: 'Poster',
    editable: true,
    turnable: true,
    startsSideways: false,
  ),
  timeline(
    key: 'TIMELINE',
    displayName: 'Timeline',
    editable: false,
    turnable: true,
    startsSideways: false,
  ),
  lyrics(
    key: 'LYRICS',
    displayName: 'Escenario de letras',
    editable: false,
    turnable: true,
    startsSideways: false,
  );

  const PlayerStyle({
    required this.key,
    required this.displayName,
    required this.editable,
    required this.turnable,
    required this.startsSideways,
  });

  final String key;
  final String displayName;
  final bool editable;
  final bool turnable;
  final bool startsSideways;

  bool get isBedside => this == bedside || this == bedsideTiles;
  bool get flagshipFamily => this == flagship || this == turntable;

  /// Columnas exactas del selector de Mochy Music (algunas apilan una
  /// variante vertical debajo de la principal).
  static const List<List<PlayerStyle>> selectorColumns = [
    [flagship],
    [turntable],
    [video],
    [ipod],
    [bedsideTiles, bedside],
    [poster],
    [timeline, lyrics],
  ];

  static PlayerStyle fromKey(String? raw) {
    for (final style in values) {
      if (style.key == raw) return style;
    }
    return flagship;
  }
}

/// Variantes de fondo para Flagship / Tocadiscos / Poster.
enum FlagshipBackgroundStyle {
  ambient('AMBIENT', 'Ambiental'),
  coverGradient('COVER_GRADIENT', 'Degradado de portada'),
  darkGradient('DARK_GRADIENT', 'Degradado oscuro'),
  solid('SOLID', 'Sólido');

  const FlagshipBackgroundStyle(this.key, this.label);
  final String key;
  final String label;

  static FlagshipBackgroundStyle fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return ambient;
  }
}

/// Apariencias del iPod Classic en Mochy (`IpodTheme`).
enum IpodThemeStyle {
  silver('SILVER', 'Plateado'),
  black('BLACK', 'Negro'),
  u2('U2', 'U2'),
  trueDark('TRUE_DARK', 'Negro puro');

  const IpodThemeStyle(this.key, this.label);
  final String key;
  final String label;

  static IpodThemeStyle fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return silver;
  }
}

/// Tintes nocturnos de Mesita / Reloj grande (`BedsideTint`).
enum BedsideTintStyle {
  white('WHITE', 'Blanco'),
  orange('ORANGE', 'Naranja cálido'),
  cover('COVER', 'Color de portada');

  const BedsideTintStyle(this.key, this.label);
  final String key;
  final String label;

  static BedsideTintStyle fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return white;
  }
}

/// Esferas de reloj en Reloj grande (`BedsideClockFace`).
enum BedsideClockFace {
  big('BIG', 'Grande'),
  stacked('STACKED', 'Apilado'),
  analog('ANALOG', 'Analógico'),
  cover('COVER', 'Portada');

  const BedsideClockFace(this.key, this.label);
  final String key;
  final String label;

  static BedsideClockFace fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return big;
  }
}

/// Contenido de la etiqueta del disco en Tocadiscos (`DiscLabelContent`).
enum DiscLabelMode {
  songName('SONG_NAME', 'Nombre de la canción'),
  artist('ARTIST', 'Artista'),
  songAndArtist('SONG_AND_ARTIST', 'Canción y artista'),
  none('NONE', 'Ninguno');

  const DiscLabelMode(this.key, this.label);
  final String key;
  final String label;

  static DiscLabelMode fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return songAndArtist;
  }
}

/// Dos tonos extraídos de la carátula para Timeline, Escenario de letras y
/// detalles de estilos alternativos (`StyleTones` en `StyleKit.kt` de Mochy).
@immutable
class StyleTones {
  const StyleTones({
    required this.played,
    required this.remaining,
    required this.ink,
    required this.inkSoft,
    required this.chip,
  });

  final Color played;
  final Color remaining;
  final Color ink;
  final Color inkSoft;
  final Color chip;

  /// Mismo algoritmo de `rememberStyleTones()` en Mochy Music:
  /// `saturation = (hsl.s * 0.42).clamp(0.06, 0.24)`
  /// `played = lightness 0.45`, `remaining = lightness 0.30`,
  /// `ink = 0xFFF1ECEC`.
  factory StyleTones.fromSeed(Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final saturation = (hsl.saturation * 0.42).clamp(0.06, 0.24);
    Color tone(double lightness) =>
        HSLColor.fromAHSL(1.0, hsl.hue, saturation, lightness).toColor();
    const ink = Color(0xFFF1ECEC);
    return StyleTones(
      played: tone(0.45),
      remaining: tone(0.30),
      ink: ink,
      inkSoft: ink.withValues(alpha: 0.62),
      chip: Colors.white.withValues(alpha: 0.22),
    );
  }
}
