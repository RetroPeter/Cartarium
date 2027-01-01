import 'package:cartarium/metadata/auto_match_review.dart';
import 'package:cartarium/metadata/match_widgets.dart';
import 'package:cartarium/widgets/cover.dart';
import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

/// „Abgleich prüfen“ geht Buch für Buch durch. Wer einmal alle Felder sehen will, will das
/// auch beim nächsten Buch: Die Wahl bleibt, bis man sie zurücknimmt.
void main() {
  Map<String, Object?> item(int id, String title) => {
    'book_id': id,
    'title': title,
    'authors': ['Theodor Fontane'],
    'kind': 'ebook',
    'has_cover': false,
    'score': 72,
    'reason': 'score',
    'fields': ['title', 'authors', 'publisher'],
    'overwrite': false,
    'candidate': {
      'sources': ['dnb'],
      // Titel und Autor wie im Buch, nur der Verlag ist neu
      'result': {
        'provider': 'dnb',
        'title': title,
        'authors': ['Theodor Fontane'],
        'publisher': 'Reclam',
      },
    },
  };
  const titles = {1: 'Effi Briest', 2: 'Der Stechlin'};

  Object? answer(Uri uri) => switch (uri.path) {
    '/api/v1/auto-match/summary' => {
      'review': 2,
      'applied': 0,
      'none': 0,
      'pending': 0,
      'current_library': null,
      'paused': <Object>[],
    },
    '/api/v1/auto-match' => {
      'items': [
        for (final MapEntry(:key, :value) in titles.entries) item(key, value),
      ],
      'next_cursor': null,
    },
    final path when path.startsWith('/api/v1/books/') => switch (int.tryParse(
      uri.pathSegments.last,
    )) {
      final id? when titles.containsKey(id) => bookJson(
        id,
        'ebook',
        titles[id]!,
        {
          'authors': ['Theodor Fontane'],
        },
      ),
      _ => null,
    },
    _ => null,
  };

  testWidgets('„Alle Felder zeigen“ gilt auch für die folgenden Bücher', (
    t,
  ) async {
    useTestServer(t);
    await t.runAsync(() async {
      final server = await TestServer.start((r) => answer(r.uri));
      await t.pumpWidget(await server.app(const AutoMatchReviewPage()));
      await settle(t);
      expect(t.takeException(), isNull);

      // Zeilen mit Häkchen: anfangs nur, was sich unterscheidet
      Finder row(String label) => find.text(label);
      expect(find.textContaining('1 von 2'), findsOneWidget);
      expect(row('Verlag'), findsOneWidget);
      expect(row('Titel'), findsNothing);

      await t.tap(find.text('Alle Felder zeigen'));
      await settle(t);
      expect(row('Titel'), findsOneWidget);
      expect(server.preferences['match_show_all'], isTrue);

      // Nächstes Buch: ein neuer Schritt, die Wahl gilt weiter
      await t.tap(find.byTooltip('Nächster'));
      await settle(t);
      expect(find.textContaining('2 von 2'), findsOneWidget);
      expect(row('Titel'), findsOneWidget);
      expect(find.text('Nur Unterschiede zeigen'), findsOneWidget);

      // Zurückgenommen gilt ebenso weiter
      await t.tap(find.text('Nur Unterschiede zeigen'));
      await settle(t);
      expect(row('Titel'), findsNothing);
      expect(server.preferences['match_show_all'], isFalse);
      await t.tap(find.byTooltip('Vorheriger'));
      await settle(t);
      expect(find.textContaining('1 von 2'), findsOneWidget);
      expect(row('Titel'), findsNothing);
      expect(find.text('Alle Felder zeigen'), findsOneWidget);
      await server.close();
    });
  });

  testWidgets('die Wahl kommt beim nächsten Öffnen vom Konto', (t) async {
    useTestServer(t);
    await t.runAsync(() async {
      final server = await TestServer.start((r) => answer(r.uri));
      server.preferences['match_show_all'] = true;
      await t.pumpWidget(await server.app(const AutoMatchReviewPage()));
      await settle(t);
      expect(find.text('Titel'), findsOneWidget);
      expect(find.text('Nur Unterschiede zeigen'), findsOneWidget);
      await server.close();
    });
  });

  testWidgets(
    '„Andere Treffer“ öffnet das Formular über der Liste, zurück zum Platz',
    (t) async {
      useTestServer(t);
      await t.runAsync(() async {
        final server = await TestServer.start((r) => answer(r.uri));
        await t.pumpWidget(await server.app(const AutoMatchReviewPage()));
        await settle(t);
        await t.tap(find.byTooltip('Nächster'));
        await settle(t);
        expect(find.textContaining('2 von 2'), findsOneWidget);

        await t.tap(find.text('Andere Treffer'));
        await settle(t, steps: 10);
        // Eigene Seite mit dem Formular des Buchs, keine Metadaten-Liste
        expect(find.text('Metadaten'), findsOneWidget);
        expect(find.text('Der Stechlin'), findsWidgets);
        expect(find.text('Metadaten suchen'), findsOneWidget);
        expect(find.textContaining('von 1'), findsNothing);

        await t.tap(find.byTooltip('Zurück'));
        await settle(t, steps: 10);
        expect(find.text('Abgleich prüfen'), findsOneWidget);
        expect(find.text('Metadaten suchen'), findsNothing);
        expect(find.textContaining('2 von 2'), findsOneWidget);
        expect(t.takeException(), isNull);
        await server.close();
      });
    },
  );

  testWidgets(
    'Handy: beide Cover passen nebeneinander, klein statt abgeschnitten',
    (t) async {
      useTestServer(t, size: const Size(390, 844));
      await t.runAsync(() async {
        final server = await TestServer.start((r) {
          final reply = answer(r.uri);
          if (r.uri.path != '/api/v1/auto-match') return reply;
          // Hörbuch mit Cover beim Treffer: der Vergleich zeigt beide Cover
          final items = (reply! as Map)['items'] as List;
          for (final item in items.cast<Map<String, Object?>>()) {
            item['kind'] = 'audiobook';
            ((item['candidate']! as Map)['result']! as Map)['cover_url'] =
                'http://127.0.0.1:1/cover.jpg';
          }
          return reply;
        });
        await t.pumpWidget(await server.app(const AutoMatchReviewPage()));
        await settle(t);
        expect(t.takeException(), isNull);
        final compare = find.byType(CoverCompare);
        expect(compare, findsOneWidget);
        final left = t.getRect(compare).left;
        final right = t.getRect(compare).right;
        // Rechtes Cover ganz zu sehen: alles innerhalb der Bildschirmbreite
        for (final cover in [BookCover, HitCover]) {
          final rect = t.getRect(
            find.descendant(of: compare, matching: find.byType(cover)).first,
          );
          expect(rect.left, greaterThanOrEqualTo(left));
          expect(rect.right, lessThanOrEqualTo(right));
          expect(rect.right, lessThanOrEqualTo(390));
          expect(rect.width, lessThanOrEqualTo(120));
        }
        await server.close();
      });
    },
  );
}
