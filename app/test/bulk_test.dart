import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/bulk.dart';
import 'package:cartarium/metadata/match_fields.dart';
import 'package:flutter_test/flutter_test.dart';

BookDetail book(
  int id,
  String title, {
  List<String> authors = const ['Walt Disney'],
  List<Map<String, Object?>> series = const [],
  List<String> tags = const [],
  String? language,
}) => BookDetail.fromJson({
  'id': id,
  'library_id': 1,
  'kind': 'comic',
  'title': title,
  'series': series,
  'tags': tags,
  'authors': authors,
  'narrators': <String>[],
  'language': language,
  'has_cover': true,
  'added_at': 0,
  'updated_at': 0,
  'files': <Object>[],
});

void main() {
  final books = [
    book(
      1,
      'Klassiker 06',
      series: [
        {'name': 'Die grossen Klassiker', 'number': 6.0},
      ],
      tags: ['Comic'],
    ),
    book(2, 'Klassiker 07', tags: ['comics', 'Humor']),
    book(
      3,
      'Klassiker 08',
      series: [
        {'name': 'Die grossen Klassiker', 'number': 8.0},
        {'name': 'Disney', 'number': 2.0},
      ],
      tags: ['Comic'],
      language: 'de',
    ),
  ];

  test('Reihe fortlaufend nummerieren, Nebenreihen bleiben', () {
    BulkFields from(double start) => BulkFields(
      series: 'Die grossen Klassiker',
      numbers: NumberMode.sequential,
      startAt: start,
    );
    // Ab 6 stimmen Band 6 und 8 schon: nur das Buch ohne Reihe ändert sich
    expect(planBulk(books, from(6)).map((p) => p.book.id), [2]);
    final plan = planBulk(books, from(1));
    expect(plan.map((p) => p.book.id), [1, 2, 3]);
    expect(plan[1].edit.series!.single.number, 2);
    expect(plan[2].edit.series!.map((s) => s.label), [
      'Die grossen Klassiker 3',
      'Disney 2',
    ]);
    expect(plan[2].changes, isNotEmpty);
  });

  test('Genres ersetzen ohne Doppelte, Sprache nur wo anders', () {
    final plan = planBulk(
      books,
      const BulkFields(
        tagMode: TagMode.replace,
        tags: ['comics'],
        tagReplacement: 'Comic',
        texts: {'language': 'de'},
      ),
    );
    expect(plan.map((p) => p.book.id), [1, 2]);
    expect(plan[1].edit.tags, ['Comic', 'Humor']);
    expect(plan[0].edit.tags, isNull);
    expect(plan[0].edit.language, 'de');
  });

  test('Suchen und ersetzen im ganzen Eintrag einer Liste', () {
    final people = [
      book(4, 'Steppenwolf', authors: ['Hesse, Hermann']),
      book(5, 'Siddhartha', authors: ['Hermann Hesse']),
    ];
    final plan = planReplace(
      people,
      field: ReplaceField.authors,
      find: 'hesse, hermann',
      replace: 'Hermann Hesse',
    );
    expect(plan.single.book.id, 4);
    expect(plan.single.edit.authors, ['Hermann Hesse']);
    expect(
      planReplace(
        people,
        field: ReplaceField.authors,
        find: 'hesse, hermann',
        replace: 'x',
        caseSensitive: true,
      ),
      isEmpty,
    );
    final part = planReplace(
      books,
      field: ReplaceField.title,
      find: 'Klassiker',
      replace: 'Klassik',
      whole: false,
    );
    expect(part.first.edit.title, 'Klassik 06');
  });

  test('Schlösser für mehrere Bücher: nur wo sich etwas ändert', () {
    BookDetail locked(int id, String kind, List<String> locks) =>
        BookDetail.fromJson({
          'id': id,
          'library_id': 1,
          'kind': kind,
          'title': 'Buch $id',
          'series': <Object>[],
          'tags': <String>[],
          'authors': <String>[],
          'narrators': <String>[],
          'has_cover': true,
          'added_at': 0,
          'updated_at': 0,
          'files': <Object>[],
          'locked_fields': locks,
        });
    final comic = locked(1, 'comic', []);
    final audio = locked(2, 'audiobook', ['title']);
    final full = locked(
      3,
      'ebook',
      lockableOf(locked(3, 'ebook', [])).toList(),
    );
    final all = [comic, audio, full];

    // Alle sperren: je Buch die Schlösser, die es bei seiner Art gibt
    final lock = planLocks(all, lockableOf);
    expect([for (final p in lock) p.book.id], [1, 2]);
    expect(
      lock[0].edit.lockedFields,
      containsAll(['arcs', 'credits', 'cover']),
    );
    expect(lock[0].edit.lockedFields, isNot(contains('abridgement')));
    expect(lock[1].edit.lockedFields, contains('abridgement'));
    expect(lock[1].edit.lockedFields, isNot(contains('arcs')));
    expect(lock[1].edit.lockedFields, isNot(contains('narrators')));
    expect(lock[1].edit.lockedFields, isNot(contains('duration')));
    expect(lock[0].edit.toJson().keys, [
      'locked_fields',
    ], reason: 'sonst nichts');

    // Alle entsperren: nur Bücher, die ein Schloss haben
    final unlock = planLocks(all, (_) => const {});
    expect([for (final p in unlock) p.book.id], [2, 3]);
    expect(unlock.first.edit.lockedFields, isEmpty);
    expect(planLocks([comic], (_) => const {}), isEmpty);
  });

  test(
    'Alle Felder: nur Abweichendes, Hör-Felder nur beim Hören, leer löscht',
    () {
      BookDetail item(int id, String kind, Map<String, Object?> more) =>
          BookDetail.fromJson({
            'id': id,
            'library_id': 1,
            'kind': kind,
            'title': 'Buch $id',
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
      final mixed = [
        item(1, 'ebook', {'isbn': '111', 'publisher': 'Aufbau'}),
        item(2, 'audiobook', {
          'isbn': '222',
          'publisher': 'Aufbau',
          'abridgement': 'abridged',
          'credits': {
            'translator': ['Anna'],
          },
        }),
      ];
      final plan = planBulk(
        mixed,
        const BulkFields(
          texts: {
            'isbn': '',
            'publisher': 'Aufbau',
            'abridgement': 'unabridged',
          },
          lists: {
            'translator': ['Anna'],
            'narrators': ['Rufus Beck'],
          },
        ),
      );
      // Verlag ist schon überall gleich; Fassung und Sprecher nur beim Hörbuch
      expect(plan.map((p) => p.book.id), [1, 2]);
      expect(plan[0].changes.map((c) => c.field), ['isbn', 'translator']);
      expect(plan[0].edit.toJson(), {
        'isbn': '',
        'credits': {
          'translator': ['Anna'],
        },
      });
      expect(plan[1].changes.map((c) => c.field), [
        'isbn',
        'abridgement',
        'narrators',
      ]);
      expect(plan[1].edit.toJson()['credits'], isNull);
      expect(plan[1].edit.toJson()['abridgement'], 'unabridged');
    },
  );

  test(
    'Schloss für alle: nur wo es das Schloss gibt und sich etwas ändert',
    () {
      BookDetail item(int id, String kind, List<String> locks) =>
          BookDetail.fromJson({
            'id': id,
            'library_id': 1,
            'kind': kind,
            'title': 'Buch $id',
            'series': <Object>[],
            'tags': <String>[],
            'authors': <String>[],
            'narrators': <String>[],
            'has_cover': false,
            'added_at': 0,
            'updated_at': 0,
            'files': <Object>[],
            'locked_fields': locks,
          });
      final both = [
        item(1, 'ebook', ['title']),
        item(2, 'audiobook', ['abridgement']),
      ];
      final lock = planBulk(
        both,
        const BulkFields(locks: {'abridgement': true}),
      );
      // Das E-Book hat keine Fassung, das Hörbuch ist schon gesperrt
      expect(lock, isEmpty);
      final open = planBulk(
        both,
        const BulkFields(locks: {'abridgement': false, 'isbn': true}),
      );
      expect(open.map((p) => p.book.id), [1, 2]);
      expect(open[0].edit.lockedFields, {'title', 'isbn'});
      expect(open[1].edit.lockedFields, {'isbn'});
      expect(open[1].changes.single.field, 'locks');
    },
  );
}
