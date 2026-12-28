import '../core/models.dart';
import '../core/repository.dart';

/// Nummer mit Trennzeichen am Anfang; „1984“ oder „2001: …“ bleiben stehen
final _numbering = RegExp(r'^\s*[(\[]?(\d{1,4})[)\]]?\s*[-–—_./)\]]+\s*');

/// Was über ein Buch schon bekannt ist; Grundlage für „passt zu … %“.
/// Dieselben Regeln zählt der Server beim automatischen Abgleich.
class MatchTarget {
  const MatchTarget({
    required this.title,
    this.authors = const [],
    this.isbn,
    this.published,
    this.number,
    this.series,
    this.audiobook = false,
    this.comic = false,
  });

  MatchTarget.of(BookDetail b)
    : title = b.title,
      authors = b.authors,
      isbn = b.isbn,
      published = b.published,
      number = b.series.firstOrNull?.number,
      series = b.series.firstOrNull?.name,
      audiobook = b.kind.isAudio,
      comic = b.kind == BookKind.comic;

  final String title;
  final List<String> authors;
  final String? isbn;
  final String? published;

  /// Band in der Hauptreihe; Comic Vine sucht damit das passende Heft
  final double? number;

  /// Hauptreihe; bei Comics zählen Reihe und Heft statt des Autors
  final String? series;
  final bool comic;

  /// Hörbuch: Audible passt. Sonst beschreibt Audible die Hörbuch-Ausgabe
  /// (anderer Verlag, anderes Datum) und ist deshalb anfangs abgewählt.
  final bool audiobook;

  /// Quellen, die für dieses Buch anfangs abgewählt sind
  Set<String> get offByDefault => audiobook ? const {} : const {'audible'};

  /// Titel ohne vorangestellte Nummer („005 - “, „01/“, „3. “); sie stammt meist aus
  /// dem Dateinamen und verdirbt Suche und Vergleich
  String get searchTitle {
    final stripped = title.replaceFirst(_numbering, '');
    return stripped.isEmpty ? title : stripped;
  }

  /// Nummer vor dem Titel („005 - …“ → 5)
  double? get prefixNumber => switch (_numbering.firstMatch(title)) {
    final m? when title.length > m.end => double.tryParse(m.group(1)!),
    _ => null,
  };

  /// Comics: Reihe (sonst Titel) und Heftnummer passen zum Treffer
  bool issueMatches(SeriesRef? hit) {
    final want = number ?? prefixNumber;
    return hit != null &&
        want != null &&
        hit.number == want &&
        _letters(hit.name) == _letters(series ?? searchTitle);
  }

  /// Suchtext für die Quellen: Titel und erster Autor
  String get query => [searchTitle, ?authors.firstOrNull].join(' ').trim();
}

/// Ein Treffer über alle Quellen: gleiche Ausgaben (gleiche ISBN oder gleicher Titel,
/// Autor und Jahr) sind zusammengefasst, fehlende Angaben aus den anderen Quellen ergänzt.
class MatchHit {
  MatchHit(this.result, this.sources, this.editions, this.score);

  final MetadataResult result;

  /// Kennungen der Quellen, z. B. `open_library`, in fester Reihenfolge
  final List<String> sources;

  /// Wie viele Einträge hier zusammengefasst sind
  final int editions;

  /// 0–100
  final int score;
}

String _letters(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

String _isbn(String? s) =>
    (s ?? '').replaceAll(RegExp('[^0-9Xx]'), '').toUpperCase();

String? _year(String? s) => RegExp(r'\d{4}').firstMatch(s ?? '')?.group(0);

/// Open Library liefert dreistellige Sprachkürzel („ger“); die Bücher nutzen zweistellige
const _languages = {
  'ger': 'de',
  'deu': 'de',
  'eng': 'en',
  'fre': 'fr',
  'fra': 'fr',
  'spa': 'es',
  'ita': 'it',
  'dut': 'nl',
  'nld': 'nl',
  'por': 'pt',
  'pol': 'pl',
  'swe': 'sv',
  'dan': 'da',
  'nor': 'no',
  'fin': 'fi',
  'cze': 'cs',
  'ces': 'cs',
  'rus': 'ru',
  'jpn': 'ja',
  'chi': 'zh',
  'zho': 'zh',
  'tur': 'tr',
  'gre': 'el',
  'ell': 'el',
  'hun': 'hu',
  'lat': 'la',
};

String? normalizeLanguage(String? code) {
  final c = code?.trim().toLowerCase();
  if (c == null || c.isEmpty) return null;
  return _languages[c] ?? c;
}

Set<String> _words(String s) =>
    _letters(s).split(' ').where((w) => w.length > 1).toSet();

/// Nachname bzw. letztes Wort, damit „Fontane, Theodor“ und „Theodor Fontane“ passen
Set<String> _surnames(List<String> people) => {
  for (final p in people)
    if (p.contains(','))
      _letters(p.split(',').first)
    else if (_letters(p).split(' ').lastOrNull case final last?)
      last,
}..remove('');

/// Wie gut ein Treffer zum Buch passt. Gleiche ISBN ist fast sicher; sonst zählen Titel
/// (bis 60), Autor (30; Comics: Reihe und Heft), Jahr (10) und die Nummer vor dem Titel
/// als Band (5), höchstens 95.
int matchScore(MatchTarget target, MetadataResult r) {
  final title = _letters(target.searchTitle), other = _letters(r.title);
  final titleScore = title.isEmpty || other.isEmpty
      ? 0.0
      : title == other
      ? 60.0
      : other.startsWith(title) || title.startsWith(other)
      ? 48.0
      : () {
          final a = _words(title), b = _words(other);
          return 50.0 * a.intersection(b).length / a.union(b).length;
        }();
  final author =
      _surnames(target.authors).intersection(_surnames(r.authors)).isNotEmpty ||
      (target.comic && target.issueMatches(r.series));
  final year =
      _year(target.published) != null &&
      _year(target.published) == _year(r.published);
  final sameIsbn =
      _isbn(target.isbn).isNotEmpty && _isbn(target.isbn) == _isbn(r.isbn);
  if (sameIsbn) {
    return 90 + (titleScore >= 48 ? 6 : 0) + (author ? 4 : 0);
  }
  final band =
      target.prefixNumber != null && target.prefixNumber == r.series?.number;
  final score =
      titleScore + (author ? 30 : 0) + (year ? 10 : 0) + (band ? 5 : 0);
  return score.round().clamp(0, 95);
}

/// So viele weitere Cover nimmt der Server neben dem gewählten an
const _maxOtherCovers = 6;

/// Zusammenführen: gleiche Ausgaben zu einem Treffer, beste Übereinstimmung zuerst.
List<MatchHit> mergeHits(
  MatchTarget target,
  List<(String, List<MetadataResult>)> perSource,
) {
  String key(MetadataResult r) => _isbn(r.isbn).isNotEmpty
      ? 'isbn:${_isbn(r.isbn)}'
      : 'tay:${_letters(r.title)}|${_surnames(r.authors).join(',')}|${_year(r.published)}';
  final groups = <String, List<MetadataResult>>{};
  for (final (_, results) in perSource) {
    for (final r in results) {
      (groups[key(r)] ??= []).add(r);
    }
  }
  int filled(MetadataResult r) => [
    r.coverUrl,
    r.publisher,
    r.description,
    r.isbn,
    r.published,
    r.language,
  ].where((v) => v != null && v.isNotEmpty).length;
  final order = [for (final (p, _) in perSource) p];
  final hits = [
    for (final group in groups.values)
      () {
        final sorted = [...group]
          ..sort((a, b) => filled(b).compareTo(filled(a)));
        String? first(String? Function(MetadataResult) f) => sorted
            .map(f)
            .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
        final best = sorted.first;
        List<String> firstList(List<String> Function(MetadataResult) f) =>
            sorted
                .map(f)
                .firstWhere((a) => a.isNotEmpty, orElse: () => const []);
        final cover = first((r) => r.coverUrl);
        final merged = MetadataResult(
          provider: best.provider,
          title: best.title,
          subtitle: first((r) => r.subtitle),
          authors: firstList((r) => r.authors),
          narrators: firstList((r) => r.narrators),
          credits: {
            for (final role in creditRoles)
              if (firstList((r) => r.credits[role] ?? const [])
                  case final people when people.isNotEmpty)
                role: people,
          },
          arcs: firstList((r) => r.arcs),
          tags: firstList((r) => r.tags),
          publisher: first((r) => r.publisher),
          edition: first((r) => r.edition),
          abridgement: first((r) => r.abridgement),
          series: sorted.map((r) => r.series).nonNulls.firstOrNull,
          description: first((r) => r.description),
          published: first((r) => r.published),
          isbn: first((r) => r.isbn),
          language: normalizeLanguage(first((r) => r.language)),
          pageCount: sorted.map((r) => r.pageCount).nonNulls.firstOrNull,
          durationMs: sorted.map((r) => r.durationMs).nonNulls.firstOrNull,
          coverUrl: cover,
          // Dasselbe Buch bei den anderen Quellen: Der Server speichert das größte Cover
          coverUrls: {
            for (final r in sorted) ...r.covers,
          }.where((url) => url != cover).take(_maxOtherCovers).toList(),
          issueCount: sorted.map((r) => r.issueCount).nonNulls.firstOrNull,
          detail: sorted.map((r) => r.detail).nonNulls.firstOrNull,
        );
        return MatchHit(
          merged,
          [
            for (final p in order)
              if (group.any((r) => r.provider == p)) p,
          ],
          group.length,
          matchScore(target, merged),
        );
      }(),
  ];
  // Gleich gut passend: der Treffer mit mehr Angaben (Cover, Sprecher, Genres …) zuerst
  int rich(MatchHit h) {
    final r = h.result;
    return filled(r) +
        [r.narrators, r.tags, r.authors].where((l) => l.isNotEmpty).length +
        (r.series == null ? 0 : 1);
  }

  return hits..sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : rich(b).compareTo(rich(a));
  });
}

/// Vorhandene Genres bleiben, neue kommen dazu (Groß-/Kleinschreibung egal)
List<String> mergeTags(List<String> current, List<String> offered) => [
  ...current,
  for (final t in offered)
    if (!current.any((c) => c.toLowerCase() == t.toLowerCase())) t,
];

/// Ergebnis über alle Quellen; [failed]: Quellen, die nicht geantwortet haben
typedef MatchSearch = ({List<MatchHit> hits, Set<String> failed});

/// Der Treffer mit dem, was seine Quelle erst auf Nachfrage nennt (Comic Vine: Zeichner
/// und Handlungsbögen des Hefts; Hardcover: den Verlag). Gibt es nichts mehr zu fragen
/// oder keine Antwort (Limit, Störung), bleibt er, wie er ist.
Future<MatchHit> detailedHit(Repository repo, MatchHit hit) async {
  if (hit.result.openDetail == null) return hit;
  try {
    final full = await repo.metadataDetails(hit.result);
    return MatchHit(full, hit.sources, hit.editions, hit.score);
  } catch (_) {
    return hit;
  }
}

/// Fragt alle gewählten Quellen gleichzeitig. Fällt eine aus, zählen die übrigen;
/// erst wenn alle scheitern, gibt es den Fehler der ersten. Sucht [query] nach dem
/// Buch selbst (Titel + Autor), bekommen die Quellen Titel und Autor getrennt.
Future<MatchSearch> searchAll(
  Repository repo,
  MatchTarget target,
  String query,
  List<String> providers,
) async {
  Object? error;
  final failed = <String>{};
  final ownBook = query == target.query;
  final perSource = await Future.wait([
    for (final p in providers)
      repo
          .searchMetadata(
            p,
            query,
            title: ownBook ? target.searchTitle : null,
            author: ownBook ? target.authors.firstOrNull : null,
            number: ownBook ? target.number : null,
          )
          .then((r) => (p, r))
          .catchError((Object e) {
            error ??= e;
            failed.add(p);
            return (p, <MetadataResult>[]);
          }),
  ]);
  // Nur ein Fehler, wenn keine Quelle geantwortet hat; „nichts gefunden“ ist keiner
  if (failed.length == providers.length && error != null) throw error!;
  return (hits: mergeHits(target, perSource), failed: failed);
}
