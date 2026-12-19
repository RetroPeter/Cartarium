import 'dart:async';

import 'package:flutter/material.dart' hide Page;
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../core/app_settings.dart';
import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import '../widgets/pager.dart';
import '../metadata/editor_page.dart';
import 'catalog_page.dart';
import 'list_filter_sheet.dart';
import 'shell.dart';

/// Bücherliste mit Suche, Filtern, Sortierung, Raster- oder Listenansicht und
/// seitenweisem Nachladen. Dient als Bibliothek, Hörbücher, Suche und für Regale, Reihen, Genres.
class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    this.kind,
    this.searchFirst = false,
    this.title,
    this.query = const BookQuery(),
    this.manualShelf = false,
  });

  /// Fester Filter (z. B. nur Hörbücher); dann gibt es keine Auswahl nach Art.
  final BookKind? kind;
  final bool searchFirst;

  /// Unterseite mit eigenem Titel und Zurück-Pfeil (Regal, Reihe, Genre)
  final String? title;
  final BookQuery query;

  /// Das Regal aus [query] füllt der Benutzer selbst: Bücher lassen sich herausnehmen
  final bool manualShelf;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final _settings = context.app.settings;

  /// Auswahl für den Metadaten-Editor
  bool _picking = false;
  final _picked = <int>{};

  Widget _pickable(Book b, Widget child) {
    if (!_picking) return child;
    final on = _picked.contains(b.id);
    void toggle() => setState(() {
      if (!_picked.remove(b.id) && _picked.length < maxSelection) {
        _picked.add(b.id);
      }
    });
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: Semantics(
            checked: on,
            label: b.title,
            child: Material(
              color: on
                  ? context.skin.accent.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: toggle,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Checkbox(value: on, onChanged: (_) => toggle()),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Unter diesem Namen merkt sich das Gerät Sortierung und Ansicht; `null` = gar nicht
  late final String? _layoutKey = switch (widget) {
    LibraryPage(kind: BookKind.audiobook) => 'audiobooks',
    LibraryPage(searchFirst: true) => 'search',
    LibraryPage(title: null) => 'library-${widget.query.libraryId ?? 'all'}',
    LibraryPage(query: BookQuery(shelfId: final int id)) => 'shelf-$id',
    _ => null,
  };
  late final bool _canEdit =
      context.app.session.user!.isAdmin || context.app.session.user!.canEdit;

  late ListLayout _layout = _layoutKey == null
      ? const ListLayout()
      : _settings.listLayout(_layoutKey);
  late BookQuery _query = widget.query.copyWith(
    kind: widget.kind,
    sort: _layout.sort,
    reverse: _layout.sort == null ? null : _layout.reverse,
    collapseSeries: _layout.collapseSeries,
  );
  late final _pager = Pager<Book>(_fetch)..watch(_scroll);
  final _scroll = ScrollController();
  final _search = TextEditingController();

  /// Auf dem Handy schiebt sich der Kopf (Suche, Filter) beim Runterscrollen weg
  /// und kommt beim Hochscrollen zurück.
  bool _controlsShown = true;

  bool _onScroll(UserScrollNotification n) {
    final show = switch (n.direction) {
      ScrollDirection.forward => true,
      ScrollDirection.reverse => n.metrics.pixels <= 0,
      ScrollDirection.idle => n.metrics.pixels <= 0 || _controlsShown,
    };
    if (show != _controlsShown) setState(() => _controlsShown = show);
    return false;
  }

  Timer? _debounce;
  bool get _grid => _layout.grid;

  void _saveLayout(ListLayout layout) {
    setState(() => _layout = layout);
    final key = _layoutKey;
    if (key != null) unawaited(_settings.setListLayout(key, layout));
  }

  Future<void> _random() async {
    Book? book;
    if (!await run(context, () async {
          book = (await context.repo.books(
            _query.copyWith(sort: BookSort.random),
            limit: 1,
          )).items.firstOrNull;
        }) ||
        !mounted)
      return;
    final found = book;
    if (found == null) return showMessage(context, context.l.noResults);
    await openBook(context, found.id, onChanged: () => _reset(_query));
  }

  Future<void> _filter() async {
    final next = await showFilterSheet(context, _query.filter);
    if (next != null && mounted) _reset(_query.copyWith(filter: next));
  }

  Future<Page<Book>> _fetch(String? cursor) =>
      context.repo.books(_query, cursor: cursor);

  /// Die Suche lädt erst, wenn etwas eingegeben ist.
  bool get _hasQuery =>
      !widget.searchFirst || (_query.q?.trim().isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _pager.addListener(() => setState(() {}));
    if (_hasQuery) _pager.more();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pager.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Nur im selbst gefüllten Regal: Buch herausnehmen und Liste neu laden
  VoidCallback? _remover(Book b) => widget.manualShelf
      ? () async {
          if (await run(
            context,
            () => context.repo.removeFromShelf(widget.query.shelfId!, b.id),
          )) {
            _reset(_query);
          }
        }
      : null;

  void _reset(BookQuery q) {
    _query = q;
    _pager.reset(_fetch, load: _hasQuery);
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _reset(_query.copyWith(q: text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    final pad = wide ? 40.0 : 16.0;
    final title =
        widget.title ??
        switch ((widget.kind, widget.searchFirst)) {
          (BookKind.audiobook, _) => l.navAudiobooks,
          (_, true) => l.navSearch,
          _ => l.navLibrary,
        };

    final hidden = context.app.settings.hiddenKinds;
    final controls = Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 28 : 8, pad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            autofocus: widget.searchFirst,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: l.searchHint,
              prefixIcon: Icon(Icons.search, color: skin.muted),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: skin.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: skin.line),
              ),
              filled: true,
              fillColor: skin.panel,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.kind == null)
                for (final (kind, label) in [
                  (null, l.filterAll),
                  (BookKind.ebook, l.kindEbook),
                  (BookKind.comic, l.kindComic),
                  (BookKind.audiobook, l.kindAudiobook),
                ])
                  if (!hidden.contains(kind))
                    ChoiceChip(
                      label: Text(label),
                      selected: _query.kind == kind,
                      onSelected: (_) => _reset(
                        kind == null
                            ? _query.copyWith(clearKind: true)
                            : _query.copyWith(kind: kind),
                      ),
                    ),
              PopupMenuButton<BookSort>(
                tooltip: l.sortBy,
                initialValue: _query.sort,
                // Neue Sortierung beginnt immer in ihrer üblichen Richtung
                onSelected: (s) {
                  _reset(_query.copyWith(sort: s, reverse: false));
                  _saveLayout(_layout.copyWith(sort: s, reverse: false));
                },
                itemBuilder: (_) => [
                  for (final s in BookSort.values)
                    if (s != BookSort.random)
                      PopupMenuItem(value: s, child: Text(sortLabel(l, s))),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sort, size: 18, color: skin.muted),
                      const SizedBox(width: 6),
                      Text(
                        sortLabel(l, _query.sort),
                        style: TextStyle(color: skin.body, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: l.reverseOrder,
                isSelected: _query.reverse,
                onPressed: () {
                  _reset(_query.copyWith(reverse: !_query.reverse));
                  _saveLayout(
                    _layout.copyWith(
                      sort: _query.sort,
                      reverse: _query.reverse,
                    ),
                  );
                },
                icon: Icon(Icons.swap_vert, color: skin.muted),
                selectedIcon: Icon(Icons.swap_vert, color: skin.accent),
              ),
              // Auf dem Handy gibt es keine Seitenleiste: Reihen und Autoren von hier
              if (!wide &&
                  widget.title == null &&
                  !widget.searchFirst &&
                  widget.kind == null)
                for (final (catalog, icon, label) in [
                  (Catalog.series, Icons.layers_outlined, l.navSeries),
                  (Catalog.authors, Icons.people_outline, l.navAuthors),
                ])
                  ActionChip(
                    avatar: Icon(icon, size: 16, color: skin.accent),
                    label: Text(label),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CatalogPage(catalog: catalog),
                      ),
                    ),
                  ),
              if (_canEdit)
                IconButton(
                  tooltip: l.select,
                  onPressed: () => setState(() {
                    _picking = !_picking;
                    _picked.clear();
                  }),
                  icon: Icon(
                    Icons.checklist,
                    color: _picking ? skin.accent : skin.muted,
                  ),
                ),
              Badge(
                isLabelVisible: _query.filter.count > 0,
                label: Text('${_query.filter.count}'),
                child: IconButton(
                  tooltip: l.filters,
                  onPressed: _filter,
                  icon: Icon(
                    Icons.filter_list,
                    color: _query.filter.count > 0 ? skin.accent : skin.muted,
                  ),
                ),
              ),
              IconButton(
                tooltip: _grid ? l.listView : l.gridView,
                onPressed: () => _saveLayout(_layout.copyWith(grid: !_grid)),
                icon: Icon(
                  _grid ? Icons.view_list_outlined : Icons.grid_view,
                  color: skin.muted,
                ),
              ),
              PopupMenuButton<Object>(
                tooltip: l.viewOptions,
                icon: Icon(Icons.tune, color: skin.muted),
                onSelected: (v) {
                  if (v is CardSize) {
                    _saveLayout(_layout.copyWith(cardSize: v, grid: true));
                  } else if (widget.query.seriesId == null) {
                    final collapse = !_query.collapseSeries;
                    _reset(_query.copyWith(collapseSeries: collapse));
                    _saveLayout(_layout.copyWith(collapseSeries: collapse));
                  }
                },
                itemBuilder: (_) => [
                  for (final (size, label) in [
                    (CardSize.small, l.cardSmall),
                    (CardSize.medium, l.cardMedium),
                    (CardSize.large, l.cardLarge),
                  ])
                    CheckedPopupMenuItem(
                      value: size,
                      checked: _grid && _layout.cardSize == size,
                      child: Text('${l.cardSize}: $label'),
                    ),
                  if (widget.query.seriesId == null) ...[
                    const PopupMenuDivider(),
                    CheckedPopupMenuItem(
                      value: 'collapse',
                      checked: _query.collapseSeries,
                      child: Text(l.collapseSeries),
                    ),
                  ],
                ],
              ),
              IconButton(
                tooltip: l.randomBook,
                onPressed: _random,
                icon: Icon(Icons.casino_outlined, color: skin.muted),
              ),
            ],
          ),
        ],
      ),
    );

    Widget body;
    final books = _pager.items;
    if (_pager.error != null && books.isEmpty) {
      body = ErrorView(_pager.error!, onRetry: () => _reset(_query));
    } else if (books.isEmpty && _pager.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (books.isEmpty && _hasQuery) {
      body = EmptyView(l.noResults);
    } else if (_grid) {
      body = LayoutBuilder(
        builder: (context, box) {
          // Spalten aus der Breite
          final spacing = wide ? 22.0 : 14.0;
          final inner = box.maxWidth - 2 * pad;
          final target = switch (_layout.cardSize) {
            CardSize.small => wide ? 130 : 96,
            CardSize.medium => wide ? 180 : 130,
            CardSize.large => wide ? 240 : 170,
          };
          final columns = ((inner + spacing) / (target + spacing)).ceil().clamp(
            2,
            12,
          );
          final tile = (inner - spacing * (columns - 1)) / columns;
          // Reihe für Reihe: jede so hoch wie ihr höchstes Cover und ihr längster Titel
          final rows = (books.length + columns - 1) ~/ columns;
          return ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
            itemCount: rows,
            itemBuilder: (context, r) {
              final row = books.skip(r * columns).take(columns).toList();
              final square = row.every((b) => b.kind == BookKind.audiobook);
              return Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: spacing,
                  children: [
                    for (final b in row)
                      SizedBox(
                        width: tile,
                        child: _pickable(
                          b,
                          BookTile(
                            book: b,
                            frame: square ? 1 : 2 / 3,
                            onChanged: () => _reset(_query),
                            onRemove: _remover(b),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      );
    } else {
      body = ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
        itemCount: books.length,
        itemBuilder: (context, i) => _pickable(
          books[i],
          BookRow(
            book: books[i],
            onChanged: () => _reset(_query),
            onRemove: _remover(books[i]),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: (widget.title != null || !wide)
          ? AppBar(
              title: Text(title),
              actions: [
                if (widget.title == null) const AccountButton(),
                const SizedBox(width: 8),
              ],
            )
          : null,
      body: Column(
        children: [
          if (wide && widget.title == null)
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 28, pad, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cinzel',
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (wide)
            controls
          else
            ClipRect(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.bottomCenter,
                heightFactor: _controlsShown ? 1 : 0,
                child: controls,
              ),
            ),
          Expanded(
            child: NotificationListener<UserScrollNotification>(
              onNotification: wide ? null : _onScroll,
              child: body,
            ),
          ),
          if (_pager.loading && books.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
          if (_picking)
            SafeArea(
              top: false,
              child: Container(
                margin: EdgeInsets.fromLTRB(pad, 6, pad, 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: skin.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: skin.line),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l.selectedCount(_picked.length),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextButton(
                      onPressed: () => setState(
                        () => _picked.addAll(
                          books.take(maxSelection).map((b) => b.id),
                        ),
                      ),
                      child: Text(l.selectAll),
                    ),
                    FilledButton.icon(
                      onPressed: _picked.isEmpty
                          ? null
                          : () {
                              final ids = _picked.toList();
                              setState(() {
                                _picking = false;
                                _picked.clear();
                              });
                              openMetadataEditor(context, ids: ids);
                            },
                      icon: const Icon(Icons.edit_note),
                      label: Text(l.openInMetadata),
                    ),
                    IconButton(
                      tooltip: l.close,
                      onPressed: () => setState(() {
                        _picking = false;
                        _picked.clear();
                      }),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String sortLabel(L l, BookSort sort) => switch (sort) {
  BookSort.title => l.sortTitle,
  BookSort.author => l.sortAuthor,
  BookSort.series => l.sortSeries,
  BookSort.added => l.sortAdded,
  BookSort.published => l.sortPublished,
  BookSort.recent => l.sortRecent,
  BookSort.progress => l.sortProgress,
  BookSort.rating => l.sortRating,
  BookSort.length => l.sortLength,
  BookSort.random => l.randomBook,
};
