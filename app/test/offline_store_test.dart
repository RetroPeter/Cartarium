import 'dart:io';

import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:cartarium/offline/offline_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

/// Server zum Mitschreiben: ohne Netz wirft er wie die echte API
class _Server extends Repository {
  _Server() : super(Api('http://test'));

  bool online = true;
  Duration delay = Duration.zero;
  ApiException? refuses;
  Set<int> visible = {1};
  final progress = <int, Progress>{};
  final sessions = <Json>[];

  void _check() {
    if (!online) throw ApiException('network');
    if (refuses case final e?) throw e;
  }

  @override
  Future<void> downloadFile(
    int id,
    int position,
    String savePath, {
    void Function(int received, int total)? onProgress,
  }) async {
    _check();
    await File(savePath).writeAsString('Inhalt $id/$position');
  }

  @override
  Future<List<int>> cover(int id, {bool full = false}) async => [1, 2, 3];

  @override
  Future<Progress> saveProgress(int id, Progress p) async {
    _check();
    await Future<void>.delayed(delay);
    return progress[id] = p;
  }

  @override
  Future<void> addSessionRaw(int id, Json session) async {
    _check();
    await Future<void>.delayed(delay);
    sessions.add(session);
  }

  @override
  Future<Set<int>> visibleBooks(Iterable<int> ids) async {
    _check();
    return ids.where(visible.contains).toSet();
  }
}

BookDetail _book(int id, {String format = 'epub'}) => BookDetail.fromJson({
  'id': id,
  'library_id': 1,
  'kind': 'ebook',
  'title': 'Buch $id',
  'series': [],
  'tags': [],
  'has_cover': true,
  'added_at': 0,
  'updated_at': 0,
  'authors': ['Autorin'],
  'narrators': [],
  'files': [
    {'position': 0, 'format': format, 'size': 10, 'duration_ms': null},
  ],
  'progress': {
    'status': 'reading',
    'percent': 10.0,
    'locator': 'server',
    'updated_at': 100,
  },
});

User _user(int days) => User.fromJson({
  'id': 7,
  'username': 'peter',
  'display_name': 'Peter',
  'is_admin': true,
  'can_upload': true,
  'can_edit': true,
  'library_ids': [],
  'offline_max_days': days,
});

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('offline');
    PathProviderPlatform.instance = _Paths(tmp.path);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test(
    'ein inzwischen umgewandelter Comic öffnet weiter aus der geladenen Datei',
    () async {
      final store = (await OfflineStore.open('http://nas', 7))!;
      await store.save(_Server(), _book(1, format: 'cbr'));
      // Der Server hat aus dem CBR inzwischen eine CBZ gemacht
      final now = _book(1, format: 'cbz').files.first;
      final file = store.file(1, now)!;
      expect(file.path, endsWith('0.cbr'));
      expect(file.readAsStringSync(), 'Inhalt 1/0');
      expect(store.file(2, now), isNull);
    },
  );

  test('speichert, liest offline weiter und gleicht beim Kontakt ab', () async {
    final server = _Server();
    var store = (await OfflineStore.open('http://nas', 7))!;
    await store.save(server, _book(1));
    await store.save(server, _book(2));
    expect(
      store.file(1, _book(1).files.first)!.readAsStringSync(),
      'Inhalt 1/0',
    );
    expect(store.cover(1), isNotNull);

    // Offline weitergelesen: Stand bleibt lokal und überlebt einen Neustart
    server.online = false;
    await storeProgress(store, server, 1, 42, 'lokal', readAt: 99);
    await store.addSession(
      server,
      1,
      DateTime(2026),
      const Duration(minutes: 5),
    );
    store = (await OfflineStore.open('http://nas', 7))!;
    expect(store.books.map((b) => b.id), [1, 2]);
    expect(store.progressOf(_book(1))!.locator, 'lokal');
    expect(server.progress, isEmpty);

    // Wieder online: Warteschlange geht raus, Buch 2 ist nicht mehr sichtbar und verschwindet
    server.online = true;
    await store.sync(server, _user(0));
    expect(server.progress[1]!.percent, 42);
    expect(server.sessions, hasLength(1));
    expect(store.books.map((b) => b.id), [1]);
    expect(
      Directory(
        '${tmp.path}/offline',
      ).listSync(recursive: true).where((e) => e.path.contains('/2/')),
      isEmpty,
    );
  });

  File stateOf(int id) => tmp
      .listSync(recursive: true)
      .whereType<File>()
      .firstWhere((f) => f.path.endsWith('/$id/state.json'));

  test('unlesbarer Lesestand kostet nicht das Buch', () async {
    final server = _Server()..online = true;
    for (final broken in ['{halb', '[]', '{"sessions": 5}', '']) {
      var store = (await OfflineStore.open('http://nas', 7))!;
      await store.save(server, _book(1));
      await storeProgress(store, server, 1, 42, 'lokal', readAt: 99);
      stateOf(1).writeAsStringSync(broken);
      store = (await OfflineStore.open('http://nas', 7))!;
      expect(store.has(1), isTrue, reason: broken);
      expect(
        store.file(1, _book(1).files.first)!.existsSync(),
        isTrue,
        reason: broken,
      );
      expect(store.progressOf(_book(1))!.locator, 'server');
      // Danach wird wieder normal gespeichert
      await storeProgress(store, server, 1, 50, 'neu', readAt: 99);
      store = (await OfflineStore.open('http://nas', 7))!;
      expect(store.progressOf(_book(1))!.locator, 'neu');
      await store.removeAll();
    }
  });

  test('unlesbare Buchdaten: Buch weg, wartender Lesestand bleibt', () async {
    final server = _Server();
    var store = (await OfflineStore.open('http://nas', 7))!;
    await store.save(server, _book(1));
    server.online = false;
    await storeProgress(store, server, 1, 42, 'lokal', readAt: 99);
    File(
      '${stateOf(1).parent.path}/book.json',
    ).writeAsStringSync('{"id": "kaputt"}');
    store = (await OfflineStore.open('http://nas', 7))!;
    expect(store.has(1), isFalse);
    server.online = true;
    await store.sync(server, _user(0));
    expect(server.progress[1]!.locator, 'lokal');
  });

  test('nur eine echte Ablehnung verwirft den wartenden Stand', () async {
    for (final (error, kept) in [
      (ApiException('unauthorized', 401), true), // Anmeldung gerade abgelaufen
      (ApiException('too_many_attempts', 429), true),
      (ApiException('http_502', 502), true),
      (ApiException('book_not_found', 404), false),
    ]) {
      final server = _Server();
      final store = (await OfflineStore.open('http://nas', 7))!;
      await store.save(server, _book(1));
      server.refuses = error;
      await storeProgress(store, server, 1, 42, 'lokal', readAt: 99);
      server.refuses = null;
      await store.sync(server, _user(0));
      expect(server.progress.containsKey(1), kept, reason: '$error');
      await store.removeAll();
    }
  });

  test('Schließen des Lesers: Stand und Sitzung zugleich', () async {
    final server = _Server()..delay = const Duration(milliseconds: 5);
    var store = (await OfflineStore.open('http://nas', 7))!;
    await store.save(server, _book(1));
    for (var i = 1; i <= 30; i++) {
      await Future.wait([
        storeProgress(store, server, 1, i.toDouble(), 'p$i', readAt: 99),
        store.addSession(server, 1, DateTime(2026, 1, i), Duration(minutes: i)),
      ]);
    }
    // Jede Sitzung genau einmal, und der letzte Stand gewinnt
    expect(server.sessions, hasLength(30));
    expect(server.progress[1]!.locator, 'p30');
    store = (await OfflineStore.open('http://nas', 7))!;
    expect(store.progressOf(_book(1))!.locator, 'p30');
  });

  test(
    'neuerer Stand geht nicht unter, während der alte unterwegs ist',
    () async {
      final server = _Server()..delay = const Duration(milliseconds: 60);
      final store = (await OfflineStore.open('http://nas', 7))!;
      await store.save(server, _book(1));
      final first = storeProgress(store, server, 1, 10, 'alt', readAt: 99);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final second = storeProgress(store, server, 1, 20, 'neu', readAt: 99);
      await Future.wait([first, second]);
      expect(store.progressOf(_book(1))!.locator, 'neu');
      expect(server.progress[1]!.locator, 'neu');
    },
  );

  test('Abmelden während des Sendens lässt nichts zurück', () async {
    final server = _Server()..delay = const Duration(milliseconds: 60);
    final store = (await OfflineStore.open('http://nas', 7))!;
    await store.save(server, _book(1));
    final sending = storeProgress(store, server, 1, 10, 'x', readAt: 99);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await store.removeAll();
    await sending;
    expect((await OfflineStore.open('http://nas', 7))!.isEmpty, isTrue);
    expect(tmp.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('Frist ohne Serverkontakt und Abmelden löschen alles', () async {
    final server = _Server();
    final store = (await OfflineStore.open('http://nas', 7))!;
    await store.save(server, _book(1));
    await store.sync(server, _user(0));
    expect(await store.expired(), isFalse);
    // Frist 1 Tag, letzter Kontakt vor 2 Tagen
    await store.sync(server, _user(1));
    final account = Directory('${tmp.path}/offline').listSync().single.path;
    final meta = File('$account/meta.json');
    meta.writeAsStringSync(
      '{"last_contact": ${DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch}, "offline_max_days": 1}',
    );
    expect(await store.expired(), isTrue);
    await store.removeAll();
    expect(Directory('${tmp.path}/offline').listSync(), isEmpty);
  });

  test('abgebrochener Download hinterlässt nichts', () async {
    final server = _Server()..online = false;
    final store = (await OfflineStore.open('http://nas', 7))!;
    await expectLater(
      store.save(server, _book(1)),
      throwsA(isA<ApiException>()),
    );
    expect(store.has(1), isFalse);
    expect(store.downloads, isEmpty);
  });
}
