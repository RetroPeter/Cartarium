import 'dart:convert';
import 'dart:io';

import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/scope.dart';
import 'package:cartarium/core/session.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:cartarium/metadata/edit_guard.dart';
import 'package:cartarium/pages/metadata_form.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

BookDetail book(String kind, [Map<String, Object?> more = const {}]) =>
    BookDetail.fromJson({
      'id': 7,
      'library_id': 1,
      'kind': kind,
      'title': 'Heft',
      'series': [
        {'name': 'Reihe', 'number': 2.0},
      ],
      'tags': ['Comic'],
      'authors': ['Anna Autorin'],
      'narrators': <String>[],
      'has_cover': false,
      'added_at': 0,
      'updated_at': 0,
      'files': <Object>[],
      ...more,
    });

void main() {
  /// Zeigt das Formular und gibt zurück, was beim Speichern an den Server geht
  Future<Json> saved(
    WidgetTester t,
    BookDetail book,
    Future<void> Function(EditGuard guard) change,
  ) async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    t.view
      ..physicalSize = const Size(1000, 3000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Json? sent;
    await t.runAsync(() async {
      final http = await HttpServer.bind('127.0.0.1', 0);
      http.listen((r) async {
        final system = r.uri.path == '/api/v1/system';
        if (r.method == 'PATCH') {
          sent = jsonDecode(await utf8.decodeStream(r)) as Json;
        }
        r.response
          ..statusCode = system ? 200 : 204
          ..headers.contentType = ContentType.json;
        if (system) {
          r.response.write(
            jsonEncode({
              'name': 'Cartarium Server',
              'version': '1.6.6',
              'setup_required': false,
              'oidc_enabled': false,
            }),
          );
        }
        await r.response.close();
      });
      final session = await Session.load();
      await session.connect('http://127.0.0.1:${http.port}');
      final guard = EditGuard();
      await t.pumpWidget(
        AppScope(
          session: session,
          settings: await AppSettings.load(),
          child: MaterialApp(
            locale: const Locale('de'),
            theme: Skin.light.toTheme(),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MetadataForm(
                  book: book,
                  guard: guard,
                  onSaved: ({bool coverChanged = false}) {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await change(guard);
      await t.pump();
      final done = guard.save();
      for (var i = 0; i < 6 && sent == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await t.pump();
      }
      await done;
      await http.close(force: true);
    });
    expect(t.takeException(), isNull);
    return sent!;
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('Comic: Zeichner und Handlungsbogen, keine Fassung', (t) async {
    final comic = book('comic', {
      'subtitle': 'Alter Untertitel',
      'credits': {
        'inker': ['Tom Tusche'],
      },
      'arcs': [
        {'name': 'Großer Bogen', 'number': 3.0},
      ],
    });
    final sent = await saved(t, comic, (guard) async {
      expect(find.text('Fassung'), findsNothing);
      expect(field('Sprecher'), findsNothing);
      expect(guard.changed, 0, reason: 'frisch geladen ist nichts geändert');
      await t.enterText(field('Untertitel'), ' Neuer Untertitel ');
      await t.enterText(field('Zeichner'), 'Zoe Zeichnerin,  Max Strich,');
      await t.enterText(field('Teil'), '4,5');
      await t.pump();
      expect(guard.changed, 3);
      // Zurück auf den gespeicherten Stand, dann noch einmal
      guard.discard();
      await t.pump();
      expect(guard.changed, 0);
      expect(find.text('Alter Untertitel'), findsOneWidget);
      await t.enterText(field('Untertitel'), ' Neuer Untertitel ');
      await t.enterText(field('Zeichner'), 'Zoe Zeichnerin,  Max Strich,');
      await t.enterText(field('Teil'), '4,5');
    });
    expect(sent['title'], 'Heft');
    expect(sent['subtitle'], 'Neuer Untertitel');
    expect(sent['authors'], ['Anna Autorin']);
    expect(sent.containsKey('narrators'), isFalse);
    expect(sent.containsKey('abridgement'), isFalse);
    expect(sent['credits'], {
      'translator': <String>[],
      'penciller': ['Zoe Zeichnerin', 'Max Strich'],
      'inker': ['Tom Tusche'],
      'colorist': <String>[],
      'letterer': <String>[],
      'cover_artist': <String>[],
      'editor': <String>[],
    });
    expect(sent['series'], [
      {'name': 'Reihe', 'number': 2.0},
    ]);
    expect(sent['arcs'], [
      {'name': 'Großer Bogen', 'number': 4.5},
    ]);
    expect(sent['tags'], ['Comic']);
    for (final absent in ['page_count', 'duration_ms', 'cover_url']) {
      expect(sent.containsKey(absent), isFalse, reason: absent);
    }
  });

  testWidgets('Hörbuch: Sprecher und Fassung, keine Comic-Rollen', (t) async {
    final audio = book('audiobook', {
      'narrators': ['Eva Mattes'],
      'abridgement': 'abridged',
    });
    final sent = await saved(t, audio, (guard) async {
      expect(field('Zeichner'), findsNothing);
      expect(find.text('Handlungsbögen'), findsNothing);
      expect(find.text('Gekürzt'), findsOneWidget);
      await t.tap(find.text('Gekürzt'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ungekürzt').last);
      await t.pumpAndSettle();
      expect(guard.changed, 1);
      await t.enterText(field('Übersetzer'), 'Tina Übersetzerin');
    });
    expect(sent['narrators'], ['Eva Mattes']);
    expect(sent['abridgement'], 'unabridged');
    expect(sent['credits'], {
      'translator': ['Tina Übersetzerin'],
    });
    expect(sent.containsKey('arcs'), isFalse);
  });
}
