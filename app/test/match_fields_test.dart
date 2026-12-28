import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:cartarium/metadata/match.dart';
import 'package:cartarium/metadata/match_fields.dart';
import 'package:flutter_test/flutter_test.dart';

BookDetail book(String kind, [Map<String, Object?> more = const {}]) =>
    BookDetail.fromJson({
      'id': 1,
      'library_id': 1,
      'kind': kind,
      'title': 'Heft',
      'series': <Object>[],
      'tags': <String>[],
      'authors': <String>[],
      'narrators': <String>[],
      'has_cover': false,
      'added_at': 0,
      'updated_at': 0,
      'files': <Object>[],
      ...more,
    });

void main() {
  test('ein Treffer liest alle Angaben, auch ohne Quelle', () {
    final r = MetadataResult.fromJson({
      'title': 'Heft',
      'subtitle': 'Der Anfang',
      'credits': {
        'penciller': ['Zoe Zeichnerin'],
      },
      'arcs': ['Großer Bogen'],
      'edition': '2. Auflage',
      'abridgement': 'unabridged',
      'page_count': 48,
      'duration_ms': 3600000,
      'cover_url': 'https://a/1.jpg',
      'cover_urls': ['https://b/1.jpg'],
      'detail': 'comic_vine:7',
    });
    expect(r.provider, '');
    expect(hitValue(r, 'subtitle'), 'Der Anfang');
    expect(hitValue(r, 'penciller'), 'Zoe Zeichnerin');
    expect(hitValue(r, 'inker'), isNull);
    expect(hitValue(r, 'arcs'), 'Großer Bogen');
    expect(hitValue(r, 'page_count'), '48');
    expect(hitValue(r, 'duration'), '3600000');
    expect(r.covers, ['https://a/1.jpg', 'https://b/1.jpg']);
    // Ein Treffer von vor den neuen Angaben
    final old = MetadataResult.fromJson({'provider': 'dnb', 'title': 'Alt'});
    expect(old.credits, isEmpty);
    expect(old.covers, isEmpty);
  });

  test('Felder je Art: Zeichner bei Comics, Fassung beim Hören', () {
    final comic = matchCurrentOf(book('comic', {'page_count': 48}));
    final audio = matchCurrentOf(book('audiobook', {'duration_ms': 0}));
    final ebook = matchCurrentOf(book('ebook'));
    for (final f in ['penciller', 'editor', 'arcs']) {
      expect(comic.offers(f), isTrue, reason: f);
      expect(ebook.offers(f), isFalse, reason: f);
      expect(audio.offers(f), isFalse, reason: f);
    }
    for (final current in [comic, audio, ebook]) {
      expect(current.offers('translator'), isTrue);
      expect(current.offers('subtitle'), isTrue);
    }
    expect(audio.offers('narrators') && audio.offers('abridgement'), isTrue);
    expect(ebook.offers('narrators') || ebook.offers('abridgement'), isFalse);
    // Seitenzahl und Dauer nur, wo die Datei keine liefert
    expect(comic.offers('page_count'), isFalse, reason: 'hat 48 Seiten');
    expect(ebook.offers('page_count'), isTrue);
    expect(audio.offers('duration'), isTrue, reason: 'Dauer 0');
    expect(audio.offers('page_count'), isFalse);
    expect(
      matchCurrentOf(book('audiobook', {'duration_ms': 5})).offers('duration'),
      isFalse,
    );
  });

  test('Vorauswahl: Lücken füllen, gesperrte Mitwirkende bleiben', () {
    const hit = MetadataResult(
      provider: 'comic_vine',
      title: 'Heft',
      subtitle: 'Der Anfang',
      credits: {
        'penciller': ['Zoe Zeichnerin'],
        'inker': ['Tom Tusche'],
      },
      arcs: ['Großer Bogen'],
      pageCount: 48,
    );
    final b = book('comic', {
      'credits': {
        'inker': ['Eigene Tusche'],
      },
    });
    final current = matchCurrentOf(b);
    expect(current.preset(hit, onlyEmpty: true), {
      'subtitle',
      'penciller',
      'arcs',
      'page_count',
    });
    expect(current.preset(hit, onlyEmpty: false), contains('inker'));
    // Ein Schloss für alle weiteren Mitwirkenden
    final locked = matchCurrentOf(b, locked: {'credits', 'arcs'});
    expect(locked.isLocked('penciller') && locked.isLocked('translator'), true);
    expect(locked.isLocked('authors'), isFalse);
    expect(locked.preset(hit, onlyEmpty: false), {'subtitle', 'page_count'});
  });

  test('Übernehmen: nur Angehaktes, Stelle im Bogen bleibt', () {
    const hit = MetadataResult(
      provider: 'comic_vine',
      title: 'Heft',
      subtitle: 'Der Anfang',
      credits: {
        'penciller': ['Zoe Zeichnerin'],
        'inker': ['Tom Tusche'],
      },
      arcs: ['großer bogen', 'Neuer Bogen'],
      pageCount: 48,
      coverUrl: 'https://a/1.jpg',
      coverUrls: ['https://b/1.jpg'],
    );
    BookEdit take(Set<String> fields) => editFromHit(
      hit,
      fields,
      series: const [],
      arcs: const [SeriesRef('Großer Bogen', 3)],
      tags: const [],
    );
    final all = take({'subtitle', 'penciller', 'arcs', 'page_count', 'cover'});
    expect(all.toJson(), {
      'subtitle': 'Der Anfang',
      'credits': {
        'penciller': ['Zoe Zeichnerin'],
      },
      'arcs': [
        {'name': 'großer bogen', 'number': 3.0},
        {'name': 'Neuer Bogen', 'number': null},
      ],
      'page_count': 48,
      'cover_url': 'https://a/1.jpg',
      'cover_urls': ['https://b/1.jpg'],
    });
    // Ohne Cover gehen auch die anderen Cover nicht mit
    expect(take({'inker'}).toJson(), {
      'credits': {
        'inker': ['Tom Tusche'],
      },
    });
    expect(take({'title'}).toJson(), {'title': 'Heft'});
  });

  test('Zusammenführen: Angaben aller Quellen, jedes andere Cover einmal', () {
    const isbn = '9783150069616';
    final hits = mergeHits(const MatchTarget(title: 'Effi Briest'), [
      (
        'dnb',
        [
          const MetadataResult(
            provider: 'dnb',
            title: 'Effi Briest',
            isbn: isbn,
            publisher: 'Reclam',
            description: 'Text',
            edition: '2. Auflage',
            pageCount: 348,
            credits: {
              'translator': ['Tina Übersetzerin'],
            },
            coverUrl: 'https://dnb/1.jpg',
          ),
        ],
      ),
      (
        'google',
        [
          const MetadataResult(
            provider: 'google',
            title: 'Effi Briest',
            isbn: isbn,
            subtitle: 'Roman',
            pageCount: 350,
            coverUrl: 'https://google/1.jpg',
          ),
        ],
      ),
      (
        'open_library',
        [
          const MetadataResult(
            provider: 'open_library',
            title: 'Effi Briest',
            isbn: isbn,
            coverUrl: 'https://google/1.jpg',
            detail: 'comic_vine:1',
          ),
        ],
      ),
    ]);
    expect(hits, hasLength(1));
    final r = hits.single.result;
    expect(r.provider, 'dnb');
    expect(r.subtitle, 'Roman');
    expect(r.edition, '2. Auflage');
    expect(r.pageCount, 348);
    expect(r.credits, {
      'translator': ['Tina Übersetzerin'],
    });
    expect(r.detail, 'comic_vine:1');
    expect(r.covers, ['https://dnb/1.jpg', 'https://google/1.jpg']);

    // Der Server nimmt neben dem gewählten höchstens sechs weitere Cover an
    final many = mergeHits(const MatchTarget(title: 'Effi Briest'), [
      for (var i = 0; i < 9; i++)
        (
          'q$i',
          [
            MetadataResult(
              provider: 'q$i',
              title: 'Effi Briest',
              isbn: isbn,
              coverUrl: 'https://q$i/1.jpg',
            ),
          ],
        ),
    ]);
    expect(many.single.result.coverUrls, hasLength(6));
  });

  test('Nachgeladene Einzelheiten ersetzen den Verweis', () {
    const hit = MetadataResult(
      provider: 'comic_vine',
      title: 'Heft',
      tags: ['Comic'],
      detail: 'comic_vine:7',
    );
    final full = hit.copyWith(arcs: ['Bogen'], detailed: true);
    expect(full.detail, isNull);
    expect(full.arcs, ['Bogen']);
    expect(full.tags, ['Comic']);
    expect(hit.copyWith(tags: const []).detail, 'comic_vine:7');
  });
}
