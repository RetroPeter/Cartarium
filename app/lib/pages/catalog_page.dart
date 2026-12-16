import 'dart:async';

import 'package:flutter/material.dart' hide Page;

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import '../widgets/pager.dart';
import 'library_page.dart';
import 'shell.dart';

/// Übersicht aller Autoren oder Reihen mit Cover und Anzahl der Bücher.
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.catalog});

  final Catalog catalog;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  late final _pager = Pager<CatalogEntry>(_fetch)..watch(_scroll);
  Timer? _debounce;

  Future<Page<CatalogEntry>> _fetch(String? cursor) => context.repo.catalog(
    widget.catalog,
    q: _search.text.trim(),
    cursor: cursor,
  );

  @override
  void initState() {
    super.initState();
    _pager
      ..addListener(() => setState(() {}))
      ..more();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _pager.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    final pad = wide ? 40.0 : 16.0;
    final title = widget.catalog == Catalog.series ? l.navSeries : l.navAuthors;
    final items = _pager.items;

    final Widget body;
    if (_pager.error != null && items.isEmpty) {
      body = ErrorView(_pager.error!, onRetry: () => _pager.reset(_fetch));
    } else if (items.isEmpty && _pager.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (items.isEmpty) {
      body = EmptyView(l.noResults);
    } else {
      body = LayoutBuilder(
        builder: (context, box) {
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
              mainAxisExtent: tile * 1.5 + 54,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) =>
                _EntryTile(catalog: widget.catalog, entry: items[i]),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        // Auf breiten Bildschirmen ein Bereich der Seitenleiste, sonst eine Unterseite
        automaticallyImplyLeading: !wide,
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 8, pad, 12),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(
                  const Duration(milliseconds: 350),
                  () => _pager.reset(_fetch),
                );
              },
              decoration: InputDecoration(
                hintText: l.searchCatalogHint,
                prefixIcon: Icon(Icons.search, color: skin.muted),
                filled: true,
                fillColor: skin.panel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: skin.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: skin.line),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
          ),
          Expanded(child: body),
          if (_pager.loading && items.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.catalog, required this.entry});

  final Catalog catalog;
  final CatalogEntry entry;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Semantics(
      button: true,
      label: '${entry.name}, ${context.l.bookCount(entry.bookCount)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => openCatalogEntry(context, catalog, entry.id, entry.name),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCover(
              bookId: entry.coverBookId,
              title: entry.name,
              author: '',
              hasCover: entry.hasCover,
            ),
            const SizedBox(height: 8),
            Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              context.l.bookCount(entry.bookCount),
              style: TextStyle(fontSize: 12, color: skin.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bücher eines Autors (nach Titel) bzw. einer Reihe (nach Band)
Future<void> openCatalogEntry(
  BuildContext context,
  Catalog catalog,
  int id,
  String name,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => LibraryPage(
      title: name,
      query: switch (catalog) {
        Catalog.series => BookQuery(seriesId: id, sort: BookSort.series),
        Catalog.authors => BookQuery(authorId: id),
        Catalog.tags => BookQuery(tagId: id),
      },
    ),
  ),
);

/// Reihe nach Namen öffnen (Reihen-Chip auf der Buchseite)
Future<void> openSeriesNamed(BuildContext context, String name) async {
  final page = await context.repo.catalog(Catalog.series, q: name);
  if (!context.mounted) return;
  final match = page.items.where((e) => e.name == name).firstOrNull;
  if (match != null)
    await openCatalogEntry(context, Catalog.series, match.id, name);
}
