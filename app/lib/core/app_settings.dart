import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Darstellung: System folgt Hell/Dunkel des Geräts; OLED ist Dunkel mit echtem Schwarz.
enum Appearance { system, light, dark, oled }

/// Einstellungen pro Gerät (nicht auf dem Server), damit z. B. das Handy OLED
/// und der PC Hell nutzen kann.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  static const _appearanceKey = 'appearance';
  static const _localeKey = 'locale';
  static const _readerFontKey = 'reader_font_size';
  static const supportedLanguages = ['de', 'en'];

  final SharedPreferences _prefs;

  static Future<AppSettings> load() async =>
      AppSettings._(await SharedPreferences.getInstance());

  Appearance get appearance =>
      Appearance.values.asNameMap()[_prefs.getString(_appearanceKey)] ??
      Appearance.system;

  /// `null` = Sprache des Geräts
  Locale? get locale {
    final code = _prefs.getString(_localeKey);
    return code == null ? null : Locale(code);
  }

  /// Schriftgröße im Leser in Prozent
  int get readerFontSize => _prefs.getInt(_readerFontKey) ?? 100;

  // Ohne notifyListeners: nur der Leser liest den Wert, und zwar beim Öffnen
  Future<void> setReaderFontSize(int percent) =>
      _prefs.setInt(_readerFontKey, percent);

  Future<void> setAppearance(Appearance a) async {
    await _prefs.setString(_appearanceKey, a.name);
    notifyListeners();
  }

  Future<void> setLanguage(String? code) async {
    if (code == null) {
      await _prefs.remove(_localeKey);
    } else {
      await _prefs.setString(_localeKey, code);
    }
    notifyListeners();
  }
}
