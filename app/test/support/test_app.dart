import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:cartarium/core/scope.dart';
import 'package:cartarium/core/session.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ein „Server“ für Oberflächentests: [answer] liefert je Anfrage den JSON-Körper,
/// `null` heißt 404. Anmeldung und Benutzereinstellungen beantwortet er selbst; was die
/// App an Einstellungen speichert, steht in [preferences].
class TestServer {
  TestServer._(this._http, this._answer);

  final HttpServer _http;
  final FutureOr<Object?> Function(HttpRequest request) _answer;
  final preferences = <String, Object?>{};

  static Future<TestServer> start(
    FutureOr<Object?> Function(HttpRequest request) answer,
  ) async {
    final server = TestServer._(await HttpServer.bind('127.0.0.1', 0), answer);
    server._http.listen(server._serve);
    return server;
  }

  Future<void> _serve(HttpRequest r) async {
    final body = switch (r.uri.path) {
      '/api/v1/system' => {
        'name': 'Cartarium Server',
        'version': '1.6.6',
        'setup_required': false,
        'oidc_enabled': false,
      },
      '/api/v1/me/preferences' => await _preferences(r),
      _ => await _answer(r),
    };
    r.response
      ..statusCode = body == null ? 404 : 200
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body ?? {'code': 'not_found'}));
    await r.response.close();
  }

  Future<Json> _preferences(HttpRequest r) async {
    if (r.method == 'PATCH') {
      preferences.addAll(jsonDecode(await utf8.decoder.bind(r).join()) as Json);
    }
    return preferences;
  }

  /// Die App um [home], an diesem Server angemeldet
  Future<Widget> app(Widget home) async {
    final session = await Session.load();
    await session.connect('http://127.0.0.1:${_http.port}');
    final settings = await AppSettings.load();
    await settings.connect(Repository(session.api));
    return appAround(home, session: session, settings: settings);
  }

  Future<void> close() => _http.close(force: true);
}

/// Die App um [home]. Ohne [session] und [settings] ganz ohne Server: für Bausteine,
/// die nichts laden.
Future<Widget> appAround(
  Widget home, {
  Session? session,
  AppSettings? settings,
  Skin skin = Skin.light,
}) async => AppScope(
  session: session ?? await Session.load(),
  settings: settings ?? await AppSettings.load(),
  child: MaterialApp(
    locale: const Locale('de'),
    theme: skin.toTheme(),
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    home: home,
  ),
);

/// Echte Netzzugriffe auf den [TestServer], leere Geräte-Einstellungen, festes Fenster
void useTestServer(WidgetTester t, {Size size = const Size(980, 1400)}) {
  HttpOverrides.global = null;
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Wartet echte Zeit ab (Netz) und zeichnet neu
Future<void> settle(WidgetTester t, {int steps = 6}) async {
  for (var i = 0; i < steps; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await t.pump();
  }
}

/// Buchseite, wie der Server sie liefert; [more] ersetzt oder ergänzt Angaben
Json bookJson(int id, String kind, String title, [Json more = const {}]) => {
  'id': id,
  'library_id': 1,
  'kind': kind,
  'title': title,
  'series': <Object>[],
  'tags': <String>[],
  'authors': <String>[],
  'narrators': <String>[],
  'has_cover': false,
  'page_count': 32,
  'added_at': 0,
  'updated_at': 0,
  'files': <Object>[],
  ...more,
};
