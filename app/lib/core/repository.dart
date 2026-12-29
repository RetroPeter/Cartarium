import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';

/// Filter, die man in der Bücherliste selbst wählt (Filter-Fenster).
class BookFilter {
  const BookFilter({
    this.status,
    this.tags = const [],
    this.tagsAny = false,
    this.language,
    this.yearFrom,
    this.yearTo,
    this.ratingMin,
  });

  final ReadStatus? status;

  /// Genres als (Kennung, Name); Standard: alle müssen passen
  final List<(int, String)> tags;
  final bool tagsAny;
  final String? language;
  final int? yearFrom;
  final int? yearTo;
  final int? ratingMin;

  /// Wie viele Filter gesetzt sind (für die Zahl am Filter-Knopf)
  int get count => [
    status != null,
    tags.isNotEmpty,
    language != null,
    yearFrom != null || yearTo != null,
    ratingMin != null,
  ].where((x) => x).length;

  Map<String, Object?> toQuery() => {
    if (status != null) 'status': status!.name,
    if (tags.isNotEmpty) 'tags': tags.map((t) => t.$1).join(','),
    if (tagsAny && tags.length > 1) 'tags_any': true,
    'language': language,
    'year_from': yearFrom,
    'year_to': yearTo,
    'rating_min': ratingMin,
  };
}

/// Filter für Bücherlisten; entspricht den Parametern von GET /books.
class BookQuery {
  const BookQuery({
    this.kind,
    this.kinds = const {},
    this.status,
    this.q,
    this.sort = BookSort.title,
    this.reverse = false,
    this.libraryId,
    this.authorId,
    this.seriesId,
    this.arcId,
    this.tagId,
    this.shelfId,
    this.similarTo,
    this.wishlist = false,
    this.excludeLibraries = const [],
    this.filter = const BookFilter(),
    this.collapseSeries = false,
  });

  final BookKind? kind;

  /// Ohne gewählte Art nur diese Arten; leer = alle
  final Set<BookKind> kinds;
  final ReadStatus? status;
  final String? q;
  final BookSort sort;

  /// Umgekehrte Reihenfolge der Sortierung
  final bool reverse;
  final int? libraryId;
  final int? authorId;
  final int? seriesId;

  /// Hefte eines Handlungsbogens; nach Reihe sortiert in Lesereihenfolge des Bogens
  final int? arcId;
  final int? tagId;
  final int? shelfId;

  /// Ähnliche Bücher zu diesem Buch (gleiche Autoren oder Genres)
  final int? similarTo;

  /// Nur die eigene Merkliste
  final bool wishlist;
  final List<int> excludeLibraries;
  final BookFilter filter;

  /// Reihen nur mit dem ersten Band zeigen
  final bool collapseSeries;

  BookQuery copyWith({
    BookKind? kind,
    bool clearKind = false,
    Set<BookKind>? kinds,
    String? q,
    BookSort? sort,
    bool? reverse,
    BookFilter? filter,
    bool? collapseSeries,
  }) => BookQuery(
    kind: clearKind ? null : kind ?? this.kind,
    kinds: kinds ?? this.kinds,
    status: status,
    q: q ?? this.q,
    sort: sort ?? this.sort,
    reverse: reverse ?? this.reverse,
    libraryId: libraryId,
    authorId: authorId,
    seriesId: seriesId,
    arcId: arcId,
    tagId: tagId,
    shelfId: shelfId,
    similarTo: similarTo,
    wishlist: wishlist,
    excludeLibraries: excludeLibraries,
    filter: filter ?? this.filter,
    collapseSeries: collapseSeries ?? this.collapseSeries,
  );

  Map<String, Object?> toQuery() => {
    'kind':
        kind?.name ??
        (kinds.isEmpty ? null : kinds.map((k) => k.name).join(',')),
    'status': status?.name,
    ...filter.toQuery(),
    if (collapseSeries) 'collapse_series': true,
    'q': q?.trim(),
    'sort': sort.name,
    if (reverse) 'reverse': true,
    'library_id': libraryId,
    'author_id': authorId,
    'series_id': seriesId,
    'arc_id': arcId,
    'tag_id': tagId,
    'shelf_id': shelfId,
    'similar_to': similarTo,
    if (wishlist) 'wishlist': true,
    'exclude_libraries': excludeLibraries.join(','),
  };
}

/// Änderungen an einem Buch; `null` = unverändert.
class BookEdit {
  BookEdit({
    this.title,
    this.subtitle,
    this.authors,
    this.narrators,
    this.credits,
    this.series,
    this.arcs,
    this.tags,
    this.description,
    this.language,
    this.published,
    this.isbn,
    this.publisher,
    this.edition,
    this.abridgement,
    this.pageCount,
    this.durationMs,
    this.coverUrl,
    this.coverUrls = const [],
    this.lockedFields,
  });

  final String? title;
  final String? subtitle;
  final List<String>? authors;
  final List<String>? narrators;

  /// Nur die genannten Rollen werden ersetzt; eine leere Liste leert die Rolle
  final Map<String, List<String>>? credits;
  final List<SeriesRef>? series;
  final List<SeriesRef>? arcs;
  final List<String>? tags;
  final String? description;
  final String? language;
  final String? published;
  final String? isbn;
  final String? publisher;
  final String? edition;

  /// `abridged`, `unabridged` oder leer für „unbekannt“
  final String? abridgement;

  /// Der Server übernimmt beide nur, wo die Datei selbst nichts liefert
  final int? pageCount;
  final int? durationMs;
  final String? coverUrl;

  /// Dasselbe Cover bei anderen Quellen; der Server speichert das größte
  final List<String> coverUrls;

  /// Angaben mit Schloss: Scan und Abgleich ändern sie nicht. Ersetzt die bisherige
  /// Liste; was die Änderung von Hand setzt, sperrt der Server zusätzlich.
  final Set<String>? lockedFields;

  Json toJson() => {
    'title': ?title,
    'subtitle': ?subtitle,
    'authors': ?authors,
    'narrators': ?narrators,
    'credits': ?credits,
    if (series != null) 'series': [for (final s in series!) s.toJson()],
    if (arcs != null) 'arcs': [for (final a in arcs!) a.toJson()],
    'tags': ?tags,
    'description': ?description,
    'language': ?language,
    'published': ?published,
    'isbn': ?isbn,
    'publisher': ?publisher,
    'edition': ?edition,
    'abridgement': ?abridgement,
    'page_count': ?pageCount,
    'duration_ms': ?durationMs,
    'cover_url': ?coverUrl,
    if (coverUrl != null && coverUrls.isNotEmpty) 'cover_urls': coverUrls,
    if (lockedFields != null) 'locked_fields': lockedFields!.toList(),
  };
}

/// Alle Zugriffe der Oberfläche auf den Server, mit festen Typen.
class Repository {
  Repository(this._api);

  final Api _api;

  /// Zählt hoch, wenn Bibliotheken angelegt oder gelöscht werden (z. B. für die Seitenleiste).
  /// An der Klasse, weil `context.repo` jedes Mal ein neues Repository liefert.
  static final librariesChanged = ValueNotifier<int>(0);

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

  /// Cover eines Buchs: die kleine Fassung für Listen, mit [full] die große
  /// (bis 1600 × 2400) für Buchseite, Player und Vergleich
  Future<List<int>> cover(int id, {bool full = false}) =>
      _api.bytes('/books/$id/cover', {if (full) 'size': 'full'});

  /// Cover eines Abgleich-Treffers, über den Server geladen. Eine Adresse allein kommt,
  /// wie sie ist (Vorschaubild); mit [best] oder mehreren Adressen sucht der Server die
  /// größte Fassung bei allen genannten Quellen – das Bild, das er beim Übernehmen speichert.
  Future<List<int>> metadataCover(List<String> urls, {bool best = false}) =>
      _api.bytes('/metadata/cover', {'url': urls, if (best) 'best': true});

  /// Was eine Quelle zu einem Treffer erst auf Nachfrage liefert ([MetadataResult.detail])
  Future<MetadataResult> metadataDetails(MetadataResult hit) async {
    final j = await _api.get<Json>('/metadata/details', {'detail': hit.detail});
    final extra = MetadataResult.fromJson({...j, 'title': hit.title});
    return hit.copyWith(
      authors: hit.authors.isEmpty ? extra.authors : null,
      credits: {...extra.credits, ...hit.credits},
      arcs: hit.arcs.isEmpty ? extra.arcs : null,
      publisher: (hit.publisher ?? '').isEmpty ? extra.publisher : null,
      detailed: true,
    );
  }

  Future<List<int>> file(int id, {int position = 0}) =>
      _api.bytes('/books/$id/file?position=$position');

  Future<(Stream<List<int>>, int?)> fileStream(int id, int position) =>
      _api.stream('/books/$id/${_readable(position)}');

  /// Fassung für den Leser: CBR und CB7 kommen als CBZ, alles andere unverändert
  String _readable(int position) => 'file?position=$position&readable=true';

  /// Leserseite, die der Server neben der Weboberfläche ausliefert
  String get readerUrl =>
      _api.baseUrl.replaceFirst(RegExp(r'/api/v1$'), '/reader/index.html');

  /// Adresse der Datei für den Leser, der sie selbst lädt
  /// Davor kommt die Seitennummer (ab 0)
  String comicPagesUrl(int id) => '${_api.baseUrl}/books/$id/pages';

  Future<List<int>> comicPage(int id, int number) =>
      _api.bytes('/books/$id/pages/$number');

  String fileUrl(int id, int position) =>
      '${_api.baseUrl}/books/$id/${_readable(position)}';

  /// Ticket für Audio-Abrufe ohne Kopfzeile; gilt einige Stunden für dieses Buch
  Future<String> streamTicket(int id) async =>
      (await _api.post<Json>('/books/$id/stream-ticket'))['ticket'] as String;

  String streamUrl(int id, int position, String ticket) =>
      '${_api.baseUrl}/books/$id/stream?position=$position&ticket=${Uri.encodeQueryComponent(ticket)}';

  String coverUrl(int id) => '${_api.baseUrl}/books/$id/cover';

  Future<BookRating> rating(int id) async =>
      BookRating.fromJson(await _api.get<Json>('/books/$id/rating'));

  Future<void> setRating(int id, BookRating r) =>
      _api.put<void>('/books/$id/rating', r.toJson());

  Future<List<ReadingSession>> readingSessions(int id) async => [
    for (final s in await _api.get<List<dynamic>>('/books/$id/sessions'))
      ReadingSession.fromJson(s as Json),
  ];

  Future<void> setWishlist(int id, bool on) => on
      ? _api.put<void>('/books/$id/wishlist')
      : _api.delete<void>('/books/$id/wishlist');

  /// Eigene Lesestatistik und Zahlen der Bibliothek (Rohdaten wie vom Server)
  Future<(Json, Json)> stats() async => await (
    _api.get<Json>('/stats/me'),
    _api.get<Json>('/stats/library'),
  ).wait;

  /// Buch samt Dateien löschen (nur Admin)
  Future<void> deleteBook(int id) => _api.delete<void>('/books/$id');

  Future<List<NotebookBook>> notebook() async => [
    for (final b in await _api.get<List<dynamic>>('/notebook'))
      NotebookBook.fromJson(b as Json),
  ];

  /// Notizbuch als Markdown zum Herunterladen
  Future<List<int>> notebookMarkdown() =>
      _api.bytes('/notebook?format=markdown');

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

  /// Fürs Offline-Lesen, daher in der Fassung für den Leser
  Future<void> downloadFile(
    int id,
    int position,
    String savePath, {
    void Function(int received, int total)? onProgress,
  }) => _api.download(
    '/books/$id/${_readable(position)}',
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

  // ---- Aufgaben und Protokoll (Admin) ----

  /// Bibliotheken, die gerade eingelesen werden, und wie viele Bücher der Server nach
  /// einem Update noch einmal aus den Dateien liest (große Cover, neue Angaben)
  Future<({List<int> scanning, int reread})> jobs() async {
    final j = await _api.get<Json>('/jobs');
    return (
      scanning: [for (final id in j['scanning_libraries'] as List) id as int],
      reread: j['reread'] as int? ?? 0,
    );
  }

  Future<Page<AuditEntry>> auditLog(String? cursor) async => Page.fromJson(
    await _api.get<Json>('/audit-log', {'cursor': cursor, 'limit': 100}),
    AuditEntry.fromJson,
  );

  // ---- Sicherungen ----

  /// Sicherungen (neueste zuerst) und ob eine zum Zurückspielen vorgemerkt ist.
  Future<(List<BackupFile>, bool)> backups() async {
    final j = await _api.get<Json>('/backups');
    return (
      [for (final b in j['items'] as List) BackupFile.fromJson(b as Json)],
      j['restore_pending'] as bool,
    );
  }

  Future<void> createBackup() => _api.post<void>('/backups');

  Future<void> restoreBackup(String name) =>
      _api.post<void>('/backups/${Uri.encodeComponent(name)}/restore');

  Future<void> cancelRestore() => _api.delete<void>('/backups/restore');

  // ---- Eigene Schriften ----

  Future<List<ReaderFontFile>> fonts() async => [
    for (final f in await _api.get<List<dynamic>>('/fonts'))
      ReaderFontFile.fromJson(f as Json),
  ];

  Future<List<int>> fontBytes(int id) => _api.bytes('/fonts/$id');

  Future<void> uploadFont(String name, Stream<List<int>> data, int length) =>
      _api.upload(
        '/fonts',
        data,
        length,
        method: 'POST',
        query: {'name': name},
      );

  Future<void> deleteFont(int id) => _api.delete<void>('/fonts/$id');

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

  /// Bücher für den Metadaten-Editor mit allen Angaben. [missing]: nur Bücher, denen eines
  /// dieser Felder fehlt (`series`, `cover`, …); [ids]: nur diese Bücher.
  Future<Page<BookDetail>> metadataBooks(
    BookQuery q, {
    Set<String> missing = const {},
    List<int>? ids,
    String? cursor,
    int limit = 100,
  }) async => Page.fromJson(
    await _api.get<Json>('/metadata/books', {
      ...q.toQuery(),
      if (missing.isNotEmpty) 'missing': missing.join(','),
      if (ids != null) 'ids': ids.join(','),
      'cursor': cursor,
      'limit': limit,
    }),
    BookDetail.fromJson,
  );

  /// Metadatenquellen: (Kennung, nutzbar)
  Future<List<(String, bool)>> metadataProviders() async => [
    for (final p in await _api.get<List<dynamic>>('/metadata/providers'))
      ((p as Json)['id'] as String, p['usable'] as bool),
  ];

  /// [title]/[author]: getrennt bekannt, damit Quellen mit Suchfeldern genauer treffen
  Future<List<MetadataResult>> searchMetadata(
    String provider,
    String q, {
    String? title,
    String? author,
    double? number,
  }) async => [
    for (final r in await _api.get<List<dynamic>>('/metadata/search', {
      'provider': provider,
      'q': q,
      'title': ?title,
      'author': ?author,
      if (number != null) 'number': formatNumber(number),
    }))
      MetadataResult.fromJson(r as Json),
  ];

  /// Sprachen der sichtbaren Bücher (Kürzel und Anzahl), für den Filter
  Future<List<(String, int)>> languages() async => [
    for (final j in await _api.get<List<dynamic>>('/languages'))
      ((j as Json)['language'] as String, j['book_count'] as int),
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

  /// Nur die Namen, für Vorschläge beim Tippen
  Future<List<String>> catalogNames(Catalog kind, String q) async =>
      (await catalog(kind, q: q)).items.map((e) => e.name).toList();

  /// Vorhandene Verlage, häufigste zuerst
  Future<List<String>> publishers(String q) async =>
      ((await _api.get<List<dynamic>>('/publishers', {'q': q}))).cast<String>();

  /// Umbenennen; gibt es den Namen schon, führt der Server beide zusammen
  Future<void> renameCatalog(Catalog kind, int id, String name) =>
      _api.patch<void>('/${kind.name}/$id', {'name': name});

  /// Bei allen Büchern entfernen; der Server merkt es sich für künftige Scans
  Future<void> removeCatalog(Catalog kind, int id) =>
      _api.delete<void>('/${kind.name}/$id');

  // ---- Regale ----

  /// Mit [bookId] sagt jedes Regal, ob das Buch darin liegt.
  Future<List<Shelf>> shelves({int? bookId}) async => [
    for (final s in await _api.get<List<dynamic>>('/shelves', {
      'book_id': ?bookId,
    }))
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

  Future<void> createLibrary(
    String name,
    List<String> paths, {
    required BookKind kind,
    AudioUnit audioUnit = AudioUnit.folder,
  }) async {
    await _api.post<void>('/libraries', {
      'name': name,
      'paths': paths,
      'kind': kind.name,
      'audio_unit': audioUnit.name,
    });
    librariesChanged.value++;
  }

  /// Hörbuch oder Hörspiel, ein Titel je Ordner oder je Datei
  /// Art und Aufteilung; eine neue Art (außer Hörbuch ↔ Hörspiel) liest die Bibliothek neu ein
  Future<void> setLibraryMode(
    int id,
    BookKind kind,
    AudioUnit audioUnit,
  ) async {
    await _api.patch<void>('/libraries/$id', {
      'kind': kind.name,
      'audio_unit': audioUnit.name,
    });
    librariesChanged.value++;
  }

  Future<void> deleteLibrary(int id) async {
    await _api.delete<void>('/libraries/$id');
    librariesChanged.value++;
  }

  Future<void> scanLibrary(int id) async {
    await _api.post<void>('/libraries/$id/scan');
    librariesChanged.value++;
  }

  /// Öffnet alle Schlösser der Bibliothek und liest jede Datei neu
  Future<void> rereadLibrary(int id) async {
    await _api.post<void>('/libraries/$id/reread');
    librariesChanged.value++;
  }

  /// Einstellung des automatischen Abgleichs, dazu wartende und nie abgeglichene Bücher
  Future<(AutoMatchConfig, int queued, int unmatched)> autoMatchSetting(
    int libraryId,
  ) async {
    final j = await _api.get<Json>('/libraries/$libraryId/auto-match');
    return (
      AutoMatchConfig.fromJson(j['config'] as Json),
      j['queued'] as int,
      j['unmatched'] as int,
    );
  }

  Future<void> saveAutoMatch(int libraryId, AutoMatchConfig config) =>
      _api.put<void>('/libraries/$libraryId/auto-match', config.toJson());

  /// Alle noch nie abgeglichenen Bücher einreihen; gibt die Anzahl zurück
  Future<int> runAutoMatch(int libraryId) async =>
      (await _api.post<Json>('/libraries/$libraryId/auto-match/run'))['queued']
          as int;

  Future<AutoMatchSummary> autoMatchSummary() async {
    final j = await _api.get<Json>('/auto-match/summary');
    return (
      review: j['review'] as int,
      applied: j['applied'] as int,
      none: j['none'] as int,
      pending: j['pending'] as int,
      currentLibrary: j['current_library'] as String?,
      paused: [
        for (final p in j['paused'] as List? ?? const [])
          (
            provider: (p as Json)['provider'] as String,
            until: DateTime.fromMillisecondsSinceEpoch(
              (p['until'] as int) * 1000,
            ),
          ),
      ],
    );
  }

  /// [status]: review, applied oder none
  Future<Page<AutoMatchItem>> autoMatchItems(
    String status, {
    int? libraryId,
    String? cursor,
  }) async => Page.fromJson(
    await _api.get<Json>('/auto-match', {
      'status': status,
      'library_id': ?libraryId,
      'cursor': ?cursor,
    }),
    AutoMatchItem.fromJson,
  );

  /// Mit [fields] nur die angehakten Felder (die ersetzen auch Vorhandenes)
  Future<void> acceptAutoMatch(int bookId, {Set<String>? fields}) =>
      _api.post<void>(
        '/auto-match/$bookId/accept',
        fields == null ? null : {'fields': fields.toList()},
      );

  Future<void> dismissAutoMatch(int bookId) =>
      _api.post<void>('/auto-match/$bookId/dismiss');

  Future<void> undoAutoMatch(int bookId) =>
      _api.post<void>('/auto-match/$bookId/undo');

  Future<void> clearAutoMatchQueue() =>
      _api.delete<void>('/auto-match/pending');

  Future<int> acceptAllAutoMatch(int minScore, {int? libraryId}) async =>
      (await _api.post<Json>('/auto-match/accept-all', {
            'min_score': minScore,
            'library_id': ?libraryId,
          }))['accepted']
          as int;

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

  /// Eigenen Anzeigenamen und eigene E-Mail-Adresse ändern
  Future<void> updateProfile({String? displayName, String? email}) =>
      _api.patch<void>('/me', {'display_name': ?displayName, 'email': ?email});

  Future<void> createUser(Json fields) => _api.post<void>('/users', fields);

  Future<void> updateUser(int id, Json fields) =>
      _api.patch<void>('/users/$id', fields);

  Future<void> deleteUser(int id) => _api.delete<void>('/users/$id');
}
