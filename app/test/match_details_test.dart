import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/bulk_match.dart';
import 'package:cartarium/metadata/match.dart';
import 'package:cartarium/metadata/match_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

const _effi = '9783150069616';
const _stechlin = '9783150099100';

/// Was die Quellen erst auf Nachfrage nennen: Comic Vine Mitwirkende und Handlungsbögen
/// je Heft, Hardcover den Verlag je Ausgabe.
void main() {
  final asked = <String>[];
  setUp(asked.clear);

  Object? answer(Uri uri) {
    final q = uri.queryParameters;
    switch (uri.path) {
      case '/api/v1/metadata/providers':
        return [
          for (final id in ['comic_vine', 'hardcover', 'dnb'])
            {'id': id, 'usable': true},
        ];
      case '/api/v1/metadata/search':
        final text = q['q'] ?? '';
        return switch (q['provider']) {
          'comic_vine' when text.contains('Abenteuer') => [
            {
              'provider': 'comic_vine',
              'title': 'Abenteuer 02',
              'series': {'name': 'Abenteuer', 'number': 2.0},
              'detail': 'comic_vine:7',
            },
          ],
          'hardcover' when text == _effi || text == _stechlin => [
            {
              'provider': 'hardcover',
              'title': text == _effi ? 'Effi Briest' : 'Der Stechlin',
              'authors': ['Theodor Fontane'],
              'isbn': text,
              'detail': 'hardcover:$text',
            },
          ],
          'dnb' when text == _stechlin => [
            {
              'provider': 'dnb',
              'title': 'Der Stechlin',
              'authors': ['Theodor Fontane'],
              'isbn': text,
              'publisher': 'Aufbau',
            },
          ],
          _ => <Object>[],
        };
      case '/api/v1/metadata/details':
        asked.add(q['detail'] ?? '');
        return switch (q['detail']) {
          'comic_vine:7' => {
            'authors': ['Anna Autorin'],
            'credits': {
              'penciller': ['Zoe Zeichnerin'],
            },
            'arcs': ['Die große Reise'],
            'publisher': null,
          },
          'hardcover:$_effi' => {
            'authors': <String>[],
            'credits': <String, Object>{},
            'arcs': <String>[],
            'publisher': 'Reclam',
          },
          _ => null,
        };
    }
    return null;
  }

  final comic = BookDetail.fromJson(bookJson(1, 'comic', 'Abenteuer 02'));
  BookDetail fontane(int id, String title, String isbn) => BookDetail.fromJson(
    bookJson(id, 'ebook', title, {
      'authors': ['Theodor Fontane'],
      'isbn': isbn,
    }),
  );

  testWidgets('Vergleich lädt die Einzelheiten nach und wählt sie mit vor', (
    t,
  ) async {
    useTestServer(t);
    MetadataResult? applied;
    Set<String>? fields;
    await t.runAsync(() async {
      final server = await TestServer.start((r) => answer(r.uri));
      await t.pumpWidget(
        await server.app(
          Scaffold(
            body: MatchPanel(
              target: MatchTarget.of(comic),
              current: matchCurrentOf(comic),
              onApply: (hit, take) {
                applied = hit;
                fields = take;
              },
            ),
          ),
        ),
      );
      await settle(t);
      expect(asked, isEmpty, reason: 'in der Liste wird nichts nachgeladen');
      await t.tap(find.text('Vergleichen'));
      await settle(t);
      expect(t.takeException(), isNull);
      expect(asked, ['comic_vine:7']);
      for (final text in [
        'Zeichner',
        'Zoe Zeichnerin',
        'Handlungsbogen',
        'Die große Reise',
        'Anna Autorin',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      // Zurück und wieder hinein fragt die Quelle kein zweites Mal
      await t.tap(find.byTooltip('Zurück'));
      await settle(t);
      await t.tap(find.text('Vergleichen'));
      await settle(t);
      expect(asked, hasLength(1));
      expect(find.text('Zoe Zeichnerin'), findsOneWidget);
      // Reihe, Autorin, Zeichnerin und Handlungsbogen: alles Lücken des Buchs
      await t.tap(find.text('4 Felder übernehmen'));
      await settle(t);
      await server.close();
    });
    expect(fields, {'authors', 'penciller', 'series', 'arcs'});
    expect(applied!.credits, {
      'penciller': ['Zoe Zeichnerin'],
    });
    expect(applied!.detail, isNull);
  });

  testWidgets('Sammelabgleich fragt für den Vorschlag nach: Zeichner, '
      'Handlungsbogen, Verlag', (t) async {
    useTestServer(t);
    await t.runAsync(() async {
      final server = await TestServer.start((r) => answer(r.uri));
      await t.pumpWidget(
        await server.app(
          Scaffold(
            body: BulkMatch(
              books: [
                comic,
                fontane(2, 'Effi Briest', _effi),
                fontane(3, 'Der Stechlin', _stechlin),
              ],
              onSaved: () {},
            ),
          ),
        ),
      );
      await t.tap(find.text('3 Bücher online abgleichen'));
      // Zwischen Suche und Nachfrage liegt eine Sekunde, zwei Bücher laufen gleichzeitig
      await settle(t, steps: 45);
      expect(t.takeException(), isNull);
      await server.close();
    });
    // Je Buch höchstens eine Nachfrage. Den Stechlin kennt die DNB samt Verlag: Dort
    // wäre die Abfrage bei Hardcover verschenkt.
    expect(asked..sort(), ['comic_vine:7', 'hardcover:$_effi']);
    expect(
      find.text('füllt: Autoren, Zeichner, Hauptreihe, Handlungsbogen'),
      findsOneWidget,
    );
    expect(find.text('füllt: Verlag'), findsNWidgets(2));
  });
}
