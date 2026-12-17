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
  Set<int> visible = {1};
  final progress = <int, Progress>{};
  final sessions = <Json>[];

  void _check() {
    if (!online) throw ApiException('network');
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
  Future<List<int>> cover(int id) async => [1, 2, 3];

  @override
  Future<Progress> saveProgress(int id, Progress p) async {
    _check();
    return progress[id] = p;
  }

  @override
  Future<void> addSessionRaw(int id, Json session) async {
    _check();
    sessions.add(session);
  }

  @override
  Future<Set<int>> visibleBooks(Iterable<int> ids) async {
    _check();
    return ids.where(visible.contains).toSet();
  }
}

BookDetail _book(int id) => BookDetail.fromJson({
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
    {'position': 0, 'format': 'epub', 'size': 10, 'duration_ms': null},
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
