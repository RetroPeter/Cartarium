import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../metadata/edit_guard.dart';
import '../metadata/match_fields.dart';
import '../theme/skin.dart';
import '../audio/audiobook_page.dart';
import '../offline/offline_page.dart';
import 'catalog_page.dart';
import '../reader/reader_page.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'book_dialogs.dart';
import 'library_page.dart';
import 'metadata_form.dart';
import 'shell.dart';

/// Ein Buch: Cover, Aktionen, Übersicht, Metadaten (bearbeiten), Dateien.
/// Gibt beim Verlassen `true` zurück, wenn sich etwas geändert hat.
class BookPage extends StatefulWidget {
  const BookPage({super.key, required this.bookId});

  final int bookId;

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  late Future<BookDetail> _future = context.repo.book(widget.bookId);
  bool _changed = false;
  final _guard = EditGuard();

  @override
  void dispose() {
    _guard.dispose();
    super.dispose();
  }

  void _reload({bool coverChanged = false}) {
    if (coverChanged) forgetCover(widget.bookId);
    setState(() {
      _changed = true;
      _future = context.repo.book(widget.bookId);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final navigator = Navigator.of(context);
      if (await confirmLeave(context, _guard)) navigator.pop(_changed);
    },
    child: Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<BookDetail>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError)
            return ErrorView(snap.error!, onRetry: () => _reload());
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          return _BookView(book: snap.data!, onChanged: _reload, guard: _guard);
        },
      ),
    ),
  );
}

class _BookView extends StatelessWidget {
  const _BookView({
    required this.book,
    required this.onChanged,
    required this.guard,
  });

  final BookDetail book;
  final EditGuard guard;
  final void Function({bool coverChanged}) onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final user = context.app.session.user!;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    final canEdit = user.isAdmin || user.canEdit;
    final cover = BookCover(
      bookId: book.id,
      title: book.title,
      author: book.authorLine,
      hasCover: book.hasCover,
      width: wide ? 240 : 170,
      square: book.kind.isAudio,
      full: true,
    );
    final heading = Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        SelectableText(
          book.title,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cinzel',
            fontSize: wide ? 40 : 28,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
        if (book.subtitle case final subtitle?) ...[
          const SizedBox(height: 6),
          SelectableText(
            subtitle,
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(
              fontFamily: 'EB Garamond',
              fontSize: wide ? 22 : 19,
              fontStyle: FontStyle.italic,
              color: skin.body,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          [
            book.authorLine,
            ...book.series.map((s) => s.label),
          ].where((s) => s.isNotEmpty).join(' · '),
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(fontSize: 16, color: skin.muted),
        ),
      ],
    );
    final tabs = [
      (l.tabOverview, _Overview(book: book)),
      if (canEdit)
        (
          l.tabMetadata,
          // Neuer Schlüssel nach dem Speichern: das Formular startet vom frischen Stand
          MetadataForm(
            key: ValueKey('${book.id}-${book.updatedAt}'),
            book: book,
            onSaved: onChanged,
            guard: guard,
          ),
        ),
      (l.tabFiles, _Files(book: book, onChanged: onChanged)),
      (l.tabHistory, _History(book: book)),
    ];
    return Column(
      children: [
        Expanded(
          child: DefaultTabController(
            length: tabs.length,
            child: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 40 : 20,
                    8,
                    wide ? 40 : 20,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        cover,
                        SizedBox(width: wide ? 40 : 0, height: wide ? 0 : 20),
                        Flexible(
                          fit: FlexFit.loose,
                          child: Column(
                            crossAxisAlignment: wide
                                ? CrossAxisAlignment.start
                                : CrossAxisAlignment.stretch,
                            children: [
                              heading,
                              const SizedBox(height: 18),
                              BookActions(book: book, onChanged: onChanged),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      wide ? 40 : 8,
                      16,
                      wide ? 40 : 8,
                      0,
                    ),
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.center,
                      labelColor: skin.accent,
                      unselectedLabelColor: skin.muted,
                      indicatorColor: skin.accent,
                      dividerColor: skin.line,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        fontFamily: 'Inter',
                      ),
                      tabs: [for (final t in tabs) Tab(text: t.$1)],
                    ),
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  for (final t in tabs)
                    SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 40 : 20,
                        20,
                        wide ? 40 : 20,
                        40,
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: t.$2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        SaveBar(guard: guard),
      ],
    );
  }
}

/// Lesen, Herunterladen, Senden, Regal, Status, Sitzung nachtragen.
class BookActions extends StatelessWidget {
  const BookActions({super.key, required this.book, required this.onChanged});

  final BookDetail book;
  final void Function({bool coverChanged}) onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final progress = book.progress;
    final percent = progress?.percent.round() ?? 0;
    final read = progress?.status == ReadStatus.read;
    final audio = book.kind.isAudio;
    final primary = book.kind.isAudio
        ? l.listen
        : (percent > 0 && !read ? l.continueAt(percent) : l.read);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: () =>
              (book.kind.isAudio
                      ? openAudiobook(context, book)
                      : openReader(context, book))
                  .then((_) => onChanged()),
          icon: Icon(
            book.kind.isAudio ? Icons.play_arrow : Icons.menu_book_outlined,
          ),
          label: Text(primary),
        ),
        OutlinedButton.icon(
          onPressed: () => _download(context),
          icon: const Icon(Icons.download_outlined),
          label: Text(l.download),
        ),
        OfflineButton(book: book),
        OutlinedButton.icon(
          onPressed: () async {
            if (await run(
              context,
              () => context.repo.setWishlist(book.id, !book.onWishlist),
              success: book.onWishlist ? l.wishlistRemoved : l.wishlistAdded,
            ))
              onChanged();
          },
          icon: Icon(book.onWishlist ? Icons.bookmark : Icons.bookmark_outline),
          label: Text(book.onWishlist ? l.onWishlist : l.addToWishlist),
        ),
        OutlinedButton.icon(
          onPressed: () => shelvesSheet(context, book.id),
          icon: const Icon(Icons.collections_bookmark_outlined),
          label: Text(l.shelves),
        ),
        PopupMenuButton<String>(
          tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
          icon: const Icon(Icons.more_horiz),
          onSelected: (action) async {
            final repo = context.repo;
            switch (action) {
              case 'read' || 'unread':
                if (await run(
                  context,
                  () => repo.setStatus(
                    book.id,
                    action == 'read' ? ReadStatus.read : ReadStatus.unread,
                  ),
                ))
                  onChanged();
              case 'peek':
                await openReader(context, book, peek: true);
              case 'send':
                await sendToReaderDialog(context, book.id);
              case 'delete':
                if (await confirm(
                      context,
                      l.deleteBookConfirm(book.title),
                      action: l.delete,
                      danger: true,
                    ) &&
                    context.mounted &&
                    await run(
                      context,
                      () => repo.deleteBook(book.id),
                      success: l.bookDeleted,
                    ) &&
                    context.mounted) {
                  Navigator.of(context).pop(true);
                }
              case 'session':
                if (await addSessionDialog(
                  context,
                  book.id,
                  audio ? l.addListenSession : l.addSession,
                ))
                  onChanged();
            }
          },
          itemBuilder: (_) => [
            if (!read)
              PopupMenuItem(
                value: 'read',
                child: Text(audio ? l.markHeard : l.markRead),
              ),
            // Auch für angefangene Bücher: setzt den Fortschritt zurück
            if (progress != null && progress.status != ReadStatus.unread)
              PopupMenuItem(
                value: 'unread',
                child: Text(audio ? l.markUnheard : l.markUnread),
              ),
            if (!audio) ...[
              PopupMenuItem(value: 'peek', child: Text(l.peek)),
              PopupMenuItem(value: 'send', child: Text(l.sendToReader)),
            ],
            PopupMenuItem(
              value: 'session',
              child: Text(audio ? l.addListenSession : l.addSession),
            ),
            if (context.app.session.user!.isAdmin)
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  l.deleteBook,
                  style: const TextStyle(color: Skin.danger),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _download(BuildContext context) async {
    final repo = context.repo;
    for (final f in book.files) {
      final name = book.files.length > 1
          ? '${book.title} ${f.position + 1}.${f.format}'
          : '${book.title}.${f.format}';
      final ok = await run(context, () async {
        final bytes = Uint8List.fromList(
          await repo.file(book.id, position: f.position),
        );
        // Im Browser ein Download, in der App der Speichern-Dialog des Systems
        await FilePicker.saveFile(fileName: safeFileName(name), bytes: bytes);
      });
      if (!ok) return;
    }
  }
}

/// Dateiname ohne Zeichen, die Windows, macOS oder Android ablehnen.
String safeFileName(String name) =>
    name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();

/// Eckdaten eines Buchs als Zeilen „Bezeichnung – Wert“ (Buchseite und Info im Leser)
List<(String, String)> bookFacts(L l, BookDetail book) => [
  if (book.format != null) (l.format, book.format!),
  if (book.language != null) (l.language, book.language!),
  if (book.published != null) (l.published, displayDate(l, book.published!)),
  if (book.publisher != null) (l.publisher, book.publisher!),
  if (book.edition != null) (l.edition, book.edition!),
  if (book.pageCount != null) (l.pages, '${book.pageCount}'),
  if (book.durationMs != null)
    (l.duration, formatDuration(Duration(milliseconds: book.durationMs!))),
  if (book.abridgement != null)
    (l.abridgement, abridgementLabel(l, book.abridgement!)),
  if (book.narrators.isNotEmpty) (l.narrators, book.narrators.join(', ')),
  for (final role in creditRoles)
    if (book.credits[role] case final people? when people.isNotEmpty)
      (matchFieldLabel(l, role), people.join(', ')),
  if (book.isbn != null) (l.isbn, book.isbn!),
];

/// Eine Zeile der Eckdaten, unten durch eine Linie getrennt
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: skin.line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(color: skin.muted, fontSize: 14),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.book});

  final BookDetail book;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final rows = bookFacts(l, book);
    final repo = context.repo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RatingStars(bookId: book.id),
        const SizedBox(height: 16),
        if (book.description != null) ...[
          SelectableText(
            book.description!,
            style: TextStyle(
              fontFamily: 'EB Garamond',
              fontSize: 18,
              height: 1.55,
              color: skin.body,
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (book.series.isNotEmpty ||
            book.arcs.isNotEmpty ||
            book.tags.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in book.series)
                ActionChip(
                  avatar: Icon(
                    Icons.layers_outlined,
                    size: 16,
                    color: skin.accent,
                  ),
                  label: Text(s.label),
                  onPressed: () => openSeriesNamed(context, s.name),
                ),
              // Handlungsbogen: alle seine Hefte in Lesereihenfolge, quer durch die Reihen
              for (final (i, arc) in book.arcs.indexed)
                if (i < book.arcIds.length)
                  Tooltip(
                    message: l.storyArc,
                    child: ActionChip(
                      avatar: Icon(
                        Icons.timeline_outlined,
                        size: 16,
                        color: skin.accent,
                      ),
                      label: Text(arc.label),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LibraryPage(
                            title: arc.name,
                            query: BookQuery(
                              arcId: book.arcIds[i],
                              sort: BookSort.series,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              for (final t in book.tags)
                ActionChip(
                  avatar: Icon(
                    Icons.sell_outlined,
                    size: 16,
                    color: skin.accent,
                  ),
                  label: Text(t),
                  onPressed: () => _openSearch(context, t),
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        for (final (label, value) in rows) FactRow(label, value),
        if (book.seriesIds.isNotEmpty)
          BookStrip(
            title: l.moreFromSeries(book.series.first.name),
            exclude: book.id,
            load: () async => (await repo.books(
              BookQuery(seriesId: book.seriesIds.first, sort: BookSort.series),
              limit: 30,
            )).items,
          ),
        BookStrip(
          title: l.similarBooks,
          exclude: book.id,
          load: () async => (await repo.books(
            BookQuery(similarTo: book.id),
            limit: 20,
          )).items,
        ),
      ],
    );
  }

  void _openSearch(BuildContext context, String text) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LibraryPage(
            title: text,
            query: BookQuery(q: text),
          ),
        ),
      );
}

String formatBytes(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

/// Dateien nach CD-Ordnern, in Hörreihenfolge; ohne CD ist der Name `null`.
List<(String?, List<BookFile>)> discsOf(List<BookFile> files) {
  final out = <(String?, List<BookFile>)>[];
  for (final f in files) {
    // Bei einer einzigen Datei gibt es nichts zu gliedern
    final disc = files.length > 1 ? f.disc : null;
    if (out.isEmpty || out.last.$1 != disc) out.add((disc, []));
    out.last.$2.add(f);
  }
  return out;
}

String _fileInfo(BookFile f) => [
  formatBytes(f.size),
  if (f.durationMs != null)
    formatDuration(Duration(milliseconds: f.durationMs!)),
].join(' · ');

class _CopyPath extends StatelessWidget {
  const _CopyPath(this.path);

  final String path;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l.copyText,
    icon: const Icon(Icons.copy_outlined, size: 20),
    onPressed: () async {
      await Clipboard.setData(ClipboardData(text: path));
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l.copied)));
      }
    },
  );
}

class _FileTile extends StatelessWidget {
  const _FileTile(this.file, {required this.audio});

  final BookFile file;
  final bool audio;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        audio ? Icons.audio_file_outlined : Icons.description_outlined,
      ),
      title: Text(file.format.toUpperCase()),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_fileInfo(file), style: TextStyle(color: skin.muted)),
          if (file.path case final path?)
            SelectableText(
              path,
              style: TextStyle(color: skin.muted, fontSize: 12),
            ),
        ],
      ),
      trailing: file.path == null ? null : _CopyPath(file.path!),
    );
  }
}

/// Eine CD des Hörbuchs, aufklappbar; ihre Dateien stehen eingerückt darunter
class _Disc extends StatelessWidget {
  const _Disc(this.name, this.files, {required this.open});

  final String name;
  final List<BookFile> files;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final small = TextStyle(color: skin.muted, fontSize: 13);
    final size = files.fold(0, (sum, f) => sum + f.size);
    final ms = files.fold(0, (sum, f) => sum + (f.durationMs ?? 0));
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: skin.line)),
      ),
      child: ExpansionTile(
        initiallyExpanded: open,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(left: 40, bottom: 8),
        leading: Icon(Icons.album_outlined, color: skin.accent),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          l.discSummary(
            files.length,
            formatBytes(size),
            ms == 0 ? 'none' : formatDuration(Duration(milliseconds: ms)),
          ),
          style: small,
        ),
        children: [
          for (final f in files)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              // Den Dateinamen kennt nur der Admin
              title: Text(
                f.path?.split('/').last ?? l.track(f.position + 1),
                style: TextStyle(color: skin.body, fontSize: 15),
              ),
              subtitle: Text(_fileInfo(f), style: small),
              trailing: f.path == null ? null : _CopyPath(f.path!),
            ),
        ],
      ),
    );
  }
}

class _Files extends StatelessWidget {
  const _Files({required this.book, required this.onChanged});

  final BookDetail book;
  final void Function({bool coverChanged}) onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final user = context.app.session.user!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (disc, files)) in discsOf(book.files).indexed)
          if (disc == null)
            for (final f in files) _FileTile(f, audio: book.kind.isAudio)
          else
            _Disc(disc, files, open: i == 0),
        if ((user.isAdmin || user.canUpload) && book.files.length == 1) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _upload(context),
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(l.uploadNewVersion),
          ),
          const SizedBox(height: 8),
          Text(
            l.uploadNewVersionHint,
            style: TextStyle(color: skin.muted, fontSize: 13),
          ),
        ],
      ],
    );
  }

  Future<void> _upload(BuildContext context) async {
    final l = context.l;
    final repo = context.repo;
    final format = book.files.single.format;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [format],
    );
    final file = picked.firstOrNull;
    final length = await file?.length();
    if (file == null || length == null || !context.mounted) return;
    if (await run(
      context,
      () => repo.replaceFile(book.id, file.readAsByteStream(), length),
      success: l.saved,
    )) {
      onChanged(coverChanged: true);
    }
  }
}

/// Eigene Bewertung: ein Tipp setzt die Sterne, derselbe Stern noch einmal nimmt sie weg.
class _RatingStars extends StatefulWidget {
  const _RatingStars({required this.bookId});

  final int bookId;

  @override
  State<_RatingStars> createState() => _RatingStarsState();
}

class _RatingStarsState extends State<_RatingStars> {
  BookRating? _rating;

  @override
  void initState() {
    super.initState();
    context.repo.rating(widget.bookId).then((r) {
      if (mounted) setState(() => _rating = r);
    }, onError: (_) {});
  }

  Future<void> _set(int stars) async {
    final old = _rating;
    final next = BookRating(old?.stars == stars ? null : stars, old?.review);
    setState(() => _rating = next);
    if (!await run(
          context,
          () => context.repo.setRating(widget.bookId, next),
        ) &&
        mounted) {
      setState(() => _rating = old);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final stars = _rating?.stars ?? 0;
    return Row(
      children: [
        Text(l.yourRating, style: TextStyle(color: skin.muted, fontSize: 14)),
        const SizedBox(width: 8),
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: l.stars(i),
            visualDensity: VisualDensity.compact,
            onPressed: _rating == null ? null : () => _set(i),
            icon: Icon(
              i <= stars ? Icons.star : Icons.star_border,
              color: skin.accent,
            ),
          ),
      ],
    );
  }
}

/// Eigene Lese- bzw. Hörsitzungen zu diesem Buch
class _History extends StatelessWidget {
  const _History({required this.book});

  final BookDetail book;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Loader<List<ReadingSession>>(
      load: () => context.repo.readingSessions(book.id),
      builder: (context, sessions, _) {
        if (sessions.isEmpty)
          return Text(l.noSessions, style: TextStyle(color: skin.muted));
        final total = sessions.fold(Duration.zero, (sum, s) => sum + s.length);
        final date = MaterialLocalizations.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.sessionsTotal(sessions.length, formatDuration(total)),
              style: TextStyle(color: skin.muted),
            ),
            const SizedBox(height: 8),
            for (final s in sessions)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  book.kind.isAudio
                      ? Icons.headphones_outlined
                      : Icons.menu_book_outlined,
                  color: skin.accent,
                ),
                title: Text(
                  '${date.formatMediumDate(s.started)} · '
                  '${TimeOfDay.fromDateTime(s.started).format(context)}',
                ),
                subtitle: Text(
                  [
                    formatDuration(s.length),
                    if (s.from != null && s.to != null)
                      '${s.from!.round()} % – ${s.to!.round()} %',
                  ].join(' · '),
                  style: TextStyle(color: skin.muted),
                ),
              ),
          ],
        );
      },
    );
  }
}
