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

  /// Ein Tipp setzt alle Schlösser des Buchs, auch das am Cover; Sprecher haben keines.
  testWidgets('„Alle sperren“ und „Alle entsperren“', (t) async {
    final open = find.byIcon(Icons.lock_open);
    final closed = find.byIcon(Icons.lock);
    final sent = await saved(t, book('comic'), (guard) async {
      // Zehn Felder mit eigenem Schloss, sieben Rollen mit einem gemeinsamen, dazu
      // Reihe, Cover und Handlungsbogen: zwanzig Symbole für vierzehn Schlösser
      expect(open, findsNWidgets(20));
      expect(closed, findsOneWidget, reason: 'nur das Symbol im Knopf');
      await t.tap(find.text('Alle sperren'));
      await t.pump();
      expect(find.text('Alle sperren'), findsNothing);
      expect(closed, findsNWidgets(20));
      expect(open, findsOneWidget, reason: 'nur das Symbol im Knopf');
      expect(guard.changed, 1, reason: 'gilt erst nach dem Speichern');

      // Ein Schloss von Hand geöffnet: Es ist nicht mehr alles gesperrt
      await t.tap(find.descendant(of: field('Verlag'), matching: closed));
      await t.pump();
      expect(find.text('Alle entsperren'), findsNothing);
      await t.tap(find.text('Alle sperren'));
      await t.pump();

      await t.tap(find.text('Alle entsperren'));
      await t.pump();
      expect(closed, findsOneWidget);
      expect(guard.changed, 0, reason: 'wieder wie gespeichert');
      await t.tap(find.text('Alle sperren'));
    });
    expect((sent['locked_fields']! as List).toSet(), {
      'title',
      'subtitle',
      'authors',
      'credits',
      'tags',
      'language',
      'published',
      'isbn',
      'publisher',
      'edition',
      'description',
      'series',
      'cover',
      'arcs',
    });
  });

  testWidgets(
    'Hörbuch: „Alle sperren“ nimmt die Fassung mit, nicht den Bogen',
    (t) async {
      final audio = book('audiobook', {
        'narrators': ['Eva Mattes'],
        'locked_fields': ['title', 'cover'],
      });
      final sent = await saved(t, audio, (guard) async {
        expect(find.text('Alle sperren'), findsOneWidget, reason: 'erst zwei');
        await t.tap(find.text('Alle sperren'));
        await t.pump();
        expect(find.text('Alle entsperren'), findsOneWidget);
      });
      final locked = (sent['locked_fields']! as List).toSet();
      expect(
        locked,
        containsAll(['abridgement', 'authors', 'series', 'cover']),
      );
      expect(locked, isNot(contains('arcs')));
      expect(locked, isNot(contains('narrators')));
    },
  );

  testWidgets('schon alles gesperrt: „Alle entsperren“ löst jedes Schloss', (
    t,
  ) async {
    final ebook = book('ebook', {
      'locked_fields': [
        'title',
        'subtitle',
        'authors',
        'credits',
        'tags',
        'language',
        'published',
        'isbn',
        'publisher',
        'edition',
        'description',
        'series',
        'cover',
      ],
    });
    final sent = await saved(t, ebook, (guard) async {
      expect(find.text('Alle entsperren'), findsOneWidget);
      await t.tap(find.text('Alle entsperren'));
      await t.pump();
      expect(find.text('Alle sperren'), findsOneWidget);
      expect(guard.changed, 1);
    });
    expect(sent['locked_fields'], isEmpty);
  });

  /// Was von Hand einen anderen Wert bekommt, sperrt der Server beim Speichern. Das
  /// Formular zeigt das Schloss gleich geschlossen, und öffnen lässt es sich dort nicht.
  testWidgets('geändertes Feld: Schloss zu, bis der alte Wert wieder dasteht', (
    t,
  ) async {
    final open = find.byIcon(Icons.lock_open);
    final closed = find.byIcon(Icons.lock);
    Finder lockAt(String label) =>
        find.descendant(of: field(label), matching: find.byType(IconButton));
    final sent = await saved(t, book('comic'), (guard) async {
      expect(closed, findsOneWidget, reason: 'nur das Symbol im Knopf');
      await t.enterText(field('Verlag'), 'Carlsen');
      await t.pump();
      await t.pump();
      expect(
        find.descendant(of: field('Verlag'), matching: closed),
        findsOneWidget,
      );
      expect(
        find.byTooltip('Von Hand geändert – wird beim Speichern gesperrt'),
        findsOneWidget,
      );
      expect(t.widget<IconButton>(lockAt('Verlag')).onPressed, isNull);

      // „Alle entsperren“ kommt nicht, solange etwas offen ist; „Alle sperren“ und
      // zurück lässt das geänderte Feld gesperrt
      await t.tap(find.text('Alle sperren'));
      await t.pump();
      await t.tap(find.text('Alle entsperren'));
      await t.pump();
      expect(
        find.descendant(of: field('Verlag'), matching: closed),
        findsOneWidget,
      );
      expect(find.text('Alle sperren'), findsOneWidget);

      // Eine Rolle geändert: Alle sieben teilen sich das Schloss
      await t.enterText(field('Zeichner'), 'Zoe Zeichnerin');
      await t.pump();
      await t.pump();
      expect(closed, findsNWidgets(1 + 1 + 7));

      // Wieder der gespeicherte Wert: Das Schloss ist offen wie zuvor
      await t.enterText(field('Verlag'), '');
      await t.pump();
      await t.pump();
      expect(
        find.descendant(of: field('Verlag'), matching: open),
        findsOneWidget,
      );
      expect(t.widget<IconButton>(lockAt('Verlag')).onPressed, isNotNull);
    });
    expect(sent['locked_fields'], ['credits']);
  });

  testWidgets(
    '„Alle entsperren“ erscheint, wenn der Rest von Hand geändert ist',
    (t) async {
      final closed = find.byIcon(Icons.lock);
      final sent = await saved(t, book('comic'), (guard) async {
        await t.tap(find.text('Alle sperren'));
        await t.pump();
        await t.tap(find.descendant(of: field('Verlag'), matching: closed));
        await t.pump();
        expect(
          find.text('Alle sperren'),
          findsOneWidget,
          reason: 'eins ist offen',
        );
        await t.enterText(field('Verlag'), 'Carlsen');
        await t.pump();
        await t.pump();
        expect(find.text('Alle entsperren'), findsOneWidget);
      });
      expect((sent['locked_fields']! as List).length, 14);
    },
  );

  testWidgets('Sprecher geändert: Das Schloss der Autoren schützt sie mit', (
    t,
  ) async {
    final closed = find.byIcon(Icons.lock);
    final audio = book('audiobook', {
      'narrators': ['Eva Mattes'],
    });
    final sent = await saved(t, audio, (guard) async {
      await t.enterText(field('Sprecher'), 'Ulrich Noethen');
      await t.pump();
      await t.pump();
      expect(
        find.descendant(of: field('Autoren'), matching: closed),
        findsOneWidget,
      );
      expect(
        find.descendant(of: field('Sprecher'), matching: closed),
        findsNothing,
        reason: 'kein eigenes Schloss',
      );
    });
    expect(sent['locked_fields'], ['authors']);
  });

  testWidgets('Reihe und Fassung geändert: beide gesperrt', (t) async {
    final audio = book('audiobook', {'abridgement': 'abridged'});
    final sent = await saved(t, audio, (guard) async {
      await t.enterText(field('Band'), '3');
      await t.tap(find.text('Gekürzt'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ungekürzt').last);
      await t.pumpAndSettle();
    });
    expect((sent['locked_fields']! as List).toSet(), {'series', 'abridgement'});
  });

  testWidgets(
    'Erschienen steht deutsch im Feld und geht als Datum zum Server',
    (t) async {
      final sent = await saved(t, book('ebook', {'published': '2024-12-26'}), (
        guard,
      ) async {
        expect(find.text('26.12.2024'), findsOneWidget);
        // Dasselbe Datum anders geschrieben ist keine Änderung
        await t.enterText(field('Erschienen'), '26.12.2024 ');
        await t.pump();
        expect(guard.changed, 0);
        await t.enterText(field('Erschienen'), '1.3.2025');
        await t.pump();
      });
      expect(sent['published'], '2025-03-01');
      expect(sent['locked_fields'], ['published']);
    },
  );
}
