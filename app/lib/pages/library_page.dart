import 'dart:async';

import 'package:flutter/material.dart' hide Page;

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import '../widgets/pager.dart';
import 'catalog_page.dart';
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
  });

  /// Fester Filter (z. B. nur Hörbücher); dann gibt es keine Auswahl nach Art.
  final BookKind? kind;
  final bool searchFirst;

  /// Unterseite mit eigenem Titel und Zurück-Pfeil (Regal, Reihe, Genre)
  final String? title;
  final BookQuery query;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late BookQuery _query = widget.query.copyWith(kind: widget.kind);
  late final _pager = Pager<Book>(_fetch)..watch(_scroll);
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  bool _grid = true;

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
                onSelected: (s) =>
                    _reset(_query.copyWith(sort: s, reverse: false)),
                itemBuilder: (_) => [
                  for (final s in BookSort.values)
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
                onPressed: () =>
                    _reset(_query.copyWith(reverse: !_query.reverse)),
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
              IconButton(
                tooltip: _grid ? l.listView : l.gridView,
                onPressed: () => setState(() => _grid = !_grid),
                icon: Icon(
                  _grid ? Icons.view_list_outlined : Icons.grid_view,
                  color: skin.muted,
                ),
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
          // Spalten aus der Breite; Zeilenhöhe = Cover (2:3) plus zwei Zeilen Titel und eine Zeile Autor
          final spacing = wide ? 22.0 : 14.0;
          final inner = box.maxWidth - 2 * pad;
          final columns = ((inner + spacing) / ((wide ? 180 : 130) + spacing))
              .ceil()
              .clamp(2, 12);
          final tile = (inner - spacing * (columns - 1)) / columns;
          return GridView.builder(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 22,
              crossAxisSpacing: spacing,
              mainAxisExtent: tile * 1.5 + 64,
            ),
            itemCount: books.length,
            itemBuilder: (context, i) =>
                BookTile(book: books[i], onChanged: () => _reset(_query)),
          );
        },
      );
    } else {
      body = ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
        itemCount: books.length,
        itemBuilder: (context, i) =>
            BookRow(book: books[i], onChanged: () => _reset(_query)),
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
          controls,
          Expanded(child: body),
          if (_pager.loading && books.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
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
};
