import 'package:cartarium/core/models.dart';
import 'package:cartarium/pages/library_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('der Ordnername schlägt die Art der neuen Bibliothek vor', () {
    final cases = {
      BookKind.audiodrama: [
        '/audiodramas',
        '/audiodramas/Asterix',
        '/books/Hörspiele',
        r'D:\Medien\Hoerspiele',
        '/volume1/Audio-Drama',
      ],
      BookKind.audiobook: [
        '/audiobooks',
        '/books/Hörbücher/Krimi',
        '/hoerbuch',
      ],
      BookKind.comic: ['/comics', '/books/Mangas', '/books/Comic/Marvel'],
      // Nur ganze Ordnernamen zählen
      BookKind.ebook: [
        '/books',
        '/books/Krimi',
        '/Hörspielkritik',
        '/Comicstrips',
      ],
    };
    for (final MapEntry(key: kind, value: paths) in cases.entries) {
      for (final path in paths) {
        expect(libraryDefaults(path).kind, kind, reason: path);
      }
    }
    // Hörspiele kommen meist als einzelne Folgen, alles andere ein Titel je Ordner
    expect(libraryDefaults('/audiodramas').unit, AudioUnit.file);
    expect(libraryDefaults('/audiobooks').unit, AudioUnit.folder);
    expect(libraryDefaults('/comics').unit, AudioUnit.folder);
  });
}
