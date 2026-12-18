import 'package:cartarium/pages/settings/library_overlap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Ordner überschneiden sich nur, wenn einer im anderen liegt', () {
    expect(foldersOverlap('/books', '/books/Krimi'), isTrue);
    expect(foldersOverlap('/books/Krimi/', '/books'), isTrue);
    expect(foldersOverlap('/books/Krimi', '/books/Krimi'), isTrue);
    // Gleicher Anfang, aber ein anderer Ordner
    expect(foldersOverlap('/books/Krimi', '/books/Krimis'), isFalse);
    expect(foldersOverlap('/books/Krimi', '/books/Kochen'), isFalse);
  });

  test('nennt die Bibliothek, mit der es sich überschneidet', () {
    final libs = [
      ('Kochen', ['/books/Kochen']),
      ('Alle', ['/books']),
    ];
    expect(overlappingLibrary('/books/Krimi', libs), 'Alle');
    expect(overlappingLibrary('/other', libs), isNull);
  });
}
