import 'package:flutter/material.dart' hide Page;

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../pages/shell.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'book_panel.dart';
import 'edit_guard.dart';
import 'bulk_panel.dart';

/// Höchstens so viele Bücher auf einmal bearbeiten (wie der Server bei `ids`)
const maxSelection = 500;

/// Felder für den Filter „Fehlt“, in der Reihenfolge der Chips
const missingFields = [
  'series',
  'cover',
  'language',
  'published',
  'description',
  'isbn',
  'publisher',
  'tags',
];

/// Öffnet den Editor: auf breiten Bildschirmen als Bereich der Seitenleiste, auf dem
/// Handy als eigene Seite. [ids]: nur diese Bücher (Auswahl aus der Bibliothek).
/// Endet, wenn der Editor wieder geschlossen ist (auf breiten Bildschirmen sofort: Dort
/// ersetzt er die Seite, und die baut sich beim Zurückkehren neu auf).
Future<void> openMetadataEditor(BuildContext context, {List<int>? ids}) async {
  final shell = Shell.of(context);
  if (MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint &&
      shell != null) {
    shell.openMetadata(ids);
  } else {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MetadataEditorPage(ids: ids)),
    );
  }
}

/// Metadaten vieler Bücher pflegen: Tabelle mit Suche und Filtern, rechts das Formular
/// für ein Buch oder die Sammelbearbeitung für die Auswahl.
class MetadataEditorPage extends StatefulWidget {
  const MetadataEditorPage({super.key, this.ids});

  final List<int>? ids;

  @override
  State<MetadataEditorPage> createState() => _MetadataEditorPageState();
}

class _MetadataEditorPageState extends State<MetadataEditorPage> {
  final _search = TextEditingController();
  late List<int>? _ids = widget.ids;
  int? _libraryId;
  BookSort _sort = BookSort.title;
  final _missing = <String>{};
  List<Library> _libraries = const [];

  List<BookDetail> _books = const [];
  String? _cursor;
  bool _loading = false;
  Object? _error;

  /// Angehakte Bücher (für die Sammelbearbeitung)
  late final _selected = <int>{...?widget.ids};

  /// Im Formular geöffnetes Buch
  int? _open;

  @override
  void initState() {
    super.initState();
    _reload();
    context.repo.libraries().then((l) {
      if (mounted) setState(() => _libraries = l);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _guard.dispose();
    _search.dispose();
    super.dispose();
  }

  BookQuery get _query => BookQuery(
    q: _search.text.trim().isEmpty ? null : _search.text.trim(),
    libraryId: _libraryId,
    sort: _sort,
  );

  Future<Page<BookDetail>> _page(String? cursor) => context.repo.metadataBooks(
    _query,
    missing: _missing,
    ids: _ids,
    cursor: cursor,
  );

  /// Lädt die Liste neu; Auswahl und offenes Buch bleiben, soweit sie noch passen
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _page(null);
      if (!mounted) return;
      setState(() {
        _books = page.items;
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    if (_cursor == null || _loading) return;
    setState(() => _loading = true);
    try {
      final page = await _page(_cursor);
      if (!mounted) return;
      setState(() {
        _books = [..._books, ...page.items];
        _cursor = page.nextCursor;
      });
    } catch (e) {
      if (mounted) showMessage(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Offene Änderungen im geöffneten Buch; der Editor fragt vor jedem Wechsel
  final _guard = EditGuard();

  /// Alle Treffer laden und anhaken (höchstens [maxSelection])
  Future<void> _selectAll() async {
    if (!await confirmLeave(context, _guard)) return;
    while (_cursor != null && _books.length < maxSelection && mounted) {
      await _more();
    }
    if (!mounted) return;
    setState(() {
      _selected
        ..clear()
        ..addAll(_books.take(maxSelection).map((b) => b.id));
      _open = null;
    });
  }

  Future<void> _toggle(int id) async {
    final closes =
        _open != null && !_selected.contains(id) && _selected.isNotEmpty;
    if (closes && !await confirmLeave(context, _guard)) return;
    setState(() {
      if (!_selected.remove(id) && _selected.length < maxSelection) {
        _selected.add(id);
      }
      // Ab zwei angehakten Büchern rechts die Sammelbearbeitung
      if (_selected.length >= 2) _open = null;
    });
  }

  List<BookDetail> get _selectedBooks => [
    for (final b in _books)
      if (_selected.contains(b.id)) b,
  ];

  Future<void> _openBook(int id, {required bool wide}) async {
    if (wide) {
      if (id != _open && !await confirmLeave(context, _guard)) return;
      setState(() => _open = id);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(context.l.navMetadata)),
          body: BookPanel(
            books: _books,
            index: _books.indexWhere((b) => b.id == id),
            onSaved: _reload,
          ),
        ),
      ),
    );
  }

  void _openBulk({required bool wide}) {
    if (wide) return setState(() => _open = null);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(context.l.bulkTitle(_selected.length))),
          body: BulkPanel(books: _selectedBooks, onSaved: _reload),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    final pad = wide ? 30.0 : 16.0;
    final open = _books.where((b) => b.id == _open).firstOrNull;
    final bulk = _selected.length >= 2 && open == null;
    final panel = !wide
        ? null
        : open != null
        ? BookPanel(
            key: ValueKey('book${open.id}${open.updatedAt}'),
            books: _books,
            index: _books.indexOf(open),
            guard: _guard,
            onNavigate: (b) => setState(() => _open = b.id),
            onClose: () => setState(() => _open = null),
            onSaved: _reload,
          )
        : bulk
        ? BulkPanel(
            key: ValueKey('bulk${_selected.length}${_books.hashCode}'),
            books: _selectedBooks,
            onClose: () => setState(_selected.clear),
            onSaved: _reload,
          )
        : null;

    final toolbar = Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 28 : 8, pad, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide) ...[
            Text(
              l.navMetadata,
              style: const TextStyle(
                fontFamily: 'Cinzel',
                fontSize: 30,
                fontWeight: FontWeight.w600,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              child: Text(
                l.metadataEditorHint,
                style: TextStyle(color: skin.muted, fontSize: 14),
              ),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: wide ? 300 : double.infinity,
                child: TextField(
                  controller: _search,
                  onSubmitted: (_) => _reload(),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l.searchHint,
                    prefixIcon: Icon(Icons.search, color: skin.muted),
                    isDense: true,
                  ),
                ),
              ),
              if (_ids != null)
                InputChip(
                  avatar: Icon(Icons.checklist, size: 16, color: skin.accent),
                  label: Text(l.metadataOnlySelection(_ids!.length)),
                  onDeleted: () {
                    setState(() => _ids = null);
                    _reload();
                  },
                ),
              if (_libraries.length > 1)
                PopupMenuButton<int?>(
                  tooltip: l.navLibrary,
                  onSelected: (id) {
                    setState(() => _libraryId = id);
                    _reload();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: null, child: Text(l.filterAll)),
                    for (final lib in _libraries)
                      PopupMenuItem(value: lib.id, child: Text(lib.name)),
                  ],
                  child: Chip(
                    avatar: Icon(
                      Icons.folder_outlined,
                      size: 16,
                      color: skin.accent,
                    ),
                    label: Text(
                      _libraries
                              .where((x) => x.id == _libraryId)
                              .firstOrNull
                              ?.name ??
                          l.metadataAllLibraries,
                    ),
                  ),
                ),
              PopupMenuButton<BookSort>(
                tooltip: l.sortBy,
                onSelected: (s) {
                  setState(() => _sort = s);
                  _reload();
                },
                itemBuilder: (_) => [
                  for (final (s, label) in [
                    (BookSort.title, l.sortTitle),
                    (BookSort.author, l.sortAuthor),
                    (BookSort.series, l.sortSeries),
                    (BookSort.added, l.sortAdded),
                  ])
                    CheckedPopupMenuItem(
                      value: s,
                      checked: _sort == s,
                      child: Text(label),
                    ),
                ],
                child: Chip(
                  avatar: Icon(Icons.sort, size: 16, color: skin.accent),
                  label: Text(switch (_sort) {
                    BookSort.author => l.sortAuthor,
                    BookSort.series => l.sortSeries,
                    BookSort.added => l.sortAdded,
                    _ => l.sortTitle,
                  }),
                ),
              ),
              for (final f in missingFields)
                ChoiceChip(
                  label: Text(l.metadataMissing(changeLabel(l, f))),
                  selected: _missing.contains(f),
                  onSelected: (on) {
                    setState(() => on ? _missing.add(f) : _missing.remove(f));
                    _reload();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _cursor == null
                    ? l.metadataCount(_books.length)
                    : l.metadataCountMore(_books.length),
                style: TextStyle(color: skin.muted, fontSize: 13),
              ),
              if (_selected.isNotEmpty)
                Text(
                  l.selectedCount(_selected.length),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              TextButton(
                onPressed: _books.isEmpty ? null : _selectAll,
                child: Text(l.selectAllResults),
              ),
              if (_selected.isNotEmpty)
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: Text(l.clearSelection),
                ),
            ],
          ),
        ],
      ),
    );

    Widget list;
    if (_error != null && _books.isEmpty) {
      list = ErrorView(_error!, onRetry: _reload);
    } else if (_books.isEmpty && _loading) {
      list = const Center(child: CircularProgressIndicator());
    } else if (_books.isEmpty) {
      list = EmptyView(l.noResults);
    } else {
      list = _BookTable(
        books: _books,
        selected: _selected,
        open: _open,
        compact: !wide || panel != null,
        hasMore: _cursor != null,
        loading: _loading,
        padding: pad,
        onToggle: _toggle,
        onOpen: (id) => _openBook(id, wide: wide),
        onMore: _more,
      );
    }

    final main = Column(
      children: [
        toolbar,
        Expanded(child: list),
        if (_loading && _books.isNotEmpty)
          const LinearProgressIndicator(minHeight: 2),
        if (!wide && _selected.isNotEmpty)
          SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: skin.panel,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: skin.line),
              ),
              child: Row(
                children: [
                  Text(
                    l.selectedCount(_selected.length),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => _selected.length == 1
                        ? _openBook(_selected.single, wide: false)
                        : _openBulk(wide: false),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(l.edit),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              title: Text(l.navMetadata),
              actions: const [AccountButton(), SizedBox(width: 8)],
            ),
      body: panel == null
          ? main
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: main),
                Container(
                  width: 460,
                  decoration: BoxDecoration(
                    color: skin.panel,
                    border: Border(left: BorderSide(color: skin.line)),
                  ),
                  child: panel,
                ),
              ],
            ),
    );
  }
}

/// Tabelle der Bücher; fehlende Angaben in Rot. Kompakt (neben dem Formular oder auf
/// dem Handy) nur die wichtigsten Spalten.
class _BookTable extends StatelessWidget {
  const _BookTable({
    required this.books,
    required this.selected,
    required this.open,
    required this.compact,
    required this.hasMore,
    required this.loading,
    required this.padding,
    required this.onToggle,
    required this.onOpen,
    required this.onMore,
  });

  final List<BookDetail> books;
  final Set<int> selected;
  final int? open;
  final bool compact;
  final bool hasMore;
  final bool loading;
  final double padding;
  final ValueChanged<int> onToggle;
  final ValueChanged<int> onOpen;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final missing = Theme.of(context).colorScheme.error;
    Widget cell(String? v, {int flex = 2, double? width}) {
      final text = (v ?? '').trim();
      final child = text.isEmpty
          ? Text('—', style: TextStyle(color: missing))
          : Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
      return width != null
          ? SizedBox(width: width, child: child)
          : Expanded(flex: flex, child: child);
    }

    Widget head(String t, {int flex = 2, double? width}) {
      final child = Text(
        t.toUpperCase(),
        style: TextStyle(
          fontFamily: 'Cinzel',
          fontSize: 11,
          letterSpacing: 1.2,
          color: skin.accent,
        ),
        overflow: TextOverflow.ellipsis,
      );
      return width != null
          ? SizedBox(width: width, child: child)
          : Expanded(flex: flex, child: child);
    }

    final header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: skin.panel,
        border: Border(bottom: BorderSide(color: skin.line)),
      ),
      child: Row(
        spacing: 12,
        children: [
          const SizedBox(width: 40),
          const SizedBox(width: 28),
          head(l.title, flex: 3),
          if (!compact) head(l.authors),
          head(l.series),
          head(l.seriesIndexShort, width: 44),
          if (!compact) ...[
            head(l.language, width: 64),
            head(l.published, width: 80),
            head(l.tags),
          ],
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: skin.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              header,
              Expanded(
                child: ListView.builder(
                  itemCount: books.length + (hasMore ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == books.length) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Center(
                          child: OutlinedButton(
                            onPressed: loading ? null : onMore,
                            child: Text(l.loadMore),
                          ),
                        ),
                      );
                    }
                    final b = books[i];
                    final on = selected.contains(b.id);
                    final main = b.series.firstOrNull;
                    return Material(
                      color: b.id == open
                          ? skin.accent.withValues(alpha: 0.14)
                          : on
                          ? skin.accent.withValues(alpha: 0.07)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () => onOpen(b.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: skin.line),
                            ),
                          ),
                          child: Row(
                            spacing: 12,
                            children: [
                              SizedBox(
                                width: 40,
                                child: Checkbox(
                                  value: on,
                                  semanticLabel: b.title,
                                  onChanged: (_) => onToggle(b.id),
                                ),
                              ),
                              BookCover(
                                bookId: b.id,
                                title: b.title,
                                author: b.authors.firstOrNull ?? '',
                                hasCover: b.hasCover,
                                width: 28,
                              ),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      b.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (compact)
                                      Text(
                                        b.authors.join(', '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: skin.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (!compact) cell(b.authors.join(', ')),
                              cell(main?.name),
                              cell(
                                main?.number == null
                                    ? null
                                    : formatNumber(main!.number!),
                                width: 44,
                              ),
                              if (!compact) ...[
                                cell(b.language, width: 64),
                                cell(
                                  b.published == null
                                      ? null
                                      : displayDate(l, b.published!),
                                  width: 80,
                                ),
                                cell(b.tags.join(', ')),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
