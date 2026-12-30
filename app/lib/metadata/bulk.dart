import '../core/models.dart';
import '../core/repository.dart';
import 'match_fields.dart' show lockableOf;

/// Was mit den Genres passiert
enum TagMode { add, remove, replace }

/// Was mit der Bandnummer der Hauptreihe passiert
enum NumberMode { keep, sequential, clear }

/// Textfelder der Sammelbearbeitung (Schlüssel wie beim Server)
const bulkTexts = [
  'subtitle',
  'language',
  'published',
  'isbn',
  'publisher',
  'edition',
  'abridgement',
  'description',
];

/// Namenslisten der Sammelbearbeitung; `translator` ist eine Rolle der Mitwirkenden
const bulkLists = ['authors', 'narrators', 'translator'];

/// Fassung und Sprecher gibt es nur bei Titeln zum Hören
bool bulkApplies(BookDetail b, String key) =>
    (key != 'abridgement' && key != 'narrators') || b.kind.isAudio;

String bulkText(BookDetail b, String key) =>
    switch (key) {
      'subtitle' => b.subtitle,
      'language' => b.language,
      'published' => b.published,
      'isbn' => b.isbn,
      'publisher' => b.publisher,
      'edition' => b.edition,
      'abridgement' => b.abridgement,
      'description' => b.description,
      _ => throw ArgumentError(key),
    } ??
    '';

List<String> bulkList(BookDetail b, String key) => switch (key) {
  'authors' => b.authors,
  'narrators' => b.narrators,
  _ => b.credits[key] ?? const [],
};

/// Geänderte Felder der Sammelbearbeitung; was fehlt, bleibt, wie es ist.
class BulkFields {
  const BulkFields({
    this.texts = const {},
    this.lists = const {},
    this.locks = const {},
    this.series,
    this.numbers = NumberMode.keep,
    this.startAt = 1,
    this.tagMode,
    this.tags = const [],
    this.tagReplacement = '',
  });

  /// Neuer Wert je Textfeld ([bulkTexts]); leer = löschen
  final Map<String, String> texts;

  /// Neue Namen je Liste ([bulkLists]); leer = löschen
  final Map<String, List<String>> lists;

  /// Schloss je Angabe: `true` bei allen sperren, `false` bei allen öffnen
  final Map<String, bool> locks;

  /// Name der Hauptreihe; leer = keine Reihe
  final String? series;
  final NumberMode numbers;
  final double startAt;
  final TagMode? tagMode;

  /// Bei [TagMode.replace] die Genres, die ersetzt werden
  final List<String> tags;
  final String tagReplacement;
}

/// Eine sichtbare Änderung für die Vorschau
typedef Change = ({String field, String before, String after});

/// Geplante Änderung an einem Buch
class Planned {
  Planned(this.book, this.edit, this.changes);
  final BookDetail book;
  final BookEdit edit;
  final List<Change> changes;
}

String _list(List<String> v) => v.join(', ');

bool _sameList(List<String> a, List<String> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

String _seriesText(List<SeriesRef> s) => s.map((e) => e.label).join(', ');

bool _sameSeries(List<SeriesRef> a, List<SeriesRef> b) =>
    _seriesText(a) == _seriesText(b);

/// Änderungen für alle Bücher in der gegebenen Reihenfolge; Bücher ohne Änderung fallen weg.
/// Die Feldnamen der Änderungen sind die Schlüssel der Felder (`authors`, `series` …).
List<Planned> planBulk(List<BookDetail> books, BulkFields f) => [
  for (final (i, b) in books.indexed)
    if (_bulkOne(b, f, i) case final p?) p,
];

Planned? _bulkOne(BookDetail b, BulkFields f, int position) {
  final changes = <Change>[];
  final texts = <String, String>{};
  final lists = <String, List<String>>{};
  List<String>? tags;
  List<SeriesRef>? series;
  Set<String>? locked;

  for (final MapEntry(:key, :value) in f.texts.entries) {
    final before = bulkText(b, key);
    if (bulkApplies(b, key) && value != before) {
      texts[key] = value;
      changes.add((field: key, before: before, after: value));
    }
  }
  for (final MapEntry(:key, :value) in f.lists.entries) {
    final before = bulkList(b, key);
    if (bulkApplies(b, key) && !_sameList(value, before)) {
      lists[key] = value;
      changes.add((field: key, before: _list(before), after: _list(value)));
    }
  }
  final main = b.series.firstOrNull;
  final name = f.series ?? main?.name;
  if (f.series != null || f.numbers != NumberMode.keep) {
    final List<SeriesRef> next;
    if (name == null || name.trim().isEmpty) {
      next = f.series != null ? const [] : b.series;
    } else {
      final number = switch (f.numbers) {
        NumberMode.sequential => f.startAt + position,
        NumberMode.clear => null,
        NumberMode.keep =>
          main != null && main.name.toLowerCase() == name.toLowerCase()
              ? main.number
              : null,
      };
      next = [SeriesRef(name.trim(), number), ...b.series.skip(1)];
    }
    if (!_sameSeries(next, b.series)) {
      series = next;
      changes.add((
        field: 'series',
        before: _seriesText(b.series),
        after: _seriesText(next),
      ));
    }
  }
  if (f.tagMode case final mode?) {
    bool same(String a, String b) => a.toLowerCase() == b.toLowerCase();
    final wanted = f.tags.where((t) => t.trim().isNotEmpty).toList();
    final next = switch (mode) {
      TagMode.add => [
        ...b.tags,
        for (final t in wanted)
          if (!b.tags.any((x) => same(x, t))) t,
      ],
      TagMode.remove => [
        for (final t in b.tags)
          if (!wanted.any((x) => same(x, t))) t,
      ],
      TagMode.replace => () {
        final out = <String>[];
        for (final t in b.tags) {
          final v = wanted.any((x) => same(x, t)) ? f.tagReplacement.trim() : t;
          if (v.isNotEmpty && !out.any((x) => same(x, v))) out.add(v);
        }
        return out;
      }(),
    };
    if (!_sameList(next, b.tags)) {
      tags = next;
      changes.add((field: 'tags', before: _list(b.tags), after: _list(next)));
    }
  }
  if (f.locks.isNotEmpty) {
    // Nur Schlösser, die es bei diesem Buch gibt (Fassung z. B. nur beim Hören)
    final lockable = lockableOf(b);
    final wanted = {
      for (final k in b.lockedFields)
        if (f.locks[k] != false) k,
      for (final MapEntry(:key, :value) in f.locks.entries)
        if (value && lockable.contains(key)) key,
    };
    if (wanted.length != b.lockedFields.length ||
        !wanted.containsAll(b.lockedFields)) {
      locked = wanted;
      changes.add((
        field: 'locks',
        before: (b.lockedFields.toList()..sort()).join(', '),
        after: (wanted.toList()..sort()).join(', '),
      ));
    }
  }
  if (changes.isEmpty) return null;
  return Planned(
    b,
    BookEdit(
      subtitle: texts['subtitle'],
      language: texts['language'],
      published: texts['published'],
      isbn: texts['isbn'],
      publisher: texts['publisher'],
      edition: texts['edition'],
      abridgement: texts['abridgement'],
      description: texts['description'],
      authors: lists['authors'],
      narrators: lists['narrators'],
      credits: switch (lists['translator']) {
        final t? => {'translator': t},
        null => null,
      },
      series: series,
      tags: tags,
      lockedFields: locked,
    ),
    changes,
  );
}

/// Schlösser für alle Bücher auf [locks] setzen; Bücher, bei denen das schon so ist, fallen weg.
List<Planned> planLocks(
  List<BookDetail> books,
  Set<String> Function(BookDetail) locks,
) => [
  for (final b in books)
    if (locks(b) case final wanted
        when wanted.length != b.lockedFields.length ||
            !wanted.containsAll(b.lockedFields))
      Planned(b, BookEdit(lockedFields: wanted), const []),
];

/// Felder für „Suchen und ersetzen“
enum ReplaceField { title, authors, series, tags, narrators }

/// Ersetzt in einem Feld aller Bücher. [whole]: nur wenn der ganze Eintrag passt
/// (bei Listen: ein einzelner Autor bzw. ein einzelnes Genre).
List<Planned> planReplace(
  List<BookDetail> books, {
  required ReplaceField field,
  required String find,
  required String replace,
  bool whole = true,
  bool caseSensitive = false,
}) {
  if (find.isEmpty) return const [];
  final pattern = RegExp(
    whole ? '^${RegExp.escape(find)}\$' : RegExp.escape(find),
    caseSensitive: caseSensitive,
  );
  String apply(String v) => v.replaceAll(pattern, replace).trim();
  List<String> applyAll(List<String> v) => [
    for (final x in v)
      if (apply(x) case final y when y.isNotEmpty) y,
  ];
  final out = <Planned>[];
  for (final b in books) {
    switch (field) {
      case ReplaceField.title:
        final next = apply(b.title);
        if (next != b.title && next.isNotEmpty) {
          out.add(
            Planned(b, BookEdit(title: next), [
              (field: 'title', before: b.title, after: next),
            ]),
          );
        }
      case ReplaceField.authors || ReplaceField.tags || ReplaceField.narrators:
        final before = switch (field) {
          ReplaceField.authors => b.authors,
          ReplaceField.tags => b.tags,
          _ => b.narrators,
        };
        final next = applyAll(before);
        if (!_sameList(next, before)) {
          out.add(
            Planned(
              b,
              BookEdit(
                authors: field == ReplaceField.authors ? next : null,
                tags: field == ReplaceField.tags ? next : null,
                narrators: field == ReplaceField.narrators ? next : null,
              ),
              [(field: field.name, before: _list(before), after: _list(next))],
            ),
          );
        }
      case ReplaceField.series:
        final next = [
          for (final s in b.series)
            if (apply(s.name) case final n when n.isNotEmpty)
              SeriesRef(n, s.number),
        ];
        if (!_sameSeries(next, b.series)) {
          out.add(
            Planned(b, BookEdit(series: next), [
              (
                field: 'series',
                before: _seriesText(b.series),
                after: _seriesText(next),
              ),
            ]),
          );
        }
    }
  }
  return out;
}

/// Gemeinsamer Wert aller Bücher oder `null`, wenn sie sich unterscheiden („Gemischt“)
String? common(Iterable<BookDetail> books, String Function(BookDetail) value) {
  final values = books.map(value).toSet();
  return values.length == 1 ? values.single : null;
}
