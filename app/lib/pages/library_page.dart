import 'dart:async';

import 'package:flutter/material.dart' hide Page;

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
    this.kinds = const {},
    this.searchFirst = false,
    this.title,
    this.query = const BookQuery(),
    this.manualShelf = false,
  });

  /// Fester Filter (z. B. nur Hörbücher); dann gibt es keine Auswahl nach Art.
  final BookKind? kind;

  /// Ohne festen Filter nur diese Arten, zur Auswahl bei mehr als einer; leer = alle
  final Set<BookKind> kinds;

  /// Welche Arten die Liste um [context] gerade zeigt; leer = alle oder keine Liste
  static Set<BookKind> kindsOf(BuildContext context) {
    final query = context.findAncestorStateOfType<_LibraryPageState>()?._query;
    return switch (query) {
      BookQuery(kind: final kind?) => {kind},
      BookQuery(:final kinds) => kinds,
      null => const {},
    };
  }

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
    final skin = context.skin;
    final on = _picked.contains(b.id);
    void toggle() => setState(() {
      if (!_picked.remove(b.id) && _picked.length < maxSelection) {
        _picked.add(b.id);
      }
    });
    // Rahmen etwas außerhalb der Kachel, damit er Titel und Autor nicht anschneidet
    const outset = 7.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          left: -outset,
          top: -outset,
          right: -outset,
          bottom: -outset,
          child: Semantics(
            checked: on,
            label: b.title,
            // Gewählt: kräftiger Rahmen und Schleier, damit es auch auf bunten Covern auffällt
            child: Material(
              color: on ? skin.fill.withValues(alpha: 0.3) : Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: on
                    ? BorderSide(color: skin.fill, width: 4)
                    : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: toggle,
                // Rechts oben, links steht die Zahl der Bände einer Reihe
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    margin: const EdgeInsets.all(4 + outset),
                    decoration: BoxDecoration(
                      color: skin.background,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(color: Color(0x80000000), blurRadius: 4),
                      ],
                    ),
                    child: Checkbox(
                      value: on,
                      activeColor: skin.fill,
                      checkColor: skin.onFill,
                      onChanged: (_) => toggle(),
                    ),
                  ),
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
    LibraryPage(kind: BookKind.audiodrama) => 'audiodramas',
    LibraryPage(kind: BookKind.comic) =>
      'comics-${widget.query.libraryId ?? 'all'}',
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
    kinds: widget.kinds,
    sort: _layout.sort,
    reverse: _layout.sort == null ? null : _layout.reverse,
    collapseSeries: _layout.collapseSeries,
  );
  late final _pager = Pager<Book>(_fetch)..watch(_scroll);
  final _scroll = ScrollController();
  final _search = TextEditingController();

  /// Handy: statt der Bücher die Reihen oder Autoren zeigen
  Catalog? _catalog;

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
          (BookKind.audiodrama, _) => l.navAudiodramas,
          (BookKind.comic, _) => l.navComics,
          (_, true) => l.navSearch,
          _ => l.navLibrary,
        };

    final settings = context.app.settings;
    final hidden = settings.hiddenKinds;
    // Handy: Pfeil neben der Suche klappt alles darunter ein; die App merkt sich die Stellung
    final open = wide || settings.libraryControlsOpen;
    final catalogSwitch =
        !wide &&
        widget.title == null &&
        !widget.searchFirst &&
        widget.kind == null;
    final active =
        _query.filter.count > 0 ||
        _query.kind != null ||
        (_catalog != null && !open);
    final showBooks = _catalog == null;

    final search = Row(
      children: [
        Expanded(
          child: TextField(
            controller: _search,
            autofocus: widget.searchFirst,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: showBooks ? l.searchHint : l.searchCatalogHint,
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
        ),
        if (!wide) ...[
          const SizedBox(width: 10),
          Badge(
            isLabelVisible: !open && active,
            smallSize: 9,
            backgroundColor: skin.accent,
            child: IconButton.outlined(
              tooltip: open ? l.hideControls : l.showControls,
              onPressed: () => settings.setLibraryControlsOpen(!open),
              icon: Icon(
                open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              ),
            ),
          ),
        ],
      ],
    );

    final sortMenu = PopupMenuButton<Object>(
      tooltip: l.sortBy,
      onSelected: (v) {
        // Neue Sortierung beginnt immer in ihrer üblichen Richtung
        final (sort, reverse) = v is BookSort
            ? (v, false)
            : (_query.sort, v == true);
        _reset(_query.copyWith(sort: sort, reverse: reverse));
        _saveLayout(_layout.copyWith(sort: sort, reverse: reverse));
      },
      itemBuilder: (_) => [
        for (final s in BookSort.values)
          if (s != BookSort.random)
            CheckedPopupMenuItem(
              value: s,
              checked: _query.sort == s,
              child: Text(sortLabel(l, s)),
            ),
        const PopupMenuDivider(),
        for (final (reverse, label) in [
          (false, l.sortAscending),
          (true, l.sortDescending),
        ])
          CheckedPopupMenuItem(
            value: reverse,
            checked: _query.reverse == reverse,
            child: Text(label),
          ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: skin.panel,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: skin.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _query.reverse ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16,
              color: skin.accent,
            ),
            const SizedBox(width: 6),
            Text(sortLabel(l, _query.sort), style: TextStyle(color: skin.body)),
            Icon(Icons.arrow_drop_down, color: skin.muted),
          ],
        ),
      ),
    );

    Widget tool(
      String tip,
      IconData icon,
      VoidCallback onTap, {
      bool on = false,
    }) => IconButton.outlined(
      tooltip: tip,
      isSelected: on,
      onPressed: onTap,
      // Aktiv im Goldton wie die gewählten Chips; von Haus aus wäre er fast schwarz
      style: on
          ? IconButton.styleFrom(
              backgroundColor: skin.fill,
              side: BorderSide(color: skin.fill),
            )
          : null,
      icon: Icon(icon, color: on ? skin.onFill : skin.muted),
    );

    final viewMenu = PopupMenuButton<Object>(
      tooltip: l.viewOptions,
      onSelected: (v) {
        if (v == 'grid') {
          _saveLayout(_layout.copyWith(grid: !_grid));
        } else if (v is CardSize) {
          _saveLayout(_layout.copyWith(cardSize: v, grid: true));
        } else if (v == 'number') {
          // Ein Schalter für alle Listen; die Kacheln hören selbst darauf
          _settings.setSeriesNumberOnCover(!_settings.seriesNumberOnCover);
        } else if (widget.query.seriesId == null) {
          final collapse = !_query.collapseSeries;
          _reset(_query.copyWith(collapseSeries: collapse));
          _saveLayout(_layout.copyWith(collapseSeries: collapse));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'grid',
          child: Text(_grid ? l.listView : l.gridView),
        ),
        const PopupMenuDivider(),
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
        const PopupMenuDivider(),
        if (widget.query.seriesId == null)
          CheckedPopupMenuItem(
            value: 'collapse',
            checked: _query.collapseSeries,
            child: Text(l.collapseSeries),
          ),
        CheckedPopupMenuItem(
          value: 'number',
          checked: _settings.seriesNumberOnCover,
          child: Text(l.seriesNumberOnCover),
        ),
      ],
      child: IgnorePointer(
        child: tool(
          l.viewOptions,
          _grid ? Icons.grid_view : Icons.view_list_outlined,
          () {},
        ),
      ),
    );

    // Zur Auswahl nur Arten, die diese Seite zeigt und die nicht ausgeblendet sind
    final offered =
        [
          (BookKind.ebook, l.kindEbook),
          (BookKind.comic, l.kindComic),
          (BookKind.audiobook, l.kindAudiobook),
          // Nur wer Hörspiele hat, bekommt den Filter dafür
          if (Shell.of(context)?.has(BookKind.audiodrama) ?? false)
            (BookKind.audiodrama, l.navAudiodramas),
        ].where(
          (k) =>
              !hidden.contains(k.$1) &&
              (widget.kinds.isEmpty || widget.kinds.contains(k.$1)),
        );
    final Widget kinds = widget.kind != null || offered.length < 2
        ? const SizedBox.shrink()
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (kind, label) in [(null, l.filterAll), ...offered])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _query.kind == kind,
                      onSelected: (_) => _reset(
                        kind == null
                            ? _query.copyWith(clearKind: true)
                            : _query.copyWith(kind: kind),
                      ),
                    ),
                  ),
              ],
            ),
          );
    final tools = <Widget>[
      Badge(
        isLabelVisible: _query.filter.count > 0,
        label: Text('${_query.filter.count}'),
        child: tool(l.filters, Icons.filter_list, _filter),
      ),
      const SizedBox(width: 6),
      viewMenu,
      const SizedBox(width: 6),
      tool(l.randomBook, Icons.casino_outlined, _random),
      if (_canEdit) ...[
        const SizedBox(width: 6),
        tool(
          l.select,
          Icons.checklist,
          () => setState(() {
            _picking = !_picking;
            _picked.clear();
          }),
          on: _picking,
        ),
      ],
    ];

    final options = <Widget>[
      if (catalogSwitch)
        SegmentedButton<Catalog?>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: null, label: Text(l.books)),
            ButtonSegment(value: Catalog.series, label: Text(l.navSeries)),
            ButtonSegment(value: Catalog.authors, label: Text(l.navAuthors)),
          ],
          selected: {_catalog},
          onSelectionChanged: (v) => setState(() {
            _catalog = v.first;
            _picking = false;
            _picked.clear();
          }),
        ),
      if (showBooks)
        // Breit passt alles in eine Zeile, auf dem Handy Art und Werkzeuge getrennt
        if (wide)
          Row(
            children: [
              Expanded(child: kinds),
              sortMenu,
              const SizedBox(width: 12),
              ...tools,
            ],
          )
        else ...[
          if (widget.kind == null) kinds,
          Row(
            children: [
              Flexible(child: sortMenu),
              const Spacer(),
              ...tools,
            ],
          ),
        ],
    ];

    // Eingeklappt: in einer Zeile, was gerade eingestellt ist
    final summary = [
      if (catalogSwitch)
        switch (_catalog) {
          Catalog.series => l.navSeries,
          Catalog.authors => l.navAuthors,
          _ => l.books,
        },
      if (showBooks) ...[
        switch (_query.kind) {
          BookKind.ebook => l.kindEbook,
          BookKind.comic => l.kindComic,
          BookKind.audiobook => l.kindAudiobook,
          BookKind.audiodrama => l.navAudiodramas,
          _ => l.filterAll,
        },
        sortLabel(l, _query.sort),
        if (_query.filter.count > 0) l.activeFilters(_query.filter.count),
      ],
    ].join(' · ');

    final controls = Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 28 : 8, pad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final o in options) ...[
                        const SizedBox(height: 12),
                        o,
                      ],
                    ],
                  )
                : InkWell(
                    onTap: () => settings.setLibraryControlsOpen(true),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                      child: Text(
                        summary,
                        style: TextStyle(color: skin.muted, fontSize: 12.5),
                      ),
                    ),
                  ),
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
          // Handy: feste Spaltenzahl, sonst runden Mittel und Groß beide auf 3 Spalten
          final columns = wide
              ? ((inner + spacing) /
                        (switch (_layout.cardSize) {
                              CardSize.small => 130,
                              CardSize.medium => 180,
                              CardSize.large => 240,
                            } +
                            spacing))
                    .ceil()
                    .clamp(2, 12)
              : switch (_layout.cardSize) {
                  CardSize.small => 4,
                  CardSize.medium => 3,
                  CardSize.large => 2,
                };
          final tile = (inner - spacing * (columns - 1)) / columns;
          // Reihe für Reihe: jede so hoch wie ihr höchstes Cover und ihr längster Titel
          final rows = (books.length + columns - 1) ~/ columns;
          return ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
            itemCount: rows,
            itemBuilder: (context, r) {
              final row = books.skip(r * columns).take(columns).toList();
              final square = row.every((b) => b.kind.isAudio);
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
          controls,
          Expanded(
            child: _catalog == null
                ? body
                : CatalogGrid(catalog: _catalog!, query: _query.q ?? ''),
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
