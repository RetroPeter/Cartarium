import 'dart:async';

import 'package:flutter/material.dart' hide Page;

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../../widgets/pager.dart';
import '../book_dialogs.dart';

/// Autoren, Reihen und Schlagwörter aufräumen: umbenennen, zusammenführen oder entfernen.
class NamesPage extends StatefulWidget {
  const NamesPage({super.key});

  @override
  State<NamesPage> createState() => _NamesPageState();
}

class _NamesPageState extends State<NamesPage> {
  Catalog _kind = Catalog.tags;
  String _query = '';
  Timer? _debounce;
  late final _pager = Pager<CatalogEntry>(_fetch)..more();

  Future<Page<CatalogEntry>> _fetch(String? cursor) =>
      context.repo.catalog(_kind, q: _query, cursor: cursor);

  void _reload() => _pager.reset(_fetch);

  @override
  void dispose() {
    _debounce?.cancel();
    _pager.dispose();
    super.dispose();
  }

  Future<void> _rename(CatalogEntry e) async {
    final l = context.l;
    final name = await promptText(
      context,
      l.renameName,
      l.renameNameHint,
      initial: e.name,
    );
    if (name == null || name == e.name || !mounted) return;
    if (await run(
      context,
      () => context.repo.renameCatalog(_kind, e.id, name),
      success: l.renamed,
    )) {
      _reload();
    }
  }

  Future<void> _remove(CatalogEntry e) async {
    final l = context.l;
    final ok = await confirm(
      context,
      l.removeNameConfirm(e.name, l.bookCount(e.bookCount)),
      action: l.remove,
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await run(
      context,
      () => context.repo.removeCatalog(_kind, e.id),
      success: l.nameRemoved,
    )) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(title: Text(l.sectionNames)),
      body: ListenableBuilder(
        listenable: _pager,
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) _pager.more();
            return false;
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<Catalog>(
                segments: [
                  ButtonSegment(value: Catalog.tags, label: Text(l.tags)),
                  ButtonSegment(
                    value: Catalog.authors,
                    label: Text(l.navAuthors),
                  ),
                  ButtonSegment(
                    value: Catalog.series,
                    label: Text(l.navSeries),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) {
                  setState(() => _kind = s.first);
                  _reload();
                },
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l.namesSearch,
                ),
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), () {
                    _query = v.trim();
                    _reload();
                  });
                },
              ),
              const SizedBox(height: 8),
              Text(l.namesIntro, style: TextStyle(color: skin.muted)),
              const SizedBox(height: 8),
              for (final e in _pager.items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.name),
                  subtitle: Text(
                    l.bookCount(e.bookCount),
                    style: TextStyle(color: skin.muted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l.renameName,
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _rename(e),
                      ),
                      IconButton(
                        tooltip: l.remove,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove(e),
                      ),
                    ],
                  ),
                  onTap: () => _rename(e),
                ),
              if (_pager.loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_pager.error != null)
                ErrorView(_pager.error!, onRetry: _pager.more),
            ],
          ),
        ),
      ),
    );
  }
}
