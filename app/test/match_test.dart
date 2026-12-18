import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/match.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cartarium/metadata/match_panel.dart' show displayDate;

MetadataResult hit(
  String provider,
  String title, {
  List<String> authors = const ['Theodor Fontane'],
  String? isbn,
  String? published,
  String? cover,
  String? description,
}) => MetadataResult(
  provider: provider,
  title: title,
  authors: authors,
  isbn: isbn,
  published: published,
  coverUrl: cover,
  description: description,
);

void main() {
  const effi = MatchTarget(
    title: 'Effi Briest',
    authors: ['Theodor Fontane'],
    isbn: '978-3-15-006961-6',
  );

  test('gleiche ISBN ist fast sicher, falsches Buch fällt weit ab', () {
    expect(
      matchScore(effi, hit('ol', 'Effi Briest', isbn: '9783150069616')),
      100,
    );
    expect(matchScore(effi, hit('ol', 'Effi Briest')), 90);
    expect(
      matchScore(effi, hit('ol', 'Effi Briest', authors: ['Fontane, Theodor'])),
      90,
    );
    expect(
      matchScore(
        effi,
        hit('ol', 'Sämtliche Werke 7', authors: ['Anna Muster']),
      ),
      lessThan(20),
    );
    expect(
      matchScore(effi, hit('ol', 'Effi Briest: Roman', published: '2011')),
      greaterThanOrEqualTo(78),
    );
  });

  test('gleiche Ausgaben werden zusammengefasst und ergänzt', () {
    final hits = mergeHits(effi, [
      (
        'open_library',
        [
          hit('open_library', 'Effi Briest', isbn: '9783150069616'),
          hit('open_library', 'Lektüreschlüssel', authors: ['Theodor Pelster']),
        ],
      ),
      (
        'google',
        [
          hit(
            'google',
            'Effi Briest',
            isbn: '978-3150069616',
            cover: 'https://x/c.jpg',
            description: 'Roman',
          ),
        ],
      ),
    ]);
    expect(hits, hasLength(2));
    final best = hits.first;
    expect(best.sources, ['open_library', 'google']);
    expect(best.editions, 2);
    expect(best.result.coverUrl, 'https://x/c.jpg');
    expect(best.result.description, 'Roman');
    expect(best.score, 100);
    expect(hits.last.score, lessThan(best.score));
  });

  test('dreistellige Sprachkürzel werden zweistellig', () {
    expect(normalizeLanguage('ger'), 'de');
    expect(normalizeLanguage('ENG'), 'en');
    expect(normalizeLanguage('de'), 'de');
    expect(normalizeLanguage(' '), isNull);
  });

  test('Datum lesbar, Jahr bleibt', () {
    expect(displayDate('2009-01-25'), '25.01.2009');
    expect(displayDate('1981'), '1981');
  });

  test('Gleichstand: mehr Angaben zuerst, Genres ergänzen statt ersetzen', () {
    const target = MatchTarget(
      title: 'Die Schatzinsel',
      authors: ['Stevenson'],
    );
    final hits = mergeHits(target, [
      (
        'open_library',
        [
          hit(
            'open_library',
            'Die Schatzinsel',
            authors: ['R. L. Stevenson'],
            published: '2020',
          ),
        ],
      ),
      (
        'audible',
        [
          const MetadataResult(
            provider: 'audible',
            title: 'Die Schatzinsel',
            authors: ['Robert Louis Stevenson'],
            narrators: ['Max Urlacher'],
            tags: ['Klassiker', 'Abenteuer'],
            publisher: 'Der Audio Verlag',
            coverUrl: 'https://m.media-amazon.com/x.jpg',
          ),
        ],
      ),
    ]);
    expect(hits.first.sources, ['audible']);
    expect(mergeTags(['klassiker', 'Krimi'], ['Klassiker', 'Abenteuer']), [
      'klassiker',
      'Krimi',
      'Abenteuer',
    ]);
  });
}
