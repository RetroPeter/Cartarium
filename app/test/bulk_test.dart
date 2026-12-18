import 'package:cartarium/core/models.dart';
import 'package:cartarium/metadata/bulk.dart';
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
        language: 'de',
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
}
