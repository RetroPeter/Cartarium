import '../core/models.dart';

/// Abschnitt eines Hörbuchs: ein Kapitel in einer Datei oder eine ganze Datei
/// (Teil), wenn die Datei keine Kapitel hat.
class Section {
  const Section(this.file, this.start, this.title, this.length);

  /// Index der Datei in der Wiedergabeliste
  final int file;
  final Duration start;
  final String title;
  final Duration? length;
}

/// Alle Abschnitte in Hörreihenfolge. [partName] benennt Dateien ohne Kapitel.
List<Section> sectionsOf(List<BookFile> files, String Function(int) partName) {
  final out = <Section>[];
  for (final (i, f) in files.indexed) {
    final fileLength = f.durationMs == null
        ? null
        : Duration(milliseconds: f.durationMs!);
    if (f.chapters.isEmpty) {
      out.add(Section(i, Duration.zero, partName(i), fileLength));
      continue;
    }
    for (final (j, c) in f.chapters.indexed) {
      final end = j + 1 < f.chapters.length
          ? f.chapters[j + 1].start
          : fileLength;
      out.add(Section(i, c.start, c.title, end == null ? null : end - c.start));
    }
  }
  return out;
}

/// Abschnitt an dieser Stelle (letzter, der schon begonnen hat)
int sectionAt(List<Section> sections, int file, Duration position) {
  var current = 0;
  for (final (i, s) in sections.indexed) {
    if (s.file < file || (s.file == file && s.start <= position)) current = i;
  }
  return current;
}
