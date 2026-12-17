import 'package:cartarium/audio/sections.dart';
import 'package:cartarium/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

BookFile _file(int pos, int ms, [List<(int, String)> chapters = const []]) =>
    BookFile.fromJson({
      'position': pos,
      'format': 'm4b',
      'size': 1,
      'duration_ms': ms,
      'chapters': [
        for (final (start, title) in chapters)
          {'start_ms': start, 'title': title},
      ],
    });

void main() {
  test('Kapitel und Teile ergeben eine Liste in Hörreihenfolge', () {
    final s = sectionsOf([
      _file(0, 10000, [(0, 'Vorwort'), (4000, 'Eins')]),
      _file(1, 5000),
    ], (i) => 'Teil ${i + 1}');
    expect(s.map((x) => x.title), ['Vorwort', 'Eins', 'Teil 2']);
    expect(s[1].length, const Duration(seconds: 6));
    expect(sectionAt(s, 0, const Duration(seconds: 5)), 1);
    expect(sectionAt(s, 1, Duration.zero), 2);
    expect(sectionAt(s, 0, Duration.zero), 0);
  });
}
