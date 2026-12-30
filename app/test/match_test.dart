import 'package:flutter/widgets.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/match.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:cartarium/core/texts.dart'
    show displayDate, editDate, storedDate;
import 'package:cartarium/l10n/app_localizations.dart';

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

  test('Datum in der Sprache der App, Jahr bleibt', () async {
    // in der App erledigt das GlobalMaterialLocalizations
    await initializeDateFormatting();
    final de = lookupL(const Locale('de'));
    final en = lookupL(const Locale('en'));
    expect(displayDate(de, '2009-01-25'), '25.01.2009');
    expect(displayDate(en, '2009-01-25'), 'Jan 25, 2009');
    expect(displayDate(de, '1981'), '1981');
  });

  test('Datum zum Bearbeiten deutsch, gespeichert wie bisher', () {
    final de = lookupL(const Locale('de'));
    final en = lookupL(const Locale('en'));
    expect(editDate(de, '2024-12-26'), '26.12.2024');
    expect(editDate(de, '2024-12'), '12.2024');
    expect(editDate(de, '1981'), '1981');
    expect(editDate(en, '2024-12-26'), '2024-12-26');
    expect(storedDate('26.12.2024'), '2024-12-26');
    expect(storedDate(' 1.3.2025 '), '2025-03-01');
    expect(storedDate('12.2024'), '2024-12');
    expect(storedDate('2024-12-26'), '2024-12-26');
    expect(storedDate('1981'), '1981');
    // Kein gültiges Datum: bleibt, wie es eingegeben wurde
    expect(storedDate('31.02.2024'), '31.02.2024');
    expect(storedDate('13.2024'), '13.2024');
    expect(storedDate('0.1.2024'), '0.1.2024');
    for (final v in ['2024-12-26', '2024-12', '1981']) {
      expect(storedDate(editDate(de, v)), v);
    }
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

  // Dieselben Fälle prüft der Server (providers.rs), der beim automatischen Abgleich fragt
  test('Nachfrage bei der Quelle nur, solange sie etwas bringt', () {
    MetadataResult hit(String? detail, [String? publisher]) => MetadataResult(
      provider: 'x',
      title: 'Effi Briest',
      detail: detail,
      publisher: publisher,
    );
    const hardcover = 'hardcover:9783150069616';
    expect(hit(hardcover).openDetail, hardcover);
    expect(hit(hardcover, '').openDetail, hardcover);
    expect(hit(hardcover, 'Reclam').openDetail, isNull);
    expect(hit('comic_vine:7', 'Panini').openDetail, 'comic_vine:7');
    expect(hit(null).openDetail, isNull);
  });

  test('Nummer vor dem Titel zählt bei Suche und Vergleich nicht', () {
    String t(String title) => MatchTarget(title: title).searchTitle;
    expect(t('005 - Borkumer Inselglitzer'), 'Borkumer Inselglitzer');
    expect(t('01/Tod auf der Piste'), 'Tod auf der Piste');
    expect(t('3. Der Fluch'), 'Der Fluch');
    expect(t('(12) Asterix'), 'Asterix');
    expect(t('1984'), '1984');
    expect(t('2001: Odyssee im Weltraum'), '2001: Odyssee im Weltraum');
    expect(t('007'), '007', reason: 'nur eine Nummer bleibt stehen');
    expect(
      MatchTarget(
        title: '005 - Borkumer Inselglitzer',
        authors: ['Dörte Jensen'],
      ).query,
      'Borkumer Inselglitzer Dörte Jensen',
    );
  });

  test('Band-Bonus und Comics wie beim automatischen Abgleich', () {
    const borkum = MatchTarget(
      title: '005 - Borkumer Inselglitzer',
      authors: ['Dörte Jensen'],
    );
    const hit = MetadataResult(
      provider: 'dnb',
      title: 'Borkumer Inselglitzer. Ostfrieslandkrimi',
      authors: ['Dörte Jensen'],
      series: SeriesRef('Borkumer Polizei ermittelt', 5),
    );
    expect(matchScore(borkum, hit), 83);
    const comic = MatchTarget(
      title: 'Clever & Smart Taschenbuch',
      series: 'Clever & Smart Taschenbuch',
      number: 2,
      comic: true,
    );
    const issue = MetadataResult(
      provider: 'comic_vine',
      title: 'Clever & Smart Taschenbuch',
      series: SeriesRef('Clever & Smart Taschenbuch', 2),
    );
    const otherSeries = MetadataResult(
      provider: 'comic_vine',
      title: 'Clever & Smart',
      series: SeriesRef('Clever & Smart', 2),
    );
    expect(matchScore(comic, issue), 90);
    expect(matchScore(comic, otherSeries), 48);
  });
}
