import '../core/models.dart';
import '../core/repository.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import 'match.dart';

/// Felder, die ein Treffer liefern kann, in der Reihenfolge der Anzeige. Die Namen sind
/// zugleich die Schlüssel des Servers (Sperren, Einstellung des automatischen Abgleichs).
const matchFields = [
  'title',
  'subtitle',
  'authors',
  'narrators',
  ...creditRoles,
  'series',
  'arcs',
  'publisher',
  'edition',
  'tags',
  'published',
  'isbn',
  'language',
  'abridgement',
  'page_count',
  'duration',
  'description',
  'cover',
];

/// Rollen, die es nur bei Comics gibt (alle außer dem Übersetzer)
final comicRoles = creditRoles.where((r) => r != 'translator').toList();

/// Felder, die es nur bei manchen Büchern gibt: Sprecher, Fassung und Dauer beim Hören,
/// Zeichner und Handlungsbögen bei Comics, Seitenzahl und Dauer nur, wo die Datei keine
/// liefert. Sie zählen, wenn ihr Schlüssel in [MatchCurrent.values] steht.
final _optionalFields = {
  'narrators',
  'abridgement',
  'page_count',
  'duration',
  'arcs',
  ...comicRoles,
};

String matchFieldLabel(L l, String field) => switch (field) {
  'title' => l.title,
  'subtitle' => l.subtitle,
  'authors' => l.authors,
  'narrators' => l.narrators,
  'translator' => l.roleTranslator,
  'penciller' => l.rolePenciller,
  'inker' => l.roleInker,
  'colorist' => l.roleColorist,
  'letterer' => l.roleLetterer,
  'cover_artist' => l.roleCoverArtist,
  'editor' => l.roleEditor,
  // Einstellung des automatischen Abgleichs: alle Rollen zusammen
  'credits' => l.credits,
  'series' => l.mainSeries,
  'arcs' => l.storyArc,
  'publisher' => l.publisher,
  'edition' => l.edition,
  'tags' => l.tags,
  'published' => l.published,
  'isbn' => l.isbn,
  'language' => l.language,
  'abridgement' => l.abridgement,
  'page_count' => l.pages,
  'duration' => l.duration,
  'description' => l.description,
  'cover' => l.cover,
  // Unbekanntes Feld lieber roh zeigen als falsch benennen
  _ => field,
};

/// „Gekürzt“ / „Ungekürzt“; alles andere bleibt, wie es ist
String abridgementLabel(L l, String value) => switch (value) {
  'abridged' => l.abridged,
  'unabridged' => l.unabridged,
  _ => value,
};

/// Wert eines Treffers für ein Feld, als Text wie im Formular
String? hitValue(MetadataResult r, String field) {
  String? list(List<String>? names) =>
      names == null || names.isEmpty ? null : names.join(', ');
  return switch (field) {
    'title' => r.title,
    'subtitle' => r.subtitle,
    'authors' => list(r.authors),
    'narrators' => list(r.narrators),
    'series' => r.series?.label,
    'arcs' => list(r.arcs),
    'publisher' => r.publisher,
    'edition' => r.edition,
    'tags' => list(r.tags),
    'published' => r.published,
    'isbn' => r.isbn,
    'language' => r.language,
    'abridgement' => r.abridgement,
    'page_count' => r.pageCount?.toString(),
    'duration' => r.durationMs?.toString(),
    'description' => r.description,
    'cover' => r.coverUrl,
    _ => list(r.credits[field]),
  };
}

/// Ein Wert so, wie man ihn liest: Datum in der Sprache der App, Dauer in Stunden und
/// Minuten, die Fassung ausgeschrieben
String matchDisplay(L l, String field, String value) => switch (field) {
  'published' => displayDate(l, value),
  'abridgement' => abridgementLabel(l, value),
  'duration' => switch (int.tryParse(value)) {
    final ms? => formatDuration(Duration(milliseconds: ms)),
    null => value,
  },
  _ => value,
};

/// Was gerade im Buch steht; Cover nur als „vorhanden“
class MatchCurrent {
  const MatchCurrent({
    required this.bookId,
    required this.values,
    required this.hasCover,
    this.locked = const {},
  });

  /// Feld → Text, wie im Formular
  final Map<String, String> values;
  final int bookId;
  final bool hasCover;
  final Set<String> locked;

  /// Gibt es das Feld bei diesem Buch? (Sprecher nur beim Hören, Zeichner nur bei Comics …)
  bool offers(String field) =>
      !_optionalFields.contains(field) || values.containsKey(field);

  /// Die weiteren Mitwirkenden sperrt ein gemeinsames Schloss
  bool isLocked(String field) => locked.contains(lockOf(field));

  bool isEmpty(String field) =>
      field == 'cover' ? !hasCover : (values[field] ?? '').trim().isEmpty;

  bool same(String field, String? offered) {
    if (field == 'cover' || offered == null) return false;
    // Genres: gleich, wenn nichts Neues dazukäme
    if (field == 'tags') {
      final now = _tags(values['tags'] ?? '');
      return _tags(
        offered,
      ).every((t) => now.any((n) => n.toLowerCase() == t.toLowerCase()));
    }
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');
    return norm(values[field] ?? '') == norm(offered);
  }

  static List<String> _tags(String text) => [
    for (final t in text.split(','))
      if (t.trim().isNotEmpty) t.trim(),
  ];

  /// Vorauswahl: angebotene Felder, die nicht gesperrt und nicht gleich sind;
  /// mit `onlyEmpty` nur die bisher leeren
  Set<String> preset(MetadataResult r, {required bool onlyEmpty}) => {
    for (final f in matchFields)
      if (hitValue(r, f) case final v? when v.isNotEmpty && offers(f))
        if (!isLocked(f) &&
            !same(f, v) &&
            // Genres kommen nur dazu, nichts wird überschrieben
            (!onlyEmpty || isEmpty(f) || f == 'tags'))
          f,
  };
}

/// Schloss, das eine Angabe schützt: Sprecher teilen sich das der Autoren, die weiteren
/// Mitwirkenden haben zusammen eines
String lockOf(String field) => switch (field) {
  'narrators' => 'authors',
  _ when creditRoles.contains(field) => 'credits',
  _ => field,
};

/// Alle Schlösser, die es bei diesem Buch gibt
Set<String> lockableOf(BookDetail b) {
  final values = matchCurrentOf(b).values;
  return {
    for (final f in values.keys)
      if (f != 'page_count' && f != 'duration') lockOf(f),
    'cover',
  };
}

/// Werte eines Buchs in der Form, die der Abgleich vergleicht
MatchCurrent matchCurrentOf(BookDetail b, {Set<String>? locked}) {
  final audio = b.kind.isAudio;
  final comic = b.kind == BookKind.comic;
  return MatchCurrent(
    bookId: b.id,
    hasCover: b.hasCover,
    locked: locked ?? b.lockedFields,
    values: {
      'title': b.title,
      'subtitle': b.subtitle ?? '',
      'authors': b.authors.join(', '),
      if (audio) 'narrators': b.narrators.join(', '),
      for (final role in comic ? creditRoles : const ['translator'])
        role: (b.credits[role] ?? const []).join(', '),
      'series': b.series.firstOrNull?.label ?? '',
      if (comic) 'arcs': b.arcs.map((a) => a.name).join(', '),
      'publisher': b.publisher ?? '',
      'edition': b.edition ?? '',
      'tags': b.tags.join(', '),
      'published': b.published ?? '',
      'isbn': b.isbn ?? '',
      'language': b.language ?? '',
      if (audio) 'abridgement': b.abridgement ?? '',
      // Seitenzahl und Dauer kommen aus der Datei; die Quelle füllt nur die Lücke
      if (!audio && b.pageCount == null) 'page_count': '',
      if (audio && (b.durationMs ?? 0) == 0) 'duration': '',
      'description': b.description ?? '',
    },
  );
}

/// Handlungsbögen eines Treffers; die Stelle im Bogen kennt die Quelle nicht,
/// eine schon eingetragene bleibt deshalb
List<SeriesRef> arcsFromHit(MetadataResult r, List<SeriesRef> current) => [
  for (final name in r.arcs)
    SeriesRef(
      name,
      current
          .where((a) => a.name.toLowerCase() == name.toLowerCase())
          .firstOrNull
          ?.number,
    ),
];

/// Übernommene Felder als Änderung für den Server. Eine übernommene Reihe ersetzt
/// die Hauptreihe; weitere Reihen aus [series] bleiben.
BookEdit editFromHit(
  MetadataResult r,
  Set<String> fields, {
  required List<SeriesRef> series,
  required List<SeriesRef> arcs,
  required List<String> tags,
}) {
  T? take<T>(String field, T? value) => fields.contains(field) ? value : null;
  List<String>? list(String field, List<String>? names) =>
      names == null || names.isEmpty ? null : take(field, names);
  final credits = {
    for (final role in creditRoles) role: ?list(role, r.credits[role]),
  };
  return BookEdit(
    title: take('title', r.title),
    subtitle: take('subtitle', r.subtitle),
    authors: list('authors', r.authors),
    narrators: list('narrators', r.narrators),
    credits: credits.isEmpty ? null : credits,
    series: r.series == null
        ? null
        : take('series', [r.series!, ...series.skip(1)]),
    arcs: r.arcs.isEmpty ? null : take('arcs', arcsFromHit(r, arcs)),
    publisher: take('publisher', r.publisher),
    edition: take('edition', r.edition),
    tags: r.tags.isEmpty ? null : take('tags', mergeTags(tags, r.tags)),
    published: take('published', r.published),
    isbn: take('isbn', r.isbn),
    language: take('language', r.language),
    abridgement: take('abridgement', r.abridgement),
    pageCount: take('page_count', r.pageCount),
    durationMs: take('duration', r.durationMs),
    description: take('description', r.description),
    coverUrl: take('cover', r.coverUrl),
    coverUrls: r.coverUrls,
  );
}
