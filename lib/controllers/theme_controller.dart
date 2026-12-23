import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

/// Guarda el modo y el color de acento por separado.
class ThemeController extends ChangeNotifier {
  ThemeController({String? initialKey, String? initialAccentKey})
    : _isDark = initialKey == 'light'
          ? false
          : initialKey == 'dark'
          ? true
          : AppPalettes.byKey(initialKey).isDark,
      _accentKey =
          _validAccent(initialAccentKey) ??
          _validAccent(initialKey) ??
          'midnight';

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

  bool get isDark => _isDark;
  String get accentKey => _accentKey;
  String get currentKey => _isDark ? 'dark' : 'light';
  List<String> get availableKeys => const ['light', 'dark'];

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
}
