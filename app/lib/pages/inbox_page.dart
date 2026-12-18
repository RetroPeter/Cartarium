import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_page.dart' show formatBytes;
import '../metadata/match.dart';
import '../metadata/match_panel.dart';

/// Eingangsordner: neue Dateien hochladen, Metadaten suchen und in eine Bibliothek übernehmen.
class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  // Gewählte Metadaten je Eintrag (Pfad im Eingang)
  final _chosen = <String, MetadataResult>{};
  // Neuer Schlüssel lädt die Liste neu
  int _generation = 0;

  void _refresh() => setState(() => _generation++);

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final user = context.app.session.user!;
    final canSearch = user.isAdmin || user.canEdit;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.inbox),
        actions: [
          IconButton(
            tooltip: l.uploadToInbox,
            icon: const Icon(Icons.upload_file),
            onPressed: _upload,
          ),
        ],
      ),
      body: Loader<(List<InboxItem>, List<Library>)>(
        key: ValueKey(_generation),
        load: () async {
          final repo = context.repo;
          return (await repo.inbox(), await repo.libraries());
        },
        builder: (context, data, _) {
          final (items, libraries) = data;
          if (items.isEmpty) return EmptyView(l.inboxEmpty);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final item in items)
                _InboxTile(
                  item: item,
                  chosen: _chosen[item.path],
                  onSearch: canSearch ? () => _search(item) : null,
                  onForget: () => setState(() => _chosen.remove(item.path)),
                  onImport: libraries.isEmpty
                      ? null
                      : () => _import(item, libraries),
                  onDelete: user.isAdmin ? () => _delete(item) : null,
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _search(InboxItem item) async {
    final result = await showMatchDialog<MetadataResult>(
      context,
      target: MatchTarget(
        title: item.title ?? item.path.split('/').last,
        authors: item.authors,
      ),
      result: (hit, _) => hit,
    );
    if (result != null && mounted) {
      setState(() => _chosen[item.path] = result);
    }
  }

  Future<void> _import(InboxItem item, List<Library> libraries) async {
    final l = context.l;
    final repo = context.repo;
    final library = libraries.length == 1
        ? libraries.single
        : await showDialog<Library>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(l.importInto),
              children: [
                for (final lib in libraries)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, lib),
                    child: Text(lib.name),
                  ),
              ],
            ),
          );
    if (library == null || !mounted) return;
    if (await run(
      context,
      () => repo.importInbox(item.path, library.id, _chosen[item.path]),
      success: l.imported(library.name),
    )) {
      _chosen.remove(item.path);
      _refresh();
    }
  }

  Future<void> _delete(InboxItem item) async {
    final l = context.l;
    final repo = context.repo;
    final ok = await confirm(
      context,
      l.deleteInboxItem(item.path),
      action: l.delete,
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await run(context, () => repo.deleteInbox(item.path))) _refresh();
  }

  Future<void> _upload() async {
    final l = context.l;
    final repo = context.repo;
    final picked = await FilePicker.pickFiles();
    if (!mounted) return;
    for (final file in picked) {
      final length = await file.length();
      if (length == null || !mounted) return;
      final ok = await run(
        context,
        () => repo.uploadToInbox(file.name, file.readAsByteStream(), length),
        success: l.uploaded(file.name),
      );
      if (!ok) break;
    }
    if (picked.isNotEmpty) _refresh();
  }
}

class _InboxTile extends StatelessWidget {
  const _InboxTile({
    required this.item,
    required this.chosen,
    required this.onSearch,
    required this.onForget,
    required this.onImport,
    required this.onDelete,
  });

  final InboxItem item;
  final MetadataResult? chosen;
  final VoidCallback? onSearch;
  final VoidCallback onForget;
  final VoidCallback? onImport;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final chosen = this.chosen;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.title ?? item.path,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (item.authors.isNotEmpty) item.authors.join(', '),
                ?item.series,
                '${item.format.toUpperCase()} · ${formatBytes(item.size)}',
                item.path,
              ].join(' · '),
              style: TextStyle(color: skin.muted, fontSize: 12),
            ),
            if (chosen != null) ...[
              const SizedBox(height: 10),
              InputChip(
                avatar: Icon(Icons.auto_fix_high, color: skin.accent),
                label: Text(
                  l.importAs(
                    [chosen.title, ...chosen.authors.take(1)].join(' – '),
                  ),
                ),
                onDeleted: onForget,
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onSearch case final search?)
                  OutlinedButton.icon(
                    onPressed: search,
                    icon: const Icon(Icons.travel_explore),
                    label: Text(l.searchMetadata),
                  ),
                FilledButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.move_to_inbox),
                  label: Text(l.importToLibrary),
                ),
                if (onDelete case final delete?)
                  TextButton.icon(
                    onPressed: delete,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l.delete),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
