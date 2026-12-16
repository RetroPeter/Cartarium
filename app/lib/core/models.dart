/// Datentypen der Server-Schnittstelle (/api/v1). Nur lesen, was die App braucht.
library;

typedef Json = Map<String, dynamic>;

List<String> _strings(Object? v) => [
  for (final s in (v as List? ?? const [])) s as String,
];
double? _double(Object? v) => (v as num?)?.toDouble();

enum BookKind {
  ebook,
  comic,
  audiobook;

  static BookKind parse(String s) =>
      values.firstWhere((k) => k.name == s, orElse: () => ebook);
}

enum ReadStatus {
  unread,
  reading,
  read;

  static ReadStatus? parse(String? s) =>
      s == null ? null : values.where((v) => v.name == s).firstOrNull;
}

enum BookSort { title, added, series, recent }

class SystemInfo {
  SystemInfo.fromJson(Json j)
    : version = j['version'] as String,
      setupRequired = j['setup_required'] as bool,
      oidcEnabled = j['oidc_enabled'] as bool,
      oidcLabel = j['oidc_button_label'] as String?;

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
      libraryIds = [for (final i in j['library_ids'] as List) i as int],
      offlineMaxDays = j['offline_max_days'] as int? ?? 0;

  Json toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'is_admin': isAdmin,
    'can_upload': canUpload,
    'can_edit': canEdit,
    'library_ids': libraryIds,
    'offline_max_days': offlineMaxDays,
  };

  final int id;
  final String username;
  final String displayName;
  final bool isAdmin;
  final bool canUpload;
  final bool canEdit;
  final List<int> libraryIds;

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
      percent = _double(j['percent']);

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

  String get authorLine => authors.join(', ');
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
      durationMs = j['duration_ms'] as int?;

  final int position;
  final String format;
  final int size;
  final int? durationMs;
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
      description = j['description'] as String?,
      language = j['language'] as String?,
      published = j['published'] as String?,
      isbn = j['isbn'] as String?,
      series = [
        for (final s in j['series'] as List) SeriesRef.fromJson(s as Json),
      ],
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
  final String? description;
  final String? language;
  final String? published;
  final String? isbn;
  final List<SeriesRef> series;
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
class CatalogEntry {
  CatalogEntry.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      bookCount = j['book_count'] as int;

  final int id;
  final String name;
  final int bookCount;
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
      bookCount = j['book_count'] as int,
      scanning = j['scanning'] as bool;

  final int id;
  final String name;
  final List<String> paths;
  final int bookCount;
  final bool scanning;
}

class Shelf {
  Shelf.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      smart = j['rules'] != null,
      bookCount = j['book_count'] as int?;

  final int id;
  final String name;
  final bool smart;
  final int? bookCount;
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
      authors = j['authors'] as int,
      series = j['series'] as int;

  final int books;
  final int authors;
  final int series;
}

/// Ein Treffer der Metadatensuche (Open Library, Google Books).
class MetadataResult {
  MetadataResult.fromJson(Json j)
    : provider = j['provider'] as String,
      title = j['title'] as String,
      authors = _strings(j['authors']),
      description = j['description'] as String?,
      published = j['published'] as String?,
      isbn = j['isbn'] as String?,
      language = j['language'] as String?,
      coverUrl = j['cover_url'] as String?;

  final String provider;
  final String title;
  final List<String> authors;
  final String? description;
  final String? published;
  final String? isbn;
  final String? language;
  final String? coverUrl;
}
