import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/repository.dart';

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
    final docs = await getApplicationDocumentsDirectory();
    final account = base64Url
        .encode(utf8.encode('$server#$userId'))
        .replaceAll('=', '');
    final store = OfflineStore._(
      Directory('${docs.path}/offline/$account'),
      userId,
    );
    await store._load();
    return store;
  }

  List<BookDetail> get books => _books.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  bool has(int id) => _books.containsKey(id);
  bool get isEmpty => _books.isEmpty;

  Directory _dir(int id) => Directory('${_root.path}/$id');
  File? file(int id, BookFile f) {
    if (!has(id)) return null;
    return File('${_dir(id).path}/${f.position}.${f.format}');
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
      final book = File('${e.path}/book.json');
      final state = File('${e.path}/state.json');
      try {
        if (await state.exists())
          _states[id] = _State.fromJson(
            jsonDecode(await state.readAsString()) as Json,
          );
        if (await book.exists()) {
          _books[id] = BookDetail.fromJson(
            jsonDecode(await book.readAsString()) as Json,
          );
          continue;
        }
      } on FormatException {
        // Beschädigt: wie nicht vorhanden behandeln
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
    final dir = _dir(id);
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        if (!e.path.endsWith('/state.json')) await e.delete(recursive: true);
      }
    }
    if (!(_states[id]?.pending ?? false)) await _dropState(id);
    notifyListeners();
  }

  /// Abmelden, Konto gelöscht oder Frist abgelaufen: alles weg, auch die Warteschlange.
  Future<void> removeAll() async {
    _books.clear();
    _states.clear();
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

  /// Schickt Wartendes eines Buches. Ohne Netz bleibt es liegen, ein vom Server
  /// abgelehntes Buch (keine Rechte mehr) wird verworfen.
  Future<void> _flush(Repository repo, int id) async {
    final state = _states[id];
    if (state == null) return;
    try {
      if (state.pending && state.progress != null) {
        state.progress = await repo.saveProgress(id, state.progress!);
        state.pending = false;
      }
      while (state.sessions.isNotEmpty) {
        final s = state.sessions.first;
        await repo.addSessionRaw(id, s);
        state.sessions.removeAt(0);
      }
    } on ApiException catch (e) {
      if (e.code == 'network' || e.status == null || e.status! >= 500) {
        await _writeState(id, state);
        return;
      }
      state
        ..pending = false
        ..sessions.clear();
    }
    if (!has(id) && !state.pending && state.sessions.isEmpty) {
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

  Future<void> _writeState(int id, _State state) async {
    _states[id] = state;
    final dir = _dir(id);
    await dir.create(recursive: true);
    // Erst vollständig schreiben, dann ersetzen: ein Absturz hinterlässt nie halbes JSON
    final tmp = File('${dir.path}/state.json.tmp');
    await tmp.writeAsString(jsonEncode(state.toJson()));
    await tmp.rename('${dir.path}/state.json');
  }

  Future<void> _dropState(int id) async {
    _states.remove(id);
    final dir = _dir(id);
    if (await dir.exists() && !has(id)) await dir.delete(recursive: true);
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
