import 'dart:convert';
import 'dart:io';

import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/app_info.dart';
import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:cartarium/core/scope.dart';
import 'package:cartarium/core/session.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:cartarium/offline/offline_page.dart';
import 'package:cartarium/offline/offline_store.dart';
import 'package:cartarium/pages/library_picker.dart';
import 'package:cartarium/pages/login_page.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
  @override
  Future<String?> getApplicationCachePath() async => dir;
  @override
  Future<String?> getTemporaryPath() async => dir;
}

typedef _Reply = (int status, ContentType type, String body);

_Reply _json(Object body, [int status = 200]) =>
    (status, ContentType.json, jsonEncode(body));

const _user = {
  'id': 1,
  'username': 'peter',
  'display_name': 'Peter',
  'is_admin': true,
  'can_upload': true,
  'can_edit': true,
  'library_ids': <int>[],
};

const _progress = {
  'status': 'reading',
  'percent': 42.0,
  'locator': 'lokal',
  'updated_at': 100,
};

const _book = {
  'id': 5,
  'library_id': 1,
  'kind': 'ebook',
  'title': 'Effi Briest',
  'series': <Object>[],
  'tags': <Object>[],
  'has_cover': false,
  'added_at': 0,
  'updated_at': 0,
  'authors': ['Theodor Fontane'],
  'narrators': <Object>[],
  'files': [
    {'position': 0, 'format': 'epub', 'size': 10, 'duration_ms': null},
  ],
  'progress': _progress,
};

final _cartarium = _json({
  'name': 'Cartarium Server',
  'version': '1.0.12',
  'setup_required': false,
  'oidc_enabled': false,
});

/// Alles, was unter der Adresse antworten kann, aber kein Cartarium Server ist
final _foreign = <String, _Reply>{
  'fremder eigener Server': _json({
    'name': 'Codex Culinarium',
    'version': '1.0.10',
    'setup_required': false,
    'oidc_enabled': false,
  }),
  'ohne Kennung': _json({
    'version': '1.0.0',
    'setup_required': false,
    'oidc_enabled': false,
  }),
  'JSON-Liste': _json([1, 2]),
  'HTML-Seite': (200, ContentType.html, '<html><body>Router</body></html>'),
  'HTML als JSON ausgegeben': (200, ContentType.json, '<html></html>'),
  'leere Antwort': (200, ContentType.text, ''),
  '404 als HTML': (404, ContentType.html, '<h1>404</h1>'),
  '404 als JSON': _json({'code': 'not_found'}, 404),
  'fremde Anmeldung': _json({'code': 'unauthorized'}, 401),
};

/// Echter kleiner Webserver, schreibt jede Anfrage samt Inhalt und Token mit
class _Server {
  _Server._(this._http);
  final HttpServer _http;

  /// Zusätzliche Antworten je Pfad
  final extra = <String, _Reply>{};
  _Reply system = _cartarium;
  String? redirect;
  bool rejectRefresh = false;
  final requests = <String>[];

  String get url => 'http://127.0.0.1:${_http.port}';
  int get port => _http.port;
  Iterable<String> get withCredentials =>
      requests.where((r) => r != 'GET /api/v1/system null ');

  static Future<_Server> start({int port = 0}) async {
    final s = _Server._(await HttpServer.bind('127.0.0.1', port));
    s._http.listen(s._answer);
    return s;
  }

  Future<void> _answer(HttpRequest r) async {
    final body = await utf8.decodeStream(r);
    final auth = r.headers.value('authorization');
    requests.add('${r.method} ${r.uri.path} $auth $body');
    if (redirect case final to?) {
      r.response
        ..statusCode = 302
        ..headers.set('location', to);
      return r.response.close();
    }
    final (status, type, text) = switch (r.uri.path) {
      '/api/v1/system' => system,
      final p when extra.containsKey(p) => extra[p]!,
      '/api/v1/auth/login' => _json({
        'access_token': 'a',
        'refresh_token': 'r',
      }),
      '/api/v1/books/5/progress' => _json(_progress),
      '/api/v1/me' when auth == 'Bearer a' => _json(_user),
      '/api/v1/auth/refresh' when !rejectRefresh => _json({
        'access_token': 'a',
        'refresh_token': 'r2',
      }),
      _ => _json({'code': 'unauthorized'}, 401),
    };
    r.response
      ..statusCode = status
      ..headers.contentType = type
      ..write(text);
    await r.response.close();
  }

  Future<void> stop() => _http.close(force: true);
}

Future<void> _until(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 5)) fail('Zeit abgelaufen');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Matcher _fails(String code) =>
    throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

void main() {
  late _Server server;
  late Directory dir;
  const secure = FlutterSecureStorage();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    PackageInfo.setMockInitialValues(
      appName: 'Cartarium',
      packageName: 'test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await loadAppInfo();
  });
  setUp(() async {
    // Die Tests sprechen mit einem echten Webserver
    HttpOverrides.global = null;
    dir = await Directory.systemTemp.createTemp('identity');
    PathProviderPlatform.instance = _Paths(dir.path);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = await _Server.start();
  });
  tearDown(() async {
    await server.stop();
    await dir.delete(recursive: true);
  });

  /// Gespeicherte Anmeldung wie nach einem früheren Besuch
  void saved({String access = 'a'}) {
    SharedPreferences.setMockInitialValues({
      'server_url': server.url,
      'last_user': jsonEncode(_user),
    });
    FlutterSecureStorage.setMockInitialValues({
      'access_token': access,
      'refresh_token': 'r',
    });
  }

  /// Offline gespeichertes Buch dieser Anmeldung mit noch nicht gesendetem Lesestand
  Future<OfflineStore> offlineBook() async {
    final account = base64Url
        .encode(utf8.encode('${server.url}#1'))
        .replaceAll('=', '');
    final book = await Directory(
      '${dir.path}/offline/$account/5',
    ).create(recursive: true);
    await File('${book.path}/book.json').writeAsString(jsonEncode(_book));
    await File('${book.path}/state.json').writeAsString(
      jsonEncode({'progress': _progress, 'pending': true, 'sessions': []}),
    );
    return (await OfflineStore.open(server.url, 1))!;
  }

  test('richtiger Server: verbinden, speichern, anmelden', () async {
    final s = await Session.load();
    await s.connect('127.0.0.1:${server.port}');
    expect(s.serverUrl, server.url);
    expect(server.withCredentials, isEmpty);
    await s.login('peter', 'geheim');
    expect(s.signedIn, isTrue);
  });

  test(
    'http zu einer öffentlichen Adresse und leere Eingabe: abgelehnt',
    () async {
      final s = await Session.load();
      for (final (input, code) in [
        ('http://example.org', 'http_not_local'),
        ('http://8.8.8.8:6060', 'http_not_local'),
        ('ftp://nas', 'http_not_local'),
        ('', 'invalid_server_url'),
      ]) {
        await expectLater(s.connect(input), _fails(code), reason: input);
      }
      expect(s.serverUrl, isNull);
    },
  );

  for (final MapEntry(key: name, value: reply) in _foreign.entries) {
    test('$name: abgelehnt, nichts gespeichert, nichts gesendet', () async {
      server.system = reply;
      final s = await Session.load();
      await expectLater(s.connect(server.url), _fails('wrong_server'));
      expect(s.serverUrl, isNull);
      expect(s.system, isNull);
      await expectLater(s.login('peter', 'geheim'), _fails('wrong_server'));
      expect(server.withCredentials, isEmpty);
    });
  }

  test('Weiterleitung zu einem echten Server zählt nicht', () async {
    final other = await _Server.start();
    addTearDown(other.stop);
    server.redirect = '${other.url}/api/v1/system';
    final s = await Session.load();
    await expectLater(s.connect(server.url), _fails('wrong_server'));
    expect(other.requests, isEmpty);
  });

  test('leerer Port: keine Verbindung', () async {
    final url = server.url;
    await server.stop();
    final s = await Session.load();
    await expectLater(s.connect(url), _fails('network'));
    expect(s.serverUrl, isNull);
  });

  test('Serverfehler und Heimnetz-Sperre behalten ihre Meldung', () async {
    final s = await Session.load();
    server.system = (502, ContentType.html, '<h1>Bad Gateway</h1>');
    await expectLater(s.connect(server.url), _fails('http_502'));
    server.system = _json({'code': 'network_not_allowed'}, 403);
    await expectLater(s.connect(server.url), _fails('network_not_allowed'));
    expect(s.serverUrl, isNull);
  });

  test('falsche gespeicherte Adresse: nichts gesendet, nichts verloren, '
      'danach geht es ohne Passwort weiter', () async {
    saved();
    await offlineBook();
    server.system = _foreign['fremder eigener Server']!;
    final s = await Session.load();
    expect(s.offlineMode, isTrue);
    expect(s.offlineReason!.code, 'wrong_server');
    await expectLater(s.reconnect(), _fails('wrong_server'));
    // Offline weiterlesen: der Stand wartet, statt beim fremden Server zu landen
    await storeProgress(s.offline, Repository(s.api), 5, 50, 'x', readAt: 200);

    expect(server.withCredentials, isEmpty);
    expect(await secure.read(key: 'refresh_token'), 'r');
    expect(s.serverUrl, server.url);
    final store = (await OfflineStore.open(server.url, 1))!;
    expect(store.books, hasLength(1));
    expect(store.progressOf(store.books.first)!.percent, 50);

    // Der richtige Server ist wieder da
    server.system = _cartarium;
    s.editServer();
    await s.connect(server.url);
    expect(s.signedIn, isTrue);
    // … und bekommt den wartenden Lesestand
    await _until(
      () => server.requests.any(
        (r) => r.startsWith('PUT /api/v1/books/5/progress') && r.contains('50'),
      ),
    );
    await _until(() => server.requests.last.startsWith('POST'));
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });

  test('andere Adresse bekommt die gespeicherte Anmeldung nicht', () async {
    saved();
    server.system = _foreign['HTML-Seite']!;
    final s = await Session.load();
    final other = await _Server.start();
    addTearDown(other.stop);
    await s.connect(other.url);
    expect(s.signedIn, isFalse);
    expect(other.withCredentials, isEmpty);
    expect(await secure.read(key: 'refresh_token'), isNull);
  });

  _Reply withId(String id) =>
      _json({...jsonDecode(_cartarium.$3) as Json, 'id': id});

  test(
    'derselbe Server unter neuer Adresse: Offline-Bücher ziehen um',
    () async {
      saved();
      await offlineBook();
      server.system = withId('S1');
      // Einmal verbunden, damit die App die Nummer des Servers kennt
      expect((await Session.load()).signedIn, isTrue);
      final other = await _Server.start();
      addTearDown(other.stop);
      server.system = _foreign['HTML-Seite']!;
      final s = await Session.load();
      expect(s.offlineMode, isTrue);
      s.editServer();
      other.system = withId('S1');
      await s.connect(other.url);
      // Die Anmeldung zieht nicht mit um
      expect(s.signedIn, isFalse);
      expect(other.withCredentials, isEmpty);
      await s.login('peter', 'geheim');
      expect(s.offline!.books, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    },
  );

  test('anderer Server: Offline-Bücher bleiben beim alten', () async {
    saved();
    await offlineBook();
    server.system = withId('S1');
    expect((await Session.load()).signedIn, isTrue);
    final other = await _Server.start()
      ..system = withId('S2');
    addTearDown(other.stop);
    server.system = _foreign['HTML-Seite']!;
    final s = await Session.load();
    s.editServer();
    await s.connect(other.url);
    await s.login('peter', 'geheim');
    expect(s.offline!.isEmpty, isTrue);
    expect((await OfflineStore.open(server.url, 1))!.books, hasLength(1));
  });

  test('beschädigte Daten verhindern den Start nicht', () async {
    for (final user in ['{halb', '[]', '{"id": "x"}']) {
      saved();
      SharedPreferences.setMockInitialValues({
        'server_url': server.url,
        'last_user': user,
      });
      server.system = _foreign['HTML-Seite']!;
      final s = await Session.load();
      expect(s.signedIn || s.offlineMode, isFalse, reason: user);
      expect(await secure.read(key: 'refresh_token'), 'r');
      server.system = _cartarium;
      expect((await Session.load()).signedIn, isTrue, reason: user);
    }
    // Eine Datei, wo der Ordner mit den Büchern liegen müsste
    saved();
    final offline = Directory('${dir.path}/offline');
    if (await offline.exists()) await offline.delete(recursive: true);
    await File(offline.path).writeAsString('x');
    server.system = _foreign['HTML-Seite']!;
    expect((await Session.load()).offlineMode, isFalse);
  });

  test('neue Tokens sind gespeichert, bevor sie benutzt werden', () async {
    final order = <String>[];
    final api = Api(
      server.url,
      onTokens: (t) async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        order.add('gespeichert, ${server.requests.last.split(' ')[1]}');
      },
    )..useTokens(const Tokens('alt', 'r'));
    await api.get<Object?>('/me');
    expect(order, ['gespeichert, /api/v1/auth/refresh']);
  });

  test('Server wechselt im Betrieb: kein Token zur Erneuerung', () async {
    saved(access: 'alt');
    final api = Api(server.url)..useTokens(const Tokens('alt', 'r'));
    await api.identify();
    server.system = _foreign['fremder eigener Server']!;
    await expectLater(api.get<Object?>('/me'), _fails('unauthorized'));
    expect(server.requests.where((r) => r.contains('/refresh')), isEmpty);
    expect(api.signedIn, isTrue);
  });

  test('nach einem Abbruch wird neu geprüft', () async {
    final api = Api(server.url)..useTokens(const Tokens('a', 'r'));
    await api.get<Object?>('/me');
    final port = server.port;
    await server.stop();
    await expectLater(api.get<Object?>('/me'), _fails('network'));
    server = await _Server.start(port: port);
    server.system = _foreign['404 als HTML']!;
    await expectLater(api.get<Object?>('/me'), _fails('wrong_server'));
    expect(server.withCredentials, isEmpty);
  });

  test('lehnt der richtige Server die Anmeldung ab, ist sie weg', () async {
    saved(access: 'alt');
    server.rejectRefresh = true;
    final s = await Session.load();
    expect(s.signedIn, isFalse);
    expect(await secure.read(key: 'refresh_token'), isNull);
  });

  test('schweigt https, kommt nach 4 Sekunden http dran', () async {
    // Nimmt jede Verbindung an, antwortet aber nur auf http
    final socket = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(socket.close);
    final clients = <Socket>[];
    socket.listen((c) {
      clients.add(c);
      c.listen((data) {
        if (data.first == 0x16) return; // TLS
        final body = _cartarium.$3;
        c.write(
          'HTTP/1.1 200 OK\r\ncontent-type: application/json\r\n'
          'content-length: ${body.length}\r\n\r\n$body',
        );
      }, onError: (_) {});
    });
    final s = await Session.load();
    final watch = Stopwatch()..start();
    await s.connect('127.0.0.1:${socket.port}');
    expect(s.serverUrl, 'http://127.0.0.1:${socket.port}');
    expect(watch.elapsed.inSeconds, inInclusiveRange(4, 6));
    for (final c in clients) {
      c.destroy();
    }
  });

  test('abgelehnte Anmeldung löscht einmal und ohne Fehler', () async {
    for (var i = 0; i < 20; i++) {
      saved(access: 'alt');
      await offlineBook();
      server.rejectRefresh = true;
      final s = await Session.load();
      expect(s.signedIn, isFalse);
      expect((await OfflineStore.open(server.url, 1))!.isEmpty, isTrue);
    }
  });

  test('von der Adresse zurück zu den Offline-Büchern', () async {
    saved();
    await offlineBook();
    final url = server.url;
    await server.stop();
    final s = await Session.load();
    expect(s.offlineMode, isTrue);
    s.editServer();
    await expectLater(s.connect('http://127.0.0.1:1'), _fails('network'));
    expect(s.canGoOffline, isTrue);
    await s.showOffline();
    expect(s.offlineMode, isTrue);
    expect(s.offline!.books, hasLength(1));
    expect(s.api.baseUrl, startsWith(url));
    expect(s.api.signedIn, isTrue);
  });

  Future<void> pump(WidgetTester t, Session s, Widget page) async {
    final settings = await AppSettings.load();
    await t.pumpWidget(
      ListenableBuilder(
        listenable: s,
        builder: (_, _) => AppScope(
          session: s,
          settings: settings,
          child: MaterialApp(
            locale: const Locale('de'),
            theme: Skin.light.toTheme(),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            home: s.offlineMode ? const OfflinePage(standalone: true) : page,
          ),
        ),
      ),
    );
  }

  testWidgets('Anmeldeseite: Meldung statt Feldern für Name und Passwort', (
    t,
  ) async {
    await t.runAsync(() async {
      server.system = _foreign['fremder eigener Server']!;
      final s = await Session.load();
      await pump(t, s, const LoginPage());
      await t.enterText(find.byType(TextField), server.url);
      await t.tap(find.byType(FilledButton));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await t.pump();
      expect(find.text('Dies ist kein Cartarium Server.'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      server.system = _cartarium;
      await t.tap(find.byType(FilledButton));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await t.pump();
      expect(find.byType(TextField), findsNWidgets(2));
    });
  });

  testWidgets('Ordnerauswahl passt auf ein kleines Handy mit Tastatur', (
    t,
  ) async {
    t.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      server.extra['/api/v1/libraries/browse'] = _json({
        'root': '',
        'path': '',
        'multiple_roots': true,
        'folders': [
          for (final n in ['audiobooks', 'audiodramas', 'books'])
            {'name': n, 'path': '/$n', 'has_children': true},
        ],
      });
      saved();
      final s = await Session.load();
      await pump(
        t,
        s,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => pickLibraryFolders(context),
            child: const Text('los'),
          ),
        ),
      );
      await t.tap(find.text('los'));
      await t.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byType(Checkbox).first);
      await t.pump();
      await t.tap(find.byType(Checkbox).first);
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(SegmentedButton<AudioUnit>), findsWidgets);
      // Name bearbeiten: die Tastatur geht auf
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('Offline-Seite: nennt den Grund und führt zur Adresse', (
    t,
  ) async {
    await t.runAsync(() async {
      saved();
      await offlineBook();
      server.system = _foreign['404 als HTML']!;
      final s = await Session.load();
      await pump(t, s, const LoginPage());
      expect(find.text('Dies ist kein Cartarium Server.'), findsOneWidget);
      expect(find.text('Effi Briest'), findsOneWidget);

      await t.tap(find.text('Server wechseln'));
      await t.pump();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await t.pump();
      expect(find.byType(OfflinePage), findsNothing);
      expect(find.widgetWithText(TextField, server.url), findsOneWidget);
      expect(find.text('Dies ist kein Cartarium Server.'), findsOneWidget);
    });
  });
}
