import 'api.dart';
import 'models.dart';

/// Filter für Bücherlisten; entspricht den Parametern von GET /books.
class BookQuery {
  const BookQuery({
    this.kind,
    this.status,
    this.q,
    this.sort = BookSort.title,
    this.reverse = false,
    this.libraryId,
    this.authorId,
    this.seriesId,
    this.tagId,
    this.shelfId,
    this.excludeLibraries = const [],
  });

  final BookKind? kind;
  final ReadStatus? status;
  final String? q;
  final BookSort sort;

  /// Umgekehrte Reihenfolge der Sortierung
  final bool reverse;
  final int? libraryId;
  final int? authorId;
  final int? seriesId;
  final int? tagId;
  final int? shelfId;
  final List<int> excludeLibraries;

  BookQuery copyWith({
    BookKind? kind,
    bool clearKind = false,
    String? q,
    BookSort? sort,
    bool? reverse,
  }) => BookQuery(
    kind: clearKind ? null : kind ?? this.kind,
    status: status,
    q: q ?? this.q,
    sort: sort ?? this.sort,
    reverse: reverse ?? this.reverse,
    libraryId: libraryId,
    authorId: authorId,
    seriesId: seriesId,
    tagId: tagId,
    shelfId: shelfId,
    excludeLibraries: excludeLibraries,
  );

  Map<String, Object?> toQuery() => {
    'kind': kind?.name,
    'status': status?.name,
    'q': q?.trim(),
    'sort': sort.name,
    if (reverse) 'reverse': true,
    'library_id': libraryId,
    'author_id': authorId,
    'series_id': seriesId,
    'tag_id': tagId,
    'shelf_id': shelfId,
    'exclude_libraries': excludeLibraries.join(','),
  };
}

/// Änderungen an einem Buch; `null` = unverändert.
class BookEdit {
  BookEdit({
    this.title,
    this.authors,
    this.narrators,
    this.series,
    this.tags,
    this.description,
    this.language,
    this.published,
    this.isbn,
    this.coverUrl,
  });

  final String? title;
  final List<String>? authors;
  final List<String>? narrators;
  final List<SeriesRef>? series;
  final List<String>? tags;
  final String? description;
  final String? language;
  final String? published;
  final String? isbn;
  final String? coverUrl;

  Json toJson() => {
    if (title != null) 'title': title,
    if (authors != null) 'authors': authors,
    if (narrators != null) 'narrators': narrators,
    if (series != null) 'series': [for (final s in series!) s.toJson()],
    if (tags != null) 'tags': tags,
    if (description != null) 'description': description,
    if (language != null) 'language': language,
    if (published != null) 'published': published,
    if (isbn != null) 'isbn': isbn,
    if (coverUrl != null) 'cover_url': coverUrl,
  };
}

/// Alle Zugriffe der Oberfläche auf den Server, mit festen Typen.
class Repository {
  Repository(this._api);

  final Api _api;

  // ---- Bücher ----

  Future<Page<Book>> books(
    BookQuery q, {
    String? cursor,
    int limit = 60,
  }) async => Page.fromJson(
    await _api.get<Json>('/books', {
      ...q.toQuery(),
      'cursor': cursor,
      'limit': limit,
    }),
    Book.fromJson,
  );

  Future<BookDetail> book(int id) async =>
      BookDetail.fromJson(await _api.get<Json>('/books/$id'));

  Future<List<int>> cover(int id) => _api.bytes('/books/$id/cover');

  Future<List<int>> file(int id, {int position = 0}) =>
      _api.bytes('/books/$id/file?position=$position');

  Future<(Stream<List<int>>, int?)> fileStream(int id, int position) =>
      _api.stream('/books/$id/file?position=$position');

  /// Leserseite, die der Server neben der Weboberfläche ausliefert
  String get readerUrl =>
      _api.baseUrl.replaceFirst(RegExp(r'/api/v1$'), '/reader/index.html');

  /// Adresse der Datei für den Leser, der sie selbst lädt
  String fileUrl(int id, int position) =>
      '${_api.baseUrl}/books/$id/file?position=$position';

  /// Ticket für Audio-Abrufe ohne Kopfzeile; gilt einige Stunden für dieses Buch
  Future<String> streamTicket(int id) async =>
      (await _api.post<Json>('/books/$id/stream-ticket'))['ticket'] as String;

  String streamUrl(int id, int position, String ticket) =>
      '${_api.baseUrl}/books/$id/stream?position=$position&ticket=${Uri.encodeQueryComponent(ticket)}';

  String coverUrl(int id) => '${_api.baseUrl}/books/$id/cover';

  Future<List<Annotation>> annotations(int bookId) async => [
    for (final a in await _api.get<List<dynamic>>('/books/$bookId/annotations'))
      Annotation.fromJson(a as Json),
  ];

  Future<Annotation> addAnnotation(
    int bookId,
    AnnotationKind kind,
    String locator, {
    String? text,
    String? note,
    String? color,
  }) async => Annotation.fromJson(
    await _api.post<Json>('/books/$bookId/annotations', {
      'kind': kind.name,
      'locator': locator,
      'text': ?text,
      'note': ?note,
      'color': ?color,
    }),
  );

  Future<Annotation> updateAnnotation(
    int id, {
    String? note,
    String? color,
  }) async => Annotation.fromJson(
    await _api.patch<Json>('/annotations/$id', {
      'note': ?note,
      'color': ?color,
    }),
  );

  Future<void> deleteAnnotation(int id) =>
      _api.delete<void>('/annotations/$id');

  /// Gültiges Zugangs-Token für einen Abruf außerhalb von dio (Leser)
  Future<String> freshToken() async {
    await _api.get<Json>('/me');
    return _api.accessToken!;
  }

  /// [progress.updatedAt] ist die Zeit auf dem Gerät; der Server behält den neueren Stand.
  Future<Progress> saveProgress(int id, Progress progress) async =>
      Progress.fromJson(
        await _api.put<Json>('/books/$id/progress', progress.toJson()),
      );

  Future<void> downloadFile(
    int id,
    int position,
    String savePath, {
    void Function(int received, int total)? onProgress,
  }) => _api.download(
    '/books/$id/file?position=$position',
    savePath,
    onProgress: onProgress,
  );

  /// Welche Bücher sieht der Benutzer noch? (Abgleich offline gespeicherter Bücher)
  Future<Set<int>> visibleBooks(Iterable<int> ids) async => {
    for (final i
        in (await _api.post<Json>('/books/visible', {
              'ids': ids.toList(),
            }))['ids']
            as List)
      i as int,
  };

  /// Neue Fassung hochladen; Fortschritt und Metadaten bleiben.
  Future<void> replaceFile(int id, Stream<List<int>> data, int length) async {
    // Ein Datenstrom lässt sich nach abgelaufenem Token nicht erneut senden: vorher auffrischen.
    await _api.get<Json>('/me');
    await _api.upload('/books/$id/file', data, length);
  }

  Future<void> setStatus(int id, ReadStatus status) =>
      _api.put<void>('/books/$id/progress', {
        'status': status.name,
        if (status == ReadStatus.read) 'percent': 100,
        if (status == ReadStatus.unread) 'percent': 0,
      });

  Future<void> editBook(int id, BookEdit edit) =>
      _api.patch<void>('/books/$id', edit.toJson());

  Future<void> writeToFile(int id) => _api.post<void>('/books/$id/write-file');

  Future<void> sendToReader(int id, String to) =>
      _api.post<void>('/books/$id/send', {'to': to});

  /// Lesesitzung nachtragen (z. B. Papierbuch oder ein anderes Gerät)
  Future<void> addSession(
    int id,
    DateTime start,
    Duration length, {
    double? percentFrom,
    double? percentTo,
  }) => addSessionRaw(id, {
    'started_at': start.millisecondsSinceEpoch ~/ 1000,
    'seconds': length.inSeconds,
    'percent_from': ?percentFrom,
    'percent_to': ?percentTo,
  });

  Future<void> addSessionRaw(int id, Json session) =>
      _api.post<void>('/books/$id/sessions', session);

  // ---- Eingang ----

  Future<List<InboxItem>> inbox() async => [
    for (final i in await _api.get<List<dynamic>>('/inbox'))
      InboxItem.fromJson(i as Json),
  ];

  /// Übernimmt einen Eintrag in die Bibliothek, auf Wunsch mit gewählten Metadaten.
  Future<void> importInbox(String path, int libraryId, MetadataResult? meta) =>
      _api.post<void>('/inbox/import', {
        'path': path,
        'library_id': libraryId,
        'metadata': ?meta?.toEdit(),
      });

  Future<void> deleteInbox(String path) =>
      _api.delete<void>('/inbox?path=${Uri.encodeQueryComponent(path)}');

  Future<void> uploadToInbox(
    String filename,
    Stream<List<int>> data,
    int length,
  ) async {
    // Ein Datenstrom lässt sich nach abgelaufenem Token nicht erneut senden: vorher auffrischen.
    await _api.get<Json>('/me');
    await _api.upload(
      '/uploads',
      data,
      length,
      method: 'POST',
      query: {'filename': filename},
    );
  }

  Future<List<MetadataResult>> searchMetadata(
    String provider,
    String q,
  ) async => [
    for (final r in await _api.get<List<dynamic>>('/metadata/search', {
      'provider': provider,
      'q': q,
    }))
      MetadataResult.fromJson(r as Json),
  ];

  // ---- Katalog ----

  /// Autoren, Reihen oder Schlagwörter, seitenweise
  Future<Page<CatalogEntry>> catalog(
    Catalog kind, {
    String? q,
    String? cursor,
  }) async => Page.fromJson(
    await _api.get<Json>('/${kind.name}', {
      'q': q,
      'cursor': cursor,
      'limit': 120,
    }),
    CatalogEntry.fromJson,
  );

  // ---- Regale ----

  Future<List<Shelf>> shelves() async => [
    for (final s in await _api.get<List<dynamic>>('/shelves'))
      Shelf.fromJson(s as Json),
  ];

  Future<Shelf> createShelf(String name) async =>
      Shelf.fromJson(await _api.post<Json>('/shelves', {'name': name}));

  Future<void> deleteShelf(int id) => _api.delete<void>('/shelves/$id');

  Future<void> addToShelf(int shelf, int book) =>
      _api.put<void>('/shelves/$shelf/books/$book');

  Future<void> removeFromShelf(int shelf, int book) =>
      _api.delete<void>('/shelves/$shelf/books/$book');

  // ---- Profil ----

  Future<Json> preferences() => _api.get<Json>('/me/preferences');

  /// Ändert nur die angegebenen Schlüssel; `null` löscht einen
  Future<void> patchPreferences(Map<String, Object?> changes) =>
      _api.patch<void>('/me/preferences', changes);

  Future<void> changePassword(String current, String next) => _api.put<void>(
    '/me/password',
    {'current_password': current, 'new_password': next},
  );

  Future<bool> devicePasswordSet() async =>
      (await _api.get<Json>('/me/device-password'))['configured'] as bool;

  Future<void> setDevicePassword(String password) =>
      _api.put<void>('/me/device-password', {'password': password});

  Future<void> removeDevicePassword() =>
      _api.delete<void>('/me/device-password');

  // ---- Verwaltung ----

  Future<List<Library>> libraries() async => [
    for (final l in await _api.get<List<dynamic>>('/libraries'))
      Library.fromJson(l as Json),
  ];

  Future<FolderListing> browseFolders([String? path]) async =>
      FolderListing.fromJson(
        await _api.get<Json>('/libraries/browse', {'path': path}),
      );

  Future<void> createLibrary(String name, List<String> paths) =>
      _api.post<void>('/libraries', {'name': name, 'paths': paths});

  Future<void> deleteLibrary(int id) => _api.delete<void>('/libraries/$id');

  Future<void> scanLibrary(int id) => _api.post<void>('/libraries/$id/scan');

  Future<LibraryStats> libraryStats() async =>
      LibraryStats.fromJson(await _api.get<Json>('/stats/library'));

  Future<MissingBooks> missingBooks() async =>
      MissingBooks.fromJson(await _api.get<Json>('/missing-books'));

  Future<void> ignoreMissing() => _api.post<void>('/missing-books/ignore');

  Future<void> deleteMissing({int? id}) =>
      _api.delete<void>(id == null ? '/missing-books' : '/missing-books/$id');

  Future<List<DuplicateGroup>> duplicates() async => [
    for (final g in await _api.get<List<dynamic>>('/books/duplicates'))
      DuplicateGroup.fromJson(g as Json),
  ];

  Future<List<User>> users() async => [
    for (final u in await _api.get<List<dynamic>>('/users'))
      User.fromJson(u as Json),
  ];

  Future<void> createUser(Json fields) => _api.post<void>('/users', fields);

  Future<void> updateUser(int id, Json fields) =>
      _api.patch<void>('/users/$id', fields);

  Future<void> deleteUser(int id) => _api.delete<void>('/users/$id');
}
