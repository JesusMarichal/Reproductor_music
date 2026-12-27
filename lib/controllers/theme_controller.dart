import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/player_style.dart';
import '../theme/app_theme.dart';

/// Guarda el modo, el color de acento y el tema del reproductor (estilos de
/// Mochy Music).
class ThemeController extends ChangeNotifier {
  ThemeController({
    String? initialKey,
    String? initialAccentKey,
    String? initialPlayerStyleKey,
    String? initialFlagshipBgKey,
    String? initialIpodThemeKey,
    String? initialBedsideTintKey,
    String? initialBedsideClockKey,
    String? initialDiscLabelKey,
    bool? initialPosterVisualizer,
    bool? initialVideoWholeFit,
    bool? initialBedsideTurned,
  }) : _isDark = initialKey == 'light'
           ? false
           : initialKey == 'dark'
           ? true
           : AppPalettes.byKey(initialKey).isDark,
       _accentKey =
           _validAccent(initialAccentKey) ??
           _validAccent(initialKey) ??
           'midnight',
       _playerStyle = PlayerStyle.fromKey(initialPlayerStyleKey),
       _flagshipBgStyle = FlagshipBackgroundStyle.fromKey(initialFlagshipBgKey),
       _ipodTheme = IpodThemeStyle.fromKey(initialIpodThemeKey),
       _bedsideTint = BedsideTintStyle.fromKey(initialBedsideTintKey),
       _bedsideClockFace = BedsideClockFace.fromKey(initialBedsideClockKey),
       _discLabelMode = DiscLabelMode.fromKey(initialDiscLabelKey),
       _posterVisualizer = initialPosterVisualizer ?? false,
       _videoWholeFit = initialVideoWholeFit ?? false,
       _bedsideTilesTurned = initialBedsideTurned ?? true;

  static const List<String> accentKeys = [
    'midnight',
    'ember',
    'indigo',
    'ocean',
    'violet',
    'pink',
    'forest',
  ];

  static String? _validAccent(String? key) =>
      accentKeys.contains(key) ? key : null;

  bool _isDark;
  String _accentKey;
  PlayerStyle _playerStyle;
  FlagshipBackgroundStyle _flagshipBgStyle;
  IpodThemeStyle _ipodTheme;
  BedsideTintStyle _bedsideTint;
  BedsideClockFace _bedsideClockFace;
  DiscLabelMode _discLabelMode;
  bool _posterVisualizer;
  bool _videoWholeFit;
  bool _bedsideTilesTurned;

  bool get isDark => _isDark;
  String get accentKey => _accentKey;
  String get currentKey => _isDark ? 'dark' : 'light';
  List<String> get availableKeys => const ['light', 'dark'];

  PlayerStyle get playerStyle => _playerStyle;
  FlagshipBackgroundStyle get flagshipBgStyle => _flagshipBgStyle;
  IpodThemeStyle get ipodTheme => _ipodTheme;
  BedsideTintStyle get bedsideTint => _bedsideTint;
  BedsideClockFace get bedsideClockFace => _bedsideClockFace;
  DiscLabelMode get discLabelMode => _discLabelMode;
  bool get posterVisualizer => _posterVisualizer;
  bool get videoWholeFit => _videoWholeFit;
  bool get bedsideTilesTurned => _bedsideTilesTurned;

  AppPalette get palette {
    final base = _isDark ? AppPalettes.neutralDark : AppPalettes.neutralLight;
    final color = AppPalettes.byKey(_accentKey).primary;
    return AppPalette(
      key: base.key,
      name: base.name,
      brightness: base.brightness,
      primary: color,
      accent: color,
      background: base.background,
    );
  }

  ThemeData get theme => buildAppTheme(palette);
  String themeName(String key) => key == 'light' ? 'Claro' : 'Oscuro';
  String accentName(String key) => AppPalettes.byKey(key).name;
  Color accentColor(String key) => AppPalettes.byKey(key).primary;

  PaletteTones tonesFor(String key) {
    final base = key == 'light'
        ? AppPalettes.neutralLight
        : AppPalettes.neutralDark;
    final color = accentColor(_accentKey);
    return tonesOf(
      AppPalette(
        key: base.key,
        name: base.name,
        brightness: base.brightness,
        primary: color,
        accent: color,
        background: base.background,
      ),
    );
  }

  Future<void> setTheme(String key) async {
    if (key != 'light' && key != 'dark') return;
    final next = key == 'dark';
    if (_isDark == next) return;
    _isDark = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_key', key);
  }

  Future<void> setAccent(String key) async {
    if (_validAccent(key) == null || _accentKey == key) return;
    _accentKey = key;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accent_key', key);
  }

  Future<void> setPlayerStyle(PlayerStyle style) async {
    if (_playerStyle == style) return;
    _playerStyle = style;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('player_style_key', style.key);
  }

  Future<void> setFlagshipBgStyle(FlagshipBackgroundStyle bg) async {
    if (_flagshipBgStyle == bg) return;
    _flagshipBgStyle = bg;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('flagship_bg_style_key', bg.key);
  }

  Future<void> setIpodTheme(IpodThemeStyle theme) async {
    if (_ipodTheme == theme) return;
    _ipodTheme = theme;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ipod_theme_key', theme.key);
  }

  Future<void> setBedsideTint(BedsideTintStyle tint) async {
    if (_bedsideTint == tint) return;
    _bedsideTint = tint;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bedside_tint_key', tint.key);
  }

  Future<void> setBedsideClockFace(BedsideClockFace face) async {
    if (_bedsideClockFace == face) return;
    _bedsideClockFace = face;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bedside_clock_face_key', face.key);
  }

  Future<void> setDiscLabelMode(DiscLabelMode mode) async {
    if (_discLabelMode == mode) return;
    _discLabelMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('disc_label_mode_key', mode.key);
  }

  Future<void> setPosterVisualizer(bool enabled) async {
    if (_posterVisualizer == enabled) return;
    _posterVisualizer = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('poster_visualizer_key', enabled);
  }

  Future<void> setVideoWholeFit(bool whole) async {
    if (_videoWholeFit == whole) return;
    _videoWholeFit = whole;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('video_whole_fit_key', whole);
  }

  Future<void> setBedsideTilesTurned(bool turned) async {
    if (_bedsideTilesTurned == turned) return;
    _bedsideTilesTurned = turned;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('bedside_tiles_turned_key', turned);
  }
}
