import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Zwischenspeicher für zuletzt gelesene Bücher, je Konto. Anders als „Offline speichern“
/// passiert das von selbst: Beim ersten Öffnen läuft die Datei mit, danach öffnet das Buch
/// sofort. Die Dateigröße gehört zum Namen: Nach „Neue Fassung hochladen“ wird neu geladen.
/// Ist die Grenze erreicht, fliegen die am längsten nicht geöffneten Bücher raus.
class BookCache {
  BookCache(this._root);

  final Directory _root;

  static Future<BookCache> open(String server, int userId) async {
    final base = await getApplicationCacheDirectory();
    final account = base64Url
        .encode(utf8.encode('$server#$userId'))
        .replaceAll('=', '');
    return BookCache(Directory('${base.path}/books/$account'));
  }

  File _file(int id, int position, String format, int size) =>
      File('${_root.path}/$id-$position-$size.$format');

  /// Datei aus dem Speicher; zählt als gerade gelesen.
  Future<File?> get(int id, int position, String format, int size) async {
    final f = _file(id, position, format, size);
    if (!await f.exists()) return null;
    await f.setLastModified(DateTime.now()).catchError((_) {});
    return f;
  }

  /// Reicht den Datenstrom durch und legt ihn dabei ab. Nur eine vollständige
  /// Datei wird übernommen; bricht der Abruf ab, bleibt nichts liegen.
  Stream<List<int>> keep(
    int id,
    int position,
    String format,
    int size,
    Stream<List<int>> data,
    int? length, {
    required int limitBytes,
  }) async* {
    // Größer als der ganze Speicher: gar nicht erst ablegen
    if (length != null && length > limitBytes) {
      yield* data;
      return;
    }
    final target = _file(id, position, format, size);
    final part = File('${target.path}.part');
    await _root.create(recursive: true);
    final sink = part.openWrite();
    var received = 0;
    var complete = false;
    try {
      await for (final chunk in data) {
        sink.add(chunk);
        received += chunk.length;
        yield chunk;
      }
      complete = length == null || received == length;
    } finally {
      await sink.close();
      if (complete) {
        await part.rename(target.path);
        unawaited(trim(limitBytes).catchError((_) {}));
      } else {
        await part.delete().catchError((_) => part);
      }
    }
  }

  File _page(int id, int number, int size) =>
      File('${_root.path}/$id-p$number-$size.page');

  /// Einzelne Comic-Seite aus dem Speicher; zählt als gerade gelesen.
  Future<List<int>?> page(int id, int number, int size) async {
    final f = _page(id, number, size);
    if (!await f.exists()) return null;
    await f.setLastModified(DateTime.now()).catchError((_) {});
    return f.readAsBytes();
  }

  Future<void> keepPage(
    int id,
    int number,
    int size,
    List<int> bytes, {
    required int limitBytes,
  }) async {
    final target = _page(id, number, size);
    final part = File('${target.path}.part');
    await _root.create(recursive: true);
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(target.path);
    unawaited(trim(limitBytes).catchError((_) {}));
  }

  Future<List<File>> _files() async {
    if (!await _root.exists()) return [];
    return [
      await for (final e in _root.list())
        if (e is File && !e.path.endsWith('.part')) e,
    ];
  }

  Future<int> sizeInBytes() async {
    var total = 0;
    for (final f in await _files()) {
      total += await f.length();
    }
    return total;
  }

  /// Älteste Bücher löschen, bis alles unter die Grenze passt.
  Future<void> trim(int limitBytes) async {
    final files = [for (final f in await _files()) (f, f.statSync())]
      ..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var total = 0;
    for (final (f, stat) in files) {
      total += stat.size;
      if (total > limitBytes) await f.delete().catchError((_) => f);
    }
  }

  Future<void> clear() async {
    if (await _root.exists()) await _root.delete(recursive: true);
  }
}
