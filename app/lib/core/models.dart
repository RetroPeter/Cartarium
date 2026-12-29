/// Datentypen der Server-Schnittstelle (/api/v1). Nur lesen, was die App braucht.
library;

typedef Json = Map<String, dynamic>;

List<String> _strings(Object? v) => [
  for (final s in (v as List? ?? const [])) s as String,
];
double? _double(Object? v) => (v as num?)?.toDouble();

/// Rolle → Namen, z. B. `translator` → [„Tina Muster“]
Map<String, List<String>> _credits(Object? v) => {
  for (final e in (v as Json? ?? const {}).entries) e.key: _strings(e.value),
};

/// Weitere Mitwirkende neben Autoren und Sprechern, in der Reihenfolge der Anzeige.
/// Die Namen sind die Schlüssel des Servers. Übersetzer gibt es bei allen Büchern,
/// die übrigen Rollen nur bei Comics.
const creditRoles = [
  'translator',
  'penciller',
  'inker',
  'colorist',
  'letterer',
  'cover_artist',
  'editor',
];

enum BookKind {
  ebook,
  comic,
  audiobook,

  /// Hörspiel: wird gehört wie ein Hörbuch, hat aber einen eigenen Bereich
  audiodrama;

  /// Wird gehört statt gelesen
  bool get isAudio => this == audiobook || this == audiodrama;

  static BookKind parse(String s) =>
      values.firstWhere((k) => k.name == s, orElse: () => ebook);
}

/// Was in einer Bibliothek als ein Titel zum Hören zählt
enum AudioUnit {
  /// Alle Dateien eines Ordners zusammen (Kapitel, CDs)
  folder,

  /// Jede Datei für sich (einzelne Folgen)
  file,
}

enum ReadStatus {
  unread,
  reading,
  read;

  static ReadStatus? parse(String? s) =>
      s == null ? null : values.where((v) => v.name == s).firstOrNull;
}

/// Reihenfolge wie im Menü; entspricht `sort` von GET /books
enum BookSort {
  title,
  author,
  series,
  added,
  published,
  recent,
  progress,
  rating,
  length,

  /// Nur für „Zufälliges Buch“, nicht im Sortiermenü
  random,
}

class SystemInfo {
  SystemInfo.fromJson(Json j)
    : id = j['id'] as String?,
      version = j['version'] as String,
      setupRequired = j['setup_required'] as bool,
      oidcEnabled = j['oidc_enabled'] as bool,
      oidcLabel = j['oidc_button_label'] as String?;

  /// Feste Nummer des Servers, unter jeder Adresse gleich; fehlt vor 1.6.0
  final String? id;
  final String version;
  final bool setupRequired;
  final bool oidcEnabled;
  final String? oidcLabel;
}

class User {
  User.fromJson(Json j)
    : id = j['id'] as int,
      username = j['username'] as String,
      displayName = j['display_name'] as String,
      isAdmin = j['is_admin'] as bool,
      canUpload = j['can_upload'] as bool,
      canEdit = j['can_edit'] as bool,
      canChangePassword = j['can_change_password'] as bool? ?? true,
      libraryIds = [for (final i in j['library_ids'] as List) i as int],
      email = j['email'] as String?,
      blockedTags = _strings(j['blocked_tags']),
      offlineMaxDays = j['offline_max_days'] as int? ?? 0;

  Json toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'is_admin': isAdmin,
    'can_upload': canUpload,
    'can_edit': canEdit,
    'can_change_password': canChangePassword,
    'library_ids': libraryIds,
    'email': email,
    'blocked_tags': blockedTags,
    'offline_max_days': offlineMaxDays,
  };

  final int id;
  final String username;
  final String displayName;
  final bool isAdmin;
  final bool canUpload;
  final bool canEdit;

  /// Darf sein Passwort selbst ändern (Admins immer)
  final bool canChangePassword;
  final List<int> libraryIds;
  final String? email;

  /// Genres, die dieser Benutzer nicht sieht (vom Admin gesperrt)
  final List<String> blockedTags;

  /// Tage ohne Serverkontakt, nach denen offline gespeicherte Bücher gelöscht werden; 0 = nie
  final int offlineMaxDays;
}

class Page<T> {
  Page.fromJson(Json j, T Function(Json) item)
    : items = [for (final i in j['items'] as List) item(i as Json)],
      nextCursor = j['next_cursor'] as String?;

  final List<T> items;
  final String? nextCursor;
}

class Book {
  Book.fromJson(Json j)
    : id = j['id'] as int,
      libraryId = j['library_id'] as int,
      kind = BookKind.parse(j['kind'] as String),
      title = j['title'] as String,
      authors = _strings(j['authors']),
      series = j['series'] as String?,
      seriesIndex = _double(j['series_index']),
      hasCover = j['has_cover'] as bool,
      addedAt = j['added_at'] as int,
      status = ReadStatus.parse(j['status'] as String?),
      percent = _double(j['percent']),
      seriesCount = j['series_count'] as int?,
      seriesRead = j['series_read'] as int?;

  final int id;
  final int libraryId;
  final BookKind kind;
  final String title;
  final List<String> authors;
  final String? series;
  final double? seriesIndex;
  final bool hasCover;
  final int addedAt;
  final ReadStatus? status;
  final double? percent;

  /// Zusammengefasste Reihe: so viele Bände stehen hinter diesem Buch
  final int? seriesCount;

  /// Davon ganz gelesen
  final int? seriesRead;

  String get authorLine => authors.join(', ');

  /// Steht für eine zusammengefasste Reihe (mehrere Bände)
  bool get isCollapsedSeries => (seriesCount ?? 0) > 1 && series != null;

  /// Eine zusammengefasste Reihe heißt wie die Reihe, nicht wie ihr erster Band
  String get shownTitle => isCollapsedSeries ? series! : title;

  /// Gelesen: bei einer zusammengefassten Reihe erst, wenn alle Bände gelesen sind
  bool get shownRead =>
      isCollapsedSeries ? seriesRead == seriesCount : status == ReadStatus.read;

  /// Fortschritt von 0 bis 1: bei einer zusammengefassten Reihe der Anteil ganz gelesener Bände
  double get shownProgress => isCollapsedSeries
      ? (seriesRead ?? 0) / seriesCount!
      : (percent ?? 0) / 100;

  /// Nummer in der Reihe. Steht das Buch für eine zusammengefasste Reihe (mehrere
  /// Bände), hat es keine.
  String? get seriesNumber => seriesIndex == null || (seriesCount ?? 0) > 1
      ? null
      : formatNumber(seriesIndex!);
}

class Progress {
  Progress.fromJson(Json j)
    : status = ReadStatus.parse(j['status'] as String) ?? ReadStatus.unread,
      percent = _double(j['percent']) ?? 0,
      locator = j['locator'] as String?,
      updatedAt = j['updated_at'] as int? ?? 0;

  const Progress(this.status, this.percent, this.locator, this.updatedAt);

  final ReadStatus status;
  final double percent;
  final String? locator;

  /// Sekunden seit 1970; entscheidet, welcher Stand neuer ist
  final int updatedAt;

  Json toJson() => {
    'status': status.name,
    'percent': percent,
    'locator': locator,
    'updated_at': updatedAt,
  };
}

class BookFile {
  BookFile.fromJson(Json j)
    : position = j['position'] as int,
      format = j['format'] as String,
      size = j['size'] as int,
      durationMs = j['duration_ms'] as int?,
      path = j['path'] as String?,
      disc = j['disc'] as String?,
      chapters = [
        for (final c in j['chapters'] as List? ?? const [])
          (
            start: Duration(milliseconds: (c as Json)['start_ms'] as int),
            title: c['title'] as String,
          ),
      ];

  final int position;
  final String format;
  final int size;
  final int? durationMs;

  /// Pfad auf dem Server; nur für Admins geliefert
  final String? path;

  /// CD-Ordner, in dem die Datei liegt („CD1“)
  final String? disc;

  /// Kapitel innerhalb der Datei (M4B); leer, wenn sie keine hat
  final List<({Duration start, String title})> chapters;
}

/// Zugehörigkeit zu einer Reihe, z. B. „Scheibenwelt“ Nr. 8.
class SeriesRef {
  const SeriesRef(this.name, this.number);

  SeriesRef.fromJson(Json j)
    : name = j['name'] as String,
      number = _double(j['number']);

  final String name;
  final double? number;

  Json toJson() => {'name': name, 'number': number};

  /// „Scheibenwelt 8“, Nummern ohne unnötiges „,0“
  String get label => number == null ? name : '$name ${formatNumber(number!)}';
}

String formatNumber(double n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

class BookDetail {
  BookDetail.fromJson(Json j)
    : raw = j,
      id = j['id'] as int,
      libraryId = j['library_id'] as int,
      kind = BookKind.parse(j['kind'] as String),
      title = j['title'] as String,
      subtitle = j['subtitle'] as String?,
      edition = j['edition'] as String?,
      abridgement = j['abridgement'] as String?,
      description = j['description'] as String?,
      language = j['language'] as String?,
      published = j['published'] as String?,
      isbn = j['isbn'] as String?,
      publisher = j['publisher'] as String?,
      series = [
        for (final s in j['series'] as List) SeriesRef.fromJson(s as Json),
      ],
      seriesIds = [
        for (final id in j['series_ids'] as List? ?? const []) id as int,
      ],
      arcs = [
        for (final a in j['arcs'] as List? ?? const [])
          SeriesRef.fromJson(a as Json),
      ],
      arcIds = [for (final id in j['arc_ids'] as List? ?? const []) id as int],
      credits = _credits(j['credits']),
      onWishlist = j['on_wishlist'] == true,
      lockedFields = {
        for (final f in j['locked_fields'] as List? ?? const []) f as String,
      },
      tags = _strings(j['tags']),
      hasCover = j['has_cover'] as bool,
      durationMs = j['duration_ms'] as int?,
      pageCount = j['page_count'] as int?,
      addedAt = j['added_at'] as int,
      updatedAt = j['updated_at'] as int,
      authors = _strings(j['authors']),
      narrators = _strings(j['narrators']),
      files = [
        for (final f in j['files'] as List) BookFile.fromJson(f as Json),
      ],
      progress = j['progress'] == null
          ? null
          : Progress.fromJson(j['progress'] as Json);

  /// Antwort des Servers, so wie sie offline gespeichert wird
  final Json raw;
  final int id;
  final int libraryId;
  final BookKind kind;
  final String title;
  final String? subtitle;

  /// Auflage oder Ausgabe, z. B. „2. Auflage“
  final String? edition;

  /// `abridged` oder `unabridged` (Titel zum Hören); `null` = unbekannt
  final String? abridgement;
  final String? description;
  final String? language;
  final String? published;
  final String? isbn;
  final String? publisher;
  final List<SeriesRef> series;

  /// Kennungen der Reihen in derselben Reihenfolge
  final List<int> seriesIds;

  /// Handlungsbögen (Comics) mit der Stelle des Hefts im Bogen, und ihre Kennungen
  final List<SeriesRef> arcs;
  final List<int> arcIds;

  /// Weitere Mitwirkende je Rolle aus [creditRoles]; nur besetzte Rollen
  final Map<String, List<String>> credits;

  /// Auf der eigenen Merkliste
  final bool onWishlist;

  /// Einzeln gesperrte Felder (`title`, `authors`, …, `cover`)
  final Set<String> lockedFields;
  final List<String> tags;
  final bool hasCover;
  final int? durationMs;
  final int? pageCount;
  final int addedAt;
  final int updatedAt;
  final List<String> authors;
  final List<String> narrators;
  final List<BookFile> files;
  final Progress? progress;

  String get authorLine => authors.join(', ');
  String? get format => files.isEmpty ? null : files.first.format.toUpperCase();
}

/// Autor, Reihe oder Genre mit Anzahl der Bücher
/// Übersichten des Servers; der Name ist zugleich der Pfad (GET /authors …)
enum Catalog { authors, series, tags }

class CatalogEntry {
  CatalogEntry.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      bookCount = j['book_count'] as int,
      coverBookId = j['cover_book_id'] as int,
      hasCover = j['has_cover'] as bool;

  final int id;
  final String name;
  final int bookCount;

  /// Buch, dessen Cover für den Eintrag steht (bei Reihen der erste Band)
  final int coverBookId;
  final bool hasCover;
}

class DuplicateGroup {
  DuplicateGroup.fromJson(Json j)
    : reason = j['reason'] as String,
      bookIds = [for (final i in j['book_ids'] as List) i as int];

  final String reason;
  final List<int> bookIds;
}

class Library {
  Library.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      paths = _strings(j['paths']),
      kind = switch (j['kind']) {
        final String k => BookKind.parse(k),
        _ => null,
      },
      audioKind = j['audio_kind'] == 'audiodrama'
          ? BookKind.audiodrama
          : BookKind.audiobook,
      audioUnit = j['audio_unit'] == 'file' ? AudioUnit.file : AudioUnit.folder,
      bookCount = j['book_count'] as int,
      audioCount = j['audio_count'] as int?,
      scanning = j['scanning'] as bool,
      waiting = j['waiting'] == true;

  final int id;
  final String name;
  final List<String> paths;

  /// Beim Anlegen gewählt; `null` bei Bibliotheken von vor 1.6.3, bis der Admin sie festlegt
  final BookKind? kind;

  /// Wozu die Audiodateien zählen (Hörbuch oder Hörspiel) und was dabei ein Titel ist
  final BookKind audioKind;
  final AudioUnit audioUnit;
  final int bookCount;

  /// Davon Titel zum Hören; fehlt bei Servern vor 1.6.0
  final int? audioCount;
  final bool scanning;

  bool get busy => scanning || waiting;

  /// Wartet, bis die Scans der anderen Bibliotheken durch sind (immer nur einer zur Zeit)
  final bool waiting;
}

class Shelf {
  Shelf.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      smart = j['rules'] != null,
      bookCount = j['book_count'] as int?,
      hasBook = j['has_book'] == true;

  final int id;
  final String name;
  final bool smart;
  final int? bookCount;

  /// Nur bei `shelves(bookId:)`: das Buch liegt in diesem Regal
  final bool hasBook;
}

class MissingBook {
  MissingBook.fromJson(Json j)
    : id = j['id'] as int,
      title = j['title'] as String,
      path = j['path'] as String?;

  final int id;
  final String title;
  final String? path;
}

class MissingBooks {
  MissingBooks.fromJson(Json j)
    : unacknowledged = j['unacknowledged'] as int,
      items = [
        for (final i in j['items'] as List) MissingBook.fromJson(i as Json),
      ];

  final int unacknowledged;
  final List<MissingBook> items;
}

class LibraryStats {
  LibraryStats.fromJson(Json j)
    : books = j['books'] as int,
      ebooks = j['ebooks'] as int? ?? 0,
      comics = j['comics'] as int? ?? 0,
      audiobooks = j['audiobooks'] as int,
      // Fehlt bei Servern vor 1.0.11
      audiodramas = j['audiodramas'] as int? ?? 0,
      authors = j['authors'] as int,
      series = j['series'] as int;

  final int books;
  final int ebooks;
  final int comics;
  final int audiobooks;
  final int audiodramas;
  final int authors;
  final int series;
}

/// Ein Treffer der Metadatensuche (Open Library, Google Books …).
class MetadataResult {
  const MetadataResult({
    required this.provider,
    required this.title,
    this.subtitle,
    this.authors = const [],
    this.narrators = const [],
    this.credits = const {},
    this.series,
    this.arcs = const [],
    this.tags = const [],
    this.publisher,
    this.edition,
    this.abridgement,
    this.description,
    this.published,
    this.isbn,
    this.language,
    this.pageCount,
    this.durationMs,
    this.coverUrl,
    this.coverUrls = const [],
    this.issueCount,
    this.detail,
  });

  MetadataResult.fromJson(Json j)
    : provider = j['provider'] as String? ?? '',
      title = j['title'] as String,
      subtitle = j['subtitle'] as String?,
      authors = _strings(j['authors']),
      narrators = _strings(j['narrators']),
      credits = _credits(j['credits']),
      tags = _strings(j['tags']),
      publisher = j['publisher'] as String?,
      edition = j['edition'] as String?,
      abridgement = j['abridgement'] as String?,
      series = j['series'] == null
          ? null
          : SeriesRef.fromJson(j['series'] as Json),
      arcs = _strings(j['arcs']),
      description = j['description'] as String?,
      published = j['published'] as String?,
      isbn = j['isbn'] as String?,
      language = j['language'] as String?,
      pageCount = j['page_count'] as int?,
      durationMs = j['duration_ms'] as int?,
      coverUrl = j['cover_url'] as String?,
      coverUrls = _strings(j['cover_urls']),
      issueCount = j['issue_count'] as int?,
      detail = j['detail'] as String?;

  final String provider;
  final String title;
  final String? subtitle;
  final List<String> authors;

  /// Sprecher (Hörbücher, z. B. von Audible)
  final List<String> narrators;

  /// Übersetzer, Zeichner … je Rolle aus [creditRoles]
  final Map<String, List<String>> credits;
  final SeriesRef? series;

  /// Handlungsbögen (Comic Vine); die Stelle des Hefts im Bogen nennt die Quelle nicht
  final List<String> arcs;

  /// Genres der Quelle; beim Übernehmen kommen sie zu den vorhandenen hinzu
  final List<String> tags;
  final String? publisher;
  final String? edition;

  /// `abridged` oder `unabridged`, wo die Quelle es nennt
  final String? abridgement;
  final String? description;
  final String? published;
  final String? isbn;
  final String? language;

  /// Nur als Vorschlag, wo die Datei selbst nichts liefert
  final int? pageCount;
  final int? durationMs;
  final String? coverUrl;

  /// Cover derselben Ausgabe bei den anderen Quellen; übernommen wird das größte
  final List<String> coverUrls;

  /// Comic Vine: Hefte der Reihe, um gleichnamige Reihen zu unterscheiden
  final int? issueCount;

  /// Verweis für Einzelheiten, die die Quelle erst auf Nachfrage liefert
  /// (Comic Vine: Mitwirkende und Handlungsbögen eines Hefts; Hardcover: den Verlag)
  final String? detail;

  /// Der Verweis, solange die Nachfrage noch etwas bringt. Hardcover nennt dort nur den
  /// Verlag: Kennt ihn schon eine andere Quelle, ist die Abfrage gespart. Dieselbe Regel
  /// gilt auf dem Server beim automatischen Abgleich.
  String? get openDetail =>
      (detail?.startsWith('hardcover:') ?? false) &&
          (publisher ?? '').isNotEmpty
      ? null
      : detail;

  /// Alle Cover des Treffers, das gezeigte zuerst
  List<String> get covers => [?coverUrl, ...coverUrls];

  /// Derselbe Treffer mit anderen Listen, z. B. ohne abgewählte Genres oder mit den
  /// nachgeladenen Einzelheiten. Ein gesetzter [detail]-Verweis entfällt mit [detailed].
  MetadataResult copyWith({
    List<String>? authors,
    Map<String, List<String>>? credits,
    List<String>? arcs,
    List<String>? tags,
    String? publisher,
    bool detailed = false,
  }) => MetadataResult(
    provider: provider,
    title: title,
    subtitle: subtitle,
    authors: authors ?? this.authors,
    narrators: narrators,
    credits: credits ?? this.credits,
    series: series,
    arcs: arcs ?? this.arcs,
    tags: tags ?? this.tags,
    publisher: publisher ?? this.publisher,
    edition: edition,
    abridgement: abridgement,
    description: description,
    published: published,
    isbn: isbn,
    language: language,
    pageCount: pageCount,
    durationMs: durationMs,
    coverUrl: coverUrl,
    coverUrls: coverUrls,
    issueCount: issueCount,
    detail: detailed ? null : detail,
  );

  /// Als Änderung für den Server; leere Angaben bleiben, wie sie in der Datei stehen.
  Json toEdit() => {
    'title': title,
    'subtitle': ?subtitle,
    if (authors.isNotEmpty) 'authors': authors,
    if (narrators.isNotEmpty) 'narrators': narrators,
    if (credits.isNotEmpty) 'credits': credits,
    if (series != null) 'series': [series!.toJson()],
    if (arcs.isNotEmpty)
      'arcs': [for (final a in arcs) SeriesRef(a, null).toJson()],
    'description': ?description,
    'published': ?published,
    'isbn': ?isbn,
    if (tags.isNotEmpty) 'tags': tags,
    'publisher': ?publisher,
    'edition': ?edition,
    'language': ?language,
    'cover_url': ?coverUrl,
    if (coverUrls.isNotEmpty) 'cover_urls': coverUrls,
  };
}

/// Datei oder Hörbuch-Ordner im Eingangsordner des Servers
class InboxItem {
  InboxItem.fromJson(Json j)
    : path = j['path'] as String,
      kind = j['kind'] as String,
      format = j['format'] as String,
      size = j['size'] as int,
      title = j['title'] as String?,
      authors = _strings(j['authors']),
      series = j['series'] as String?;

  final String path;
  final String kind;
  final String format;
  final int size;
  final String? title;
  final List<String> authors;
  final String? series;
}

enum AnnotationKind { bookmark, highlight, note }

/// Lesezeichen, Markierung oder Notiz; [locator] ist eine EPUB-CFI bzw. Seite
class Annotation {
  Annotation.fromJson(Json j)
    : id = j['id'] as int,
      kind = AnnotationKind.values.byName(j['kind'] as String),
      locator = j['locator'] as String,
      text = j['text'] as String?,
      note = j['note'] as String?,
      color = j['color'] as String?,
      createdAt = j['created_at'] as int;

  final int id;
  final AnnotationKind kind;
  final String locator;
  final String? text;
  final String? note;
  final String? color;
  final int createdAt;
}

/// Ordner im Bücherordner des Servers (Auswahl beim Anlegen einer Bibliothek)
class FolderListing {
  FolderListing.fromJson(Json j)
    : root = j['root'] as String,
      path = j['path'] as String,
      multipleRoots = j['multiple_roots'] as bool? ?? false,
      folders = [
        for (final f in j['folders'] as List)
          (
            name: (f as Json)['name'] as String,
            path: f['path'] as String,
            hasChildren: f['has_children'] as bool,
          ),
      ];

  final String root;
  final String path;
  final bool multipleRoots;
  final List<({String name, String path, bool hasChildren})> folders;

  /// Übersicht aller Bücherordner
  bool get isOverview => path.isEmpty;

  /// Ordner darüber: leer = Übersicht, `null` = es geht nicht höher
  String? get parent => path != root
      ? path.substring(0, path.lastIndexOf('/'))
      : multipleRoots && !isOverview
      ? ''
      : null;
}

/// Eigene Schrift für den Leser (gehört dem Benutzer)
class ReaderFontFile {
  ReaderFontFile.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String;

  final int id;
  final String name;
}

/// Eintrag im Protokoll (wer hat wann was geändert)
class AuditEntry {
  AuditEntry.fromJson(Json j)
    : username = j['username'] as String?,
      action = j['action'] as String,
      detail = j['detail'] as String,
      at = DateTime.fromMillisecondsSinceEpoch((j['created_at'] as int) * 1000);

  final String? username;
  final String action;
  final String detail;
  final DateTime at;
}

class BackupFile {
  BackupFile.fromJson(Json j)
    : name = j['name'] as String,
      kind = j['kind'] as String,
      size = j['size'] as int,
      at = DateTime.fromMillisecondsSinceEpoch((j['created_at'] as int) * 1000);

  final String name;

  /// `nightly`, `change`, `manual` oder `before-restore`
  final String kind;
  final int size;
  final DateTime at;
}

class BookRating {
  const BookRating(this.stars, this.review);

  BookRating.fromJson(Json j)
    : stars = j['rating'] as int?,
      review = j['review'] as String?;

  /// 1 bis 5, `null` = nicht bewertet
  final int? stars;
  final String? review;

  Json toJson() => {'rating': stars, 'review': review};
}

class ReadingSession {
  ReadingSession.fromJson(Json j)
    : started = DateTime.fromMillisecondsSinceEpoch(
        (j['started_at'] as int) * 1000,
      ),
      length = Duration(seconds: j['seconds'] as int),
      from = (j['percent_from'] as num?)?.toDouble(),
      to = (j['percent_to'] as num?)?.toDouble();

  final DateTime started;
  final Duration length;
  final double? from;
  final double? to;
}

/// Markierungen und Notizen eines Buchs im Notizbuch
class NotebookBook {
  NotebookBook.fromJson(Json j)
    : bookId = j['book_id'] as int,
      title = j['title'] as String,
      annotations = [
        for (final a in j['annotations'] as List)
          Annotation.fromJson(a as Json),
      ];

  final int bookId;
  final String title;
  final List<Annotation> annotations;
}

/// Automatischer Abgleich einer Bibliothek (wie der Server ihn speichert)
class AutoMatchConfig {
  AutoMatchConfig.fromJson(Json j)
    : enabled = j['enabled'] as bool,
      onScan = j['on_scan'] as bool,
      nightly = j['nightly'] as bool,
      nightlyLimit = j['nightly_limit'] as int,
      providers = _strings(j['providers']),
      fields = {..._strings(j['fields'])},
      overwrite = j['overwrite'] as bool,
      minScore = j['min_score'] as int,
      minLead = j['min_lead'] as int,
      isbnSure = j['isbn_sure'] as bool,
      numberBonus = j['number_bonus'] as bool,
      comicIssue = j['comic_issue'] as bool;

  Json toJson() => {
    'enabled': enabled,
    'on_scan': onScan,
    'nightly': nightly,
    'nightly_limit': nightlyLimit,
    'providers': providers,
    'fields': fields.toList(),
    'overwrite': overwrite,
    'min_score': minScore,
    'min_lead': minLead,
    'isbn_sure': isbnSure,
    'number_bonus': numberBonus,
    'comic_issue': comicIssue,
  };

  bool enabled, onScan, nightly, overwrite, isbnSure, numberBonus, comicIssue;
  int nightlyLimit, minScore, minLead;

  /// Gewählte Quellen in dieser Reihenfolge
  List<String> providers;
  Set<String> fields;
}

/// Ein Buch in „Abgleich prüfen“
class AutoMatchItem {
  AutoMatchItem.fromJson(Json j)
    : bookId = j['book_id'] as int,
      title = j['title'] as String,
      authors = _strings(j['authors']),
      kind = BookKind.parse(j['kind'] as String),
      hasCover = j['has_cover'] as bool,
      score = j['score'] as int?,
      reason = j['reason'] as String? ?? '',
      sources = _strings((j['candidate'] as Json?)?['sources']),
      fields = _strings(j['fields']).toSet(),
      overwrite = j['overwrite'] == true,
      hit = switch ((j['candidate'] as Json?)?['result']) {
        final Json r => MetadataResult.fromJson(r),
        _ => null,
      };

  final int bookId;
  final String title;
  final List<String> authors;
  final BookKind kind;
  final bool hasCover;
  final int? score;

  /// isbn, score, manual, below_min, close_second, comic_issue, no_hit
  final String reason;
  final List<String> sources;
  final MetadataResult? hit;

  /// Einstellung der Bibliothek: welche Felder der Abgleich füllt, ob er ersetzt
  final Set<String> fields;
  final bool overwrite;

  /// Füllt der Abgleich dieses Feld? `credits` steht für alle weiteren Mitwirkenden.
  bool uses(String field) =>
      fields.contains(field) ||
      (creditRoles.contains(field) && fields.contains('credits'));
}

typedef AutoMatchSummary = ({
  int review,
  int applied,
  int none,
  int pending,
  String? currentLibrary,

  /// Quelle und Ende der Pause (Limit oder Störung)
  List<({String provider, DateTime until})> paused,
});
