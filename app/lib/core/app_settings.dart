import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/sleep_schedule.dart';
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
  static const _readerBooksKey = 'reader_books';
  static const _remoteReaderKey = 'reader';
  static const _cacheKey = 'book_cache_mb';
  static const supportedLanguages = ['de', 'en'];

  // Schlüssel in den Benutzereinstellungen auf dem Server
  static const _syncLanguageKey = 'sync_language';
  static const _syncAppearanceKey = 'sync_appearance';
  static const _languageKey = 'language';
  static const _remoteAppearanceKey = 'appearance';
  // Arten, die in Listen nicht erscheinen; wertet auch der Server aus
  static const _hiddenKindsKey = 'hidden_kinds';
  static const _libraryControlsKey = 'library_controls_open';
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

  /// Handy: Sortierung und Filter über der Bibliothek aufgeklappt (nur dieses Gerät)
  bool get libraryControlsOpen => _prefs.getBool(_libraryControlsKey) ?? true;

  Future<void> setLibraryControlsOpen(bool open) async {
    await _prefs.setBool(_libraryControlsKey, open);
    notifyListeners();
  }

  static const _seriesNumberKey = 'series_number_on_cover';

  /// Nummer in der Reihe als Band auf den Covern: ein Schalter für alle Listen, anders
  /// als Raster und Kartengröße (nur dieses Gerät)
  bool get seriesNumberOnCover => _prefs.getBool(_seriesNumberKey) ?? true;

  Future<void> setSeriesNumberOnCover(bool on) async {
    await _prefs.setBool(_seriesNumberKey, on);
    notifyListeners();
  }

  Future<void> setKindShown(BookKind kind, bool shown) async {
    final next = {...hiddenKinds};
    shown ? next.remove(kind) : next.add(kind);
    final names = [for (final k in next) k.name];
    await _prefs.setStringList(_hiddenKindsKey, names);
    // Der Server nimmt die Arten aus allen Listen: erst dort ablegen, dann neu aufbauen,
    // sonst laden die Listen noch den alten Stand. Ohne Netz baut die App trotzdem neu.
    await _repo?.patchPreferences({_hiddenKindsKey: names}).catchError((_) {});
    notifyListeners();
  }

  /// Größe des Buch-Zwischenspeichers in MB, 0 = aus (gilt pro Gerät)
  /// Ansicht einer Bücherliste (Sortierung, Raster, Kartengröße …), je Liste auf diesem Gerät
  ListLayout listLayout(String list) {
    final raw = _prefs.getString('list_layout_$list');
    try {
      if (raw != null)
        return ListLayout.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      // Kaputter oder alter Eintrag: Standard
    }
    return const ListLayout();
  }

  Future<void> setListLayout(String list, ListLayout layout) =>
      _prefs.setString('list_layout_$list', jsonEncode(layout.toJson()));

  static const _sidebarKey = 'sidebar_order';

  /// Reihenfolge der Bereiche in Seitenleiste und unterer Leiste (Namen der Bereiche);
  /// leer = Standard. Gilt auf allen Geräten.
  List<String> get sidebarOrder =>
      _prefs.getStringList(_sidebarKey) ?? const [];

  Future<void> setSidebarOrder(List<String> order) async {
    await _prefs.setStringList(_sidebarKey, order);
    notifyListeners();
    _push({_sidebarKey: order});
  }

  static const _hiddenAreasKey = 'sidebar_hidden';

  /// Im Menü ausgeblendete Bereiche (Namen). Nur der Menüpunkt verschwindet, die
  /// Inhalte bleiben in der Bibliothek. Gilt auf allen Geräten.
  Set<String> get hiddenAreas => {...?_prefs.getStringList(_hiddenAreasKey)};

  Future<void> setHiddenAreas(Set<String> areas) async {
    await _prefs.setStringList(_hiddenAreasKey, [...areas]);
    notifyListeners();
    _push({
      _hiddenAreasKey: [...areas],
    });
  }

  static const _readAtKey = 'auto_read_percent';
  static const _heardAtKey = 'auto_heard_percent';

  /// Ab diesem Fortschritt gilt ein Buch automatisch als gelesen (Konto, alle Geräte)
  int get readAt => _prefs.getInt(_readAtKey) ?? 99;

  /// Dasselbe für Hörbücher: Abspann und Danksagung zählen oft nicht mehr
  int get heardAt => _prefs.getInt(_heardAtKey) ?? 97;

  Future<void> setReadAt(int percent, {required bool audio}) async {
    final key = audio ? _heardAtKey : _readAtKey;
    await _prefs.setInt(key, percent);
    notifyListeners();
    _push({key: percent});
  }

  static const _matchShowAllKey = 'match_show_all';

  /// „Abgleich prüfen“ zeigt alle Felder statt nur der Unterschiede. Bleibt, bis man es
  /// wieder umstellt (Konto, alle Geräte). Ohne Benachrichtigung: Nur der Prüfschritt
  /// liest den Wert, und der zeichnet sich selbst neu.
  bool get matchShowAll => _prefs.getBool(_matchShowAllKey) ?? false;

  Future<void> setMatchShowAll(bool on) async {
    await _prefs.setBool(_matchShowAllKey, on);
    _push({_matchShowAllKey: on});
  }

  static const _autoSleepKey = 'auto_sleep';

  /// Schlaftimer, der nachts von selbst startet; `null` = aus (Konto, alle Geräte)
  SleepSchedule? get autoSleep => SleepSchedule.fromJson(
    jsonDecode(_prefs.getString(_autoSleepKey) ?? 'null'),
  );

  Future<void> setAutoSleep(SleepSchedule? schedule) async {
    final json = schedule?.toJson();
    await _prefs.setString(_autoSleepKey, jsonEncode(json));
    notifyListeners();
    _push({_autoSleepKey: json});
  }

  int get cacheMb => _prefs.getInt(_cacheKey) ?? 1024;

  Future<void> setCacheMb(int mb) async {
    await _prefs.setInt(_cacheKey, mb);
    notifyListeners();
  }

  /// Einstellungen des Lesers (Schrift, Farben, Blättern …) für alle Bücher
  ReaderPrefs get readerPrefs => _readerFrom(_prefs.getString(_readerKey));

  /// Eigene Einstellungen eines Buches, sonst `null`
  ReaderPrefs? bookPrefs(int id) => switch (_bookPrefs['$id']) {
    final Map<String, Object?> j => ReaderPrefs.fromJson(j),
    _ => null,
  };

  ReaderPrefs readerPrefsFor(int id) => bookPrefs(id) ?? readerPrefs;

  ReaderPrefs _readerFrom(String? raw) {
    if (raw == null) return const ReaderPrefs();
    try {
      return ReaderPrefs.fromJson(jsonDecode(raw) as Json);
    } on FormatException {
      return const ReaderPrefs();
    }
  }

  Json get _bookPrefs {
    try {
      return jsonDecode(_prefs.getString(_readerBooksKey) ?? '{}') as Json;
    } on FormatException {
      return {};
    }
  }

  // Ohne notifyListeners: nur der geöffnete Leser nutzt sie, und der hält sie selbst.
  // Mit `book` gelten sie nur für dieses Buch.
  Future<void> setReaderPrefs(ReaderPrefs prefs, {int? book}) async {
    final json = prefs.toJson();
    if (book == null) {
      await _prefs.setString(_readerKey, jsonEncode(json));
      _push({_remoteReaderKey: json});
    } else {
      await _prefs.setString(
        _readerBooksKey,
        jsonEncode({..._bookPrefs, '$book': json}),
      );
      // shortcut: alle Bücher liegen in den Benutzer-Einstellungen (64 KB, rund 250
      // Bücher mit eigenen Einstellungen); bei mehr Bedarf eine eigene Tabelle
      _push({
        _readerBooksKey: {'$book': json},
      });
    }
  }

  /// Buch folgt wieder den Einstellungen für alle Bücher
  Future<void> clearBookPrefs(int book) async {
    await _prefs.setString(
      _readerBooksKey,
      jsonEncode({..._bookPrefs}..remove('$book')),
    );
    _push({
      _readerBooksKey: {'$book': null},
    });
  }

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
    for (final key in [_sidebarKey, _hiddenAreasKey]) {
      if (remote[key] case final List names)
        await _prefs.setStringList(key, [for (final n in names) '$n']);
    }
    for (final key in [_readAtKey, _heardAtKey]) {
      if (remote[key] case final num v) await _prefs.setInt(key, v.toInt());
    }
    await _prefs.setString(_autoSleepKey, jsonEncode(remote[_autoSleepKey]));
    for (final key in [_syncAppearanceKey, _matchShowAllKey]) {
      if (remote[key] case final bool on) await _prefs.setBool(key, on);
    }

    // Lese-Einstellungen gelten immer auf allen Geräten
    final missing = <String, Object?>{};
    if (remote[_remoteReaderKey] case final Map<String, Object?> r) {
      await _prefs.setString(_readerKey, jsonEncode(r));
    } else {
      missing[_remoteReaderKey] = readerPrefs.toJson();
    }
    await _prefs.setString(
      _readerBooksKey,
      jsonEncode(remote[_readerBooksKey] as Map? ?? const {}),
    );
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

enum CardSize { small, medium, large }

/// Gemerkte Ansicht einer Bücherliste
class ListLayout {
  const ListLayout({
    this.sort,
    this.reverse = false,
    this.grid = true,
    this.cardSize = CardSize.medium,
    this.collapseSeries = false,
  });

  ListLayout.fromJson(Map<String, Object?> j)
    : sort = BookSort.values.asNameMap()[j['sort']],
      reverse = j['reverse'] == true,
      grid = j['grid'] != false,
      cardSize = CardSize.values.asNameMap()[j['card']] ?? CardSize.medium,
      collapseSeries = j['collapse'] == true;

  /// `null` = Standard der Liste
  final BookSort? sort;
  final bool reverse;
  final bool grid;
  final CardSize cardSize;
  final bool collapseSeries;

  Map<String, Object?> toJson() => {
    'sort': sort?.name,
    'reverse': reverse,
    'grid': grid,
    'card': cardSize.name,
    'collapse': collapseSeries,
  };

  ListLayout copyWith({
    BookSort? sort,
    bool? reverse,
    bool? grid,
    CardSize? cardSize,
    bool? collapseSeries,
  }) => ListLayout(
    sort: sort ?? this.sort,
    reverse: reverse ?? this.reverse,
    grid: grid ?? this.grid,
    cardSize: cardSize ?? this.cardSize,
    collapseSeries: collapseSeries ?? this.collapseSeries,
  );
}
