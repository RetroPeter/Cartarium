import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../reader/reader_prefs.dart';
import 'api.dart';
import 'models.dart';
import 'repository.dart';

/// Darstellung: System folgt Hell/Dunkel des Geräts; OLED ist Dunkel mit echtem Schwarz.
enum Appearance { system, light, dark, oled }

/// Einstellungen des Geräts. Sprache und Darstellung lassen sich zusätzlich über
/// den Server auf allen Geräten gleich halten; die beiden Schalter dafür liegen
/// selbst auch auf dem Server. Ohne Anmeldung gilt immer der Stand des Geräts.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  static const _appearanceKey = 'appearance';
  static const _localeKey = 'locale';
  static const _readerKey = 'reader_prefs';
  static const supportedLanguages = ['de', 'en'];

  // Schlüssel in den Benutzereinstellungen auf dem Server
  static const _syncLanguageKey = 'sync_language';
  static const _syncAppearanceKey = 'sync_appearance';
  static const _languageKey = 'language';
  static const _remoteAppearanceKey = 'appearance';
  // Arten, die in Listen nicht erscheinen; wertet auch der Server aus
  static const _hiddenKindsKey = 'hidden_kinds';
  // „Sprache des Geräts“ ausdrücklich, damit ein fehlender Wert „noch nie gesetzt“ heißt
  static const _deviceLanguage = 'system';

  final SharedPreferences _prefs;
  Repository? _repo;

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

  /// Standard: Sprache gleich halten, Darstellung pro Gerät
  bool get syncLanguage => _prefs.getBool(_syncLanguageKey) ?? true;
  bool get syncAppearance => _prefs.getBool(_syncAppearanceKey) ?? false;

  /// Im Profil ausgeschaltete Inhalte (Comics, Hörbücher). Gilt pro Benutzer auf dem
  /// Server, der sie aus allen Listen nimmt; hier für Navigation und Filter.
  Set<BookKind> get hiddenKinds => {
    for (final n in _prefs.getStringList(_hiddenKindsKey) ?? const <String>[])
      BookKind.parse(n),
  };

  Future<void> setKindShown(BookKind kind, bool shown) async {
    final next = {...hiddenKinds};
    shown ? next.remove(kind) : next.add(kind);
    final names = [for (final k in next) k.name];
    await _prefs.setStringList(_hiddenKindsKey, names);
    notifyListeners();
    _push({_hiddenKindsKey: names});
  }

  /// Einstellungen des Lesers (Schrift, Farben, Blättern …)
  ReaderPrefs get readerPrefs {
    final raw = _prefs.getString(_readerKey);
    if (raw == null) return const ReaderPrefs();
    try {
      return ReaderPrefs.fromJson(jsonDecode(raw) as Json);
    } on FormatException {
      return const ReaderPrefs();
    }
  }

  // Ohne notifyListeners: nur der geöffnete Leser nutzt sie, und der hält sie selbst
  Future<void> setReaderPrefs(ReaderPrefs prefs) =>
      _prefs.setString(_readerKey, jsonEncode(prefs.toJson()));

  Future<void> setAppearance(Appearance a) async {
    await _setAppearanceLocal(a);
    if (syncAppearance) _push({_remoteAppearanceKey: a.name});
  }

  Future<void> setLanguage(String? code) async {
    await _setLanguageLocal(code);
    if (syncLanguage) _push({_languageKey: code ?? _deviceLanguage});
  }

  /// Einschalten nimmt die Einstellung dieses Geräts für alle anderen mit.
  Future<void> setSyncLanguage(bool on) async {
    await _prefs.setBool(_syncLanguageKey, on);
    notifyListeners();
    _push({
      _syncLanguageKey: on,
      if (on) _languageKey: locale?.languageCode ?? _deviceLanguage,
    });
  }

  Future<void> setSyncAppearance(bool on) async {
    await _prefs.setBool(_syncAppearanceKey, on);
    notifyListeners();
    _push({
      _syncAppearanceKey: on,
      if (on) _remoteAppearanceKey: appearance.name,
    });
  }

  /// Nach jeder Anmeldung: Schalter und Werte vom Server übernehmen; `null` beim Abmelden.
  Future<void> connect(Repository? repo) async {
    _repo = repo;
    if (repo == null) return;
    final Json remote;
    try {
      remote = await repo.preferences();
    } on ApiException {
      return; // ohne Netz bleibt der Stand des Geräts
    }
    // Gehört zum Konto, nicht zum Gerät: ohne Eintrag ist nichts ausgeblendet
    await _prefs.setStringList(_hiddenKindsKey, [
      for (final n in remote[_hiddenKindsKey] as List? ?? const []) '$n',
    ]);
    if (remote[_syncLanguageKey] case final bool on)
      await _prefs.setBool(_syncLanguageKey, on);
    if (remote[_syncAppearanceKey] case final bool on)
      await _prefs.setBool(_syncAppearanceKey, on);

    final missing = <String, Object?>{};
    if (syncLanguage) {
      switch (remote[_languageKey]) {
        case final String code when code == _deviceLanguage:
          await _setLanguageLocal(null);
        case final String code when supportedLanguages.contains(code):
          await _setLanguageLocal(code);
        case null:
          missing[_languageKey] = locale?.languageCode ?? _deviceLanguage;
      }
    }
    if (syncAppearance) {
      final a = Appearance.values.asNameMap()[remote[_remoteAppearanceKey]];
      if (a != null) {
        await _setAppearanceLocal(a);
      } else {
        missing[_remoteAppearanceKey] = appearance.name;
      }
    }
    // Erstes Gerät mit eingeschaltetem Abgleich: sein Stand wird der gemeinsame
    if (missing.isNotEmpty) _push(missing);
    notifyListeners();
  }

  Future<void> _setAppearanceLocal(Appearance a) async {
    await _prefs.setString(_appearanceKey, a.name);
    notifyListeners();
  }

  Future<void> _setLanguageLocal(String? code) async {
    if (code == null) {
      await _prefs.remove(_localeKey);
    } else {
      await _prefs.setString(_localeKey, code);
    }
    notifyListeners();
  }

  // shortcut: ohne Netz geht die Änderung verloren und gilt nur auf diesem Gerät,
  // bis man sie erneut setzt; eine Warteschlange lohnt sich für zwei Werte nicht
  void _push(Map<String, Object?> patch) =>
      unawaited(_repo?.patchPreferences(patch).catchError((_) {}));
}
