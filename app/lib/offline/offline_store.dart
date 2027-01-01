import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/repository.dart';
import '../core/sort_names.dart';

/// Bewusst gespeicherte Bücher für unterwegs, je Server und Benutzer getrennt.
///
/// Aufbau: `<Dokumente>/offline/<Konto>/<Buch-ID>/` mit `book.json` (Antwort des
/// Servers), `cover.jpg`, den Dateien `<Position>.<Format>` und `state.json`
/// (letzter Lesestand und noch nicht gesendete Sitzungen).
/// Fertig ist ein Buch erst, wenn `book.json` liegt: das wird zuletzt geschrieben.
///
/// Fortschritt und Sitzungen laufen immer hierüber: klappt das Senden nicht,
/// bleiben sie liegen und gehen beim nächsten Kontakt raus.
class OfflineStore extends ChangeNotifier {
  OfflineStore._(this._root, this.userId);

  final Directory _root;
  final int userId;
  final _books = <int, BookDetail>{};
  final _states = <int, _State>{};

  /// Laufende Downloads, Anteil 0–1
  final downloads = <int, double>{};

  static const _metaFile = 'meta.json';

  /// Im Browser gibt es nichts zu speichern.
  static Future<OfflineStore?> open(String server, int userId) async {
    if (kIsWeb) return null;
    final store = OfflineStore._(await _account(server, userId), userId);
    await store._load();
    return store;
  }

  static Future<Directory> _account(String server, int userId) async {
    final docs = await getApplicationDocumentsDirectory();
    final account = base64Url
        .encode(utf8.encode('$server#$userId'))
        .replaceAll('=', '');
    return Directory('${docs.path}/offline/$account');
  }

  /// Der Server ist unter einer neuen Adresse erreichbar: seine Bücher ziehen um.
  /// Liegen dort schon welche, bleibt beides, wie es ist.
  static Future<void> move(String from, String to, int userId) async {
    if (kIsWeb) return;
    final source = await _account(from, userId);
    final target = await _account(to, userId);
    if (!await source.exists() || await target.exists()) return;
    await source.rename(target.path);
  }

  List<BookDetail> get books =>
      _books.values.toList()..sort((a, b) => compareNames(a.title, b.title));
  bool has(int id) => _books.containsKey(id);
  bool get isEmpty => _books.isEmpty;

  Directory _dir(int id) => Directory('${_root.path}/$id');
  File? file(int id, BookFile f) {
    // Gespeichert unter dem Format von damals: Der Server kann die Datei inzwischen
    // umgewandelt haben (CBR in CBZ), auf dem Gerät liegt weiter die geladene.
    final saved = _books[id]?.files.where((s) => s.position == f.position);
    if (saved == null) return null;
    final format = saved.firstOrNull?.format ?? f.format;
    return File('${_dir(id).path}/${f.position}.$format');
  }

  File? cover(int id) {
    final f = File('${_dir(id).path}/cover.jpg');
    return has(id) && f.existsSync() ? f : null;
  }

  /// Neuester bekannter Stand: lokal gelesen oder vom Server
  Progress? progressOf(BookDetail book) {
    final local = _states[book.id]?.progress;
    final server = book.progress;
    if (local == null) return server;
    if (server == null) return local;
    return local.updatedAt >= server.updatedAt ? local : server;
  }

  Future<void> _load() async {
    if (!await _root.exists()) return;
    await for (final e in _root.list()) {
      final id = int.tryParse(
        e.uri.pathSegments.where((s) => s.isNotEmpty).last,
      );
      if (e is! Directory || id == null) continue;
      // Beschädigtes gilt als nicht vorhanden, und zwar jede Datei für sich:
      // Ein unlesbarer Lesestand kostet nicht das Buch.
      final state = await _read('${e.path}/state.json', _State.fromJson);
      if (state != null) _states[id] = state;
      final book = await _read('${e.path}/book.json', BookDetail.fromJson);
      if (book != null) {
        _books[id] = book;
        continue;
      }
      // Abgebrochener Download oder entferntes Buch: nur Wartendes behalten
      if (_states.containsKey(id)) {
        await for (final f in e.list()) {
          if (!f.path.endsWith('/state.json')) await f.delete(recursive: true);
        }
      } else {
        await e.delete(recursive: true);
      }
    }
  }

  static Future<T?> _read<T>(String path, T Function(Json) parse) async {
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      return parse(jsonDecode(await file.readAsString()) as Json);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  // ---- Speichern und Entfernen ----

  /// Lädt alle Dateien und das Cover. Bricht etwas ab, bleibt nichts Halbes liegen.
  Future<void> save(Repository repo, BookDetail book) async {
    if (has(book.id) || downloads.containsKey(book.id)) return;
    final dir = _dir(book.id);
    final total = book.files.fold<int>(0, (s, f) => s + f.size);
    var done = 0;
    downloads[book.id] = 0;
    notifyListeners();
    try {
      await dir.create(recursive: true);
      for (final f in book.files) {
        await repo.downloadFile(
          book.id,
          f.position,
          '${dir.path}/${f.position}.${f.format}',
          onProgress: (received, _) {
            downloads[book.id] = total > 0
                ? min(1, (done + received) / total)
                : 0;
            notifyListeners();
          },
        );
        done += f.size;
      }
      if (book.hasCover)
        await File(
          '${dir.path}/cover.jpg',
        ).writeAsBytes(await repo.cover(book.id));
      await File('${dir.path}/book.json').writeAsString(jsonEncode(book.raw));
      _books[book.id] = book;
    } catch (_) {
      if (await dir.exists()) await dir.delete(recursive: true);
      rethrow;
    } finally {
      downloads.remove(book.id);
      notifyListeners();
    }
  }

  /// Entfernt das Buch; noch nicht gesendeter Fortschritt bleibt in der Warteschlange.
  Future<void> remove(int id) async {
    _books.remove(id);
    await _writing;
    final dir = _dir(id);
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        if (!e.path.endsWith('/state.json')) await e.delete(recursive: true);
      }
    }
    if (!(_states[id]?.waiting ?? false)) await _dropState(id);
    notifyListeners();
  }

  /// Abmelden, Konto gelöscht oder Frist abgelaufen: alles weg, auch die Warteschlange.
  Future<void> removeAll() async {
    _books.clear();
    _states.clear();
    await _writing;
    if (await _root.exists()) await _root.delete(recursive: true);
    notifyListeners();
  }

  Future<int> sizeInBytes() async {
    if (!await _root.exists()) return 0;
    var sum = 0;
    await for (final e in _root.list(recursive: true)) {
      if (e is File) sum += await e.length();
    }
    return sum;
  }

  // ---- Fortschritt und Sitzungen ----

  /// Speichert lokal und schickt an den Server; ohne Netz geht es später raus.
  Future<void> saveProgress(Repository repo, int id, Progress progress) async {
    final state = _states[id] ?? _State();
    state
      ..progress = progress
      ..pending = true;
    await _writeState(id, state);
    await _flush(repo, id);
  }

  Future<void> addSession(
    Repository repo,
    int id,
    DateTime start,
    Duration length, {
    double? percentFrom,
    double? percentTo,
  }) async {
    final state = _states[id] ?? _State();
    state.sessions.add({
      'started_at': start.millisecondsSinceEpoch ~/ 1000,
      'seconds': length.inSeconds,
      'percent_from': ?percentFrom,
      'percent_to': ?percentTo,
    });
    await _writeState(id, state);
    await _flush(repo, id);
  }

  /// Schickt Wartendes eines Buches, immer nur ein Durchgang zur Zeit: Zwei zugleich
  /// schickten dieselbe Sitzung doppelt. Was währenddessen dazukommt, geht noch mit.
  Future<void> _flush(Repository repo, int id) =>
      _flushing[id] ??= _send(repo, id).whenComplete(() {
        _flushing.remove(id);
      });
  final _flushing = <int, Future<void>>{};

  /// Ohne Netz bleibt Wartendes liegen, ein vom Server abgelehntes Buch
  /// (keine Rechte mehr) wird verworfen.
  Future<void> _send(Repository repo, int id) async {
    final state = _states[id];
    if (state == null) return;
    try {
      // Bis auch nach dem Schreiben nichts Neues mehr wartet
      do {
        if (state.pending && state.progress != null) {
          final sent = state.progress;
          final answer = await repo.saveProgress(id, sent!);
          // Inzwischen weitergelesen? Dann zählt der neuere Stand.
          if (identical(state.progress, sent)) {
            state
              ..progress = answer
              ..pending = false;
          }
        } else if (state.sessions.isNotEmpty) {
          final s = state.sessions.first;
          await repo.addSessionRaw(id, s);
          state.sessions.remove(s);
        }
        if (!state.waiting) await _keepOrDrop(id, state);
      } while (state.waiting);
      return;
    } on ApiException catch (e) {
      final status = e.status ?? 0;
      // 401: Anmeldung gerade abgelaufen, 429: später noch einmal
      if (status >= 400 && status < 500 && status != 401 && status != 429) {
        state
          ..pending = false
          ..sessions.clear();
      }
    }
    await _keepOrDrop(id, state);
  }

  Future<void> _keepOrDrop(int id, _State state) async {
    // Inzwischen abgemeldet oder entfernt: nichts wieder anlegen
    if (!identical(_states[id], state)) return;
    if (!has(id) && !state.waiting) {
      await _dropState(id);
    } else {
      await _writeState(id, state);
    }
  }

  // ---- Abgleich beim Serverkontakt ----

  /// Nach jeder erfolgreichen Anmeldung: Warteschlange senden, Bücher ohne Rechte
  /// löschen, Zeitpunkt und Frist merken.
  Future<void> sync(Repository repo, User user) async {
    await _writeMeta(DateTime.now(), user.offlineMaxDays);
    for (final id in _states.keys.toList()) {
      await _flush(repo, id);
    }
    if (_books.isEmpty) return;
    final visible = await repo.visibleBooks(_books.keys);
    for (final id in _books.keys.toList()) {
      if (!visible.contains(id)) await remove(id);
    }
  }

  /// Zu lange ohne Serverkontakt? Die Frist kommt vom Server, 0 = nie.
  Future<bool> expired() async {
    final meta = await _readMeta();
    final days = meta['offline_max_days'] as int? ?? 0;
    final last = meta['last_contact'] as int?;
    if (days <= 0 || last == null) return false;
    return DateTime.now()
            .difference(DateTime.fromMillisecondsSinceEpoch(last))
            .inDays >=
        days;
  }

  Future<Json> _readMeta() async {
    final f = File('${_root.path}/$_metaFile');
    if (!await f.exists()) return {};
    try {
      return jsonDecode(await f.readAsString()) as Json;
    } on FormatException {
      return {};
    }
  }

  Future<void> _writeMeta(DateTime contact, int maxDays) async {
    await _root.create(recursive: true);
    await File('${_root.path}/$_metaFile').writeAsString(
      jsonEncode({
        'last_contact': contact.millisecondsSinceEpoch,
        'offline_max_days': maxDays,
      }),
    );
  }

  /// Schreibt nacheinander: Zwei Vorgänge zugleich kämen sich in der Zwischendatei in die Quere.
  Future<void> _writeState(int id, _State state) {
    _states[id] = state;
    final write = _writing.then((_) async {
      if (!identical(_states[id], state)) return;
      final dir = _dir(id);
      await dir.create(recursive: true);
      // Erst vollständig schreiben, dann ersetzen: ein Absturz hinterlässt nie halbes JSON
      final tmp = File('${dir.path}/state.json.tmp');
      await tmp.writeAsString(jsonEncode(state.toJson()));
      await tmp.rename('${dir.path}/state.json');
    });
    _writing = write.catchError((_) {});
    return write;
  }

  Future<void> _writing = Future.value();

  Future<void> _dropState(int id) async {
    _states.remove(id);
    await _writing;
    final dir = _dir(id);
    if (await dir.exists() && !has(id) && !_states.containsKey(id))
      await dir.delete(recursive: true);
  }
}

class _State {
  _State();

  _State.fromJson(Json j)
    : progress = j['progress'] == null
          ? null
          : Progress.fromJson(j['progress'] as Json),
      pending = j['pending'] as bool? ?? false,
      sessions = [for (final s in j['sessions'] as List? ?? []) s as Json];

  Progress? progress;
  bool pending = false;
  List<Json> sessions = [];

  /// Liegt noch etwas, das der Server nicht hat?
  bool get waiting => pending && progress != null || sessions.isNotEmpty;

  Json toJson() => {
    'progress': progress?.toJson(),
    'pending': pending,
    'sessions': sessions,
  };
}

/// Lesestand sichern: in der App über den Offline-Speicher (mit Warteschlange),
/// im Browser direkt beim Server.
Future<void> storeProgress(
  OfflineStore? store,
  Repository repo,
  int id,
  double percent,
  String? locator, {
  required int readAt,
}) {
  final progress = Progress(
    percent >= readAt ? ReadStatus.read : ReadStatus.reading,
    double.parse(percent.clamp(0, 100).toStringAsFixed(2)),
    locator,
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
  );
  return store != null
      ? store.saveProgress(repo, id, progress)
      : repo.saveProgress(id, progress);
}

/// Lese- oder Hörsitzung eintragen, wie [storeProgress]
Future<void> storeSession(
  OfflineStore? store,
  Repository repo,
  int id,
  DateTime start,
  Duration length,
  double percentFrom,
  double percentTo,
) => store != null
    ? store.addSession(
        repo,
        id,
        start,
        length,
        percentFrom: percentFrom,
        percentTo: percentTo,
      )
    : repo.addSession(
        id,
        start,
        length,
        percentFrom: percentFrom,
        percentTo: percentTo,
      );
