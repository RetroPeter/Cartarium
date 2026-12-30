import 'dart:convert';

import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/bulk_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

/// Mehrere Bücher gewählt: „Alle sperren“ und „Alle entsperren“ fragen nach und ändern
/// dann nur die Schlösser, und nur bei Büchern, bei denen sich etwas ändert.
void main() {
  final books = [
    BookDetail.fromJson(bookJson(1, 'ebook', 'Effi Briest')),
    BookDetail.fromJson(
      bookJson(2, 'ebook', 'Der Stechlin', {
        'locked_fields': ['title'],
      }),
    ),
  ];

  testWidgets('Schlösser für die Auswahl', (t) async {
    useTestServer(t);
    await t.runAsync(() async {
      final sent = <(String, Json)>[];
      final server = await TestServer.start((r) async {
        if (r.method != 'PATCH') return null;
        final body = jsonDecode(await utf8.decoder.bind(r).join()) as Json;
        sent.add((r.uri.path, body));
        return <String, Object?>{};
      });
      var saved = 0;
      await t.pumpWidget(
        await server.app(
          Scaffold(
            body: BulkPanel(books: books, onSaved: () => saved++),
          ),
        ),
      );
      await settle(t);
      expect(find.text('Schlösser'), findsOneWidget);

      // Nur das zweite Buch hat ein Schloss
      await t.tap(find.text('Alle entsperren'));
      await settle(t);
      expect(
        find.textContaining('Alle Schlösser dieses Buchs'),
        findsOneWidget,
      );
      await t.tap(find.text('Abbrechen'));
      await settle(t);
      expect(sent, isEmpty);
      await t.tap(find.text('Alle entsperren'));
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Alle entsperren'));
      await settle(t, steps: 10);
      expect(sent.single.$1, '/api/v1/books/2');
      expect(sent.single.$2, {'locked_fields': isEmpty});
      expect(saved, 1);

      // Sperren betrifft beide, und es geht nichts als die Schlösser an den Server
      sent.clear();
      await t.tap(find.text('Alle sperren'));
      await settle(t);
      expect(find.textContaining('der 2 Bücher sperren'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Alle sperren'));
      await settle(t, steps: 10);
      expect(
        [for (final (path, _) in sent) path],
        ['/api/v1/books/1', '/api/v1/books/2'],
      );
      for (final (_, body) in sent) {
        expect(body.keys, ['locked_fields']);
        expect(
          body['locked_fields'],
          containsAll(['title', 'cover', 'series']),
        );
      }
      expect(t.takeException(), isNull);
      await server.close();
    });
  });

  testWidgets(
    'Erschienen steht deutsch im Feld, wenn alle dasselbe Datum haben',
    (t) async {
      useTestServer(t);
      await t.runAsync(() async {
        final sent = <Json>[];
        final server = await TestServer.start((r) async {
          if (r.method != 'PATCH') return null;
          sent.add(jsonDecode(await utf8.decoder.bind(r).join()) as Json);
          return <String, Object?>{};
        });
        final same = [
          for (final (id, title) in [(1, 'Effi Briest'), (2, 'Der Stechlin')])
            BookDetail.fromJson(
              bookJson(id, 'ebook', title, {'published': '2024-12-26'}),
            ),
        ];
        await t.pumpWidget(
          await server.app(
            Scaffold(
              body: BulkPanel(books: same, onSaved: () {}),
            ),
          ),
        );
        await settle(t);
        expect(find.text('26.12.2024'), findsOneWidget);

        // Deutsch eingegeben, deutsch in der Vorschau, als Datum zum Server
        await t.enterText(
          find.widgetWithText(TextField, 'Erschienen'),
          '1.3.2025',
        );
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Vorschau'));
        await settle(t);
        expect(find.textContaining('01.03.2025'), findsNWidgets(2));
        expect(find.textContaining('2025-03-01'), findsNothing);
        await t.tap(find.widgetWithText(FilledButton, '2 Bücher ändern'));
        await settle(t, steps: 10);
        expect(
          [for (final b in sent) b['published']],
          ['2025-03-01', '2025-03-01'],
        );
        expect(t.takeException(), isNull);
        await server.close();
      });
    },
  );

  testWidgets(
    'Verschiedene Werte: erst „Für alle ändern“, leer löscht bei allen',
    (t) async {
      useTestServer(t);
      await t.runAsync(() async {
        final sent = <(String, Json)>[];
        final server = await TestServer.start((r) async {
          if (r.method != 'PATCH') return null;
          sent.add((
            r.uri.path,
            jsonDecode(await utf8.decoder.bind(r).join()) as Json,
          ));
          return <String, Object?>{};
        });
        final two = [
          BookDetail.fromJson(
            bookJson(1, 'ebook', 'Effi Briest', {
              'isbn': '111',
              'publisher': 'Aufbau',
            }),
          ),
          BookDetail.fromJson(
            bookJson(2, 'ebook', 'Der Stechlin', {
              'isbn': '222',
              'publisher': 'Aufbau',
              'locked_fields': ['isbn'],
            }),
          ),
        ];
        await t.pumpWidget(
          await server.app(
            Scaffold(
              body: BulkPanel(books: two, onSaved: () {}),
            ),
          ),
        );
        await settle(t);
        // Gleicher Verlag steht im Feld, die ISBN ist verschieden und zu
        expect(find.text('Aufbau'), findsOneWidget);
        final isbn = find.widgetWithText(TextField, 'ISBN');
        expect(t.widget<TextField>(isbn).enabled, isFalse);
        expect(find.text('Verschieden'), findsWidgets);
        final preview = find.widgetWithText(FilledButton, 'Vorschau');
        expect(t.widget<FilledButton>(preview).onPressed, isNull);

        // Halbes Schloss: nur eines der Bücher ist gesperrt
        expect(
          find.byTooltip('Bei 1 von 2 gesperrt – antippen sperrt bei allen'),
          findsOneWidget,
        );

        final row = find.ancestor(of: isbn, matching: find.byType(Row)).first;
        await t.tap(
          find.descendant(of: row, matching: find.text('Für alle ändern')),
        );
        await settle(t);
        expect(find.text('ISBN · für alle 2'), findsOneWidget);
        expect(
          find.text('Leer lassen löscht ISBN bei allen 2'),
          findsOneWidget,
        );
        // Nur diese Zeile ist offen
        expect(find.text('Zurück'), findsOneWidget);

        await t.tap(preview);
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, '2 Bücher ändern'));
        await settle(t, steps: 10);
        expect(
          [for (final (path, _) in sent) path],
          ['/api/v1/books/1', '/api/v1/books/2'],
        );
        for (final (_, body) in sent) {
          expect(body, {'isbn': ''});
        }
        expect(t.takeException(), isNull);
        await server.close();
      });
    },
  );
}
