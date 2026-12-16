import 'dart:async';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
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
  final _books = <Book>[];
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  String? _cursor;
  bool _loading = false;
  bool _done = false;
  Object? _error;
  bool _grid = true;

  /// Verhindert, dass eine ältere, langsame Antwort eine neuere überschreibt.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _more();
    });
    if (!widget.searchFirst) _more();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _reset(BookQuery q) {
    setState(() {
      _query = q;
      _books.clear();
      _cursor = null;
      _done = false;
      _error = null;
      _loading = false;
      _generation++;
    });
    if (!widget.searchFirst || (q.q?.trim().isNotEmpty ?? false)) _more();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final page = await context.repo.books(_query, cursor: _cursor);
      if (!mounted || generation != _generation) return;
      setState(() {
        _books.addAll(page.items);
        _cursor = page.nextCursor;
        _done = page.nextCursor == null;
      });
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
    // Füllt die erste Seite den Bildschirm nicht, gleich weiterladen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !_done &&
          _error == null &&
          _scroll.hasClients &&
          _scroll.position.maxScrollExtent < 300) {
        _more();
      }
    });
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
                onSelected: (s) => _reset(_query.copyWith(sort: s)),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: BookSort.title,
                    child: Text(l.sortTitle),
                  ),
                  PopupMenuItem(
                    value: BookSort.added,
                    child: Text(l.sortAdded),
                  ),
                  PopupMenuItem(
                    value: BookSort.series,
                    child: Text(l.sortSeries),
                  ),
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
                      Text(switch (_query.sort) {
                        BookSort.title => l.sortTitle,
                        BookSort.added => l.sortAdded,
                        BookSort.series => l.sortSeries,
                        BookSort.recent => l.continueReading,
                      }, style: TextStyle(color: skin.body, fontSize: 13)),
                    ],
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
    if (_error != null && _books.isEmpty) {
      body = ErrorView(_error!, onRetry: () => _reset(_query));
    } else if (_books.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_books.isEmpty &&
        (!widget.searchFirst || (_query.q?.isNotEmpty ?? false))) {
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
            itemCount: _books.length,
            itemBuilder: (context, i) =>
                BookTile(book: _books[i], onChanged: () => _reset(_query)),
          );
        },
      );
    } else {
      body = ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
        itemCount: _books.length,
        itemBuilder: (context, i) =>
            BookRow(book: _books[i], onChanged: () => _reset(_query)),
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
          if (_loading && _books.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}
