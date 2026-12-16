import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_dialogs.dart';

/// Auswahl von Ordnern im Bücherordner des Servers. Jeder angehakte Ordner wird
/// eine eigene Bibliothek; der Name ist vorbelegt und lässt sich ändern.
/// Ergebnis: Liste von (Name, Pfad), `null` = abgebrochen.
Future<List<(String, String)>?> pickLibraryFolders(BuildContext context) =>
    showDialog<List<(String, String)>>(
      context: context,
      builder: (_) => const _FolderPicker(),
    );

class _FolderPicker extends StatefulWidget {
  const _FolderPicker();

  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  FolderListing? _listing;
  Object? _error;
  bool _loading = true;
  // Pfad -> Name der neuen Bibliothek
  final _selected = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _open(null);
  }

  @override
  void dispose() {
    for (final c in _selected.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _open(String? path) async {
    setState(() => _loading = true);
    try {
      final listing = await context.repo.browseFolders(path);
      if (mounted)
        setState(() {
          _listing = listing;
          _error = null;
        });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(String path, String name, bool on) => setState(() {
    if (on) {
      _selected.putIfAbsent(path, () => TextEditingController(text: name));
    } else {
      _selected.remove(path)?.dispose();
    }
  });

  Future<void> _manual() async {
    final path = await promptText(context, context.l.enterPath, context.l.path);
    if (path == null || !mounted) return;
    final name = path
        .split(RegExp(r'[/\\]'))
        .lastWhere((s) => s.isNotEmpty, orElse: () => path);
    _toggle(path, name, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final listing = _listing;
    final inRoot = listing == null || listing.path == listing.root;
    // Anzeige relativ zum Bücherordner, z. B. „/books › Krimi“
    final crumbs = listing == null
        ? ''
        : listing.path == listing.root
        ? listing.root
        : '${listing.root} › ${listing.path.substring(listing.root.length + 1).replaceAll('/', ' › ')}';

    return AlertDialog(
      title: Text(l.addLibrary),
      content: SizedBox(
        width: 480,
        height: 460,
        child: _error != null && listing == null
            ? ErrorView(_error!, onRetry: () => _open(null))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.pickFoldersHint, style: TextStyle(color: skin.muted)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      IconButton(
                        tooltip: l.folderUp,
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: inRoot || _loading
                            ? null
                            : () => _open(
                                listing.path.substring(
                                  0,
                                  listing.path.lastIndexOf('/'),
                                ),
                              ),
                      ),
                      Expanded(
                        child: Text(
                          crumbs,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : listing!.folders.isEmpty
                        ? Center(child: Text(l.noSubfolders))
                        : ListView(
                            children: [
                              for (final f in listing.folders)
                                CheckboxListTile(
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: _selected.containsKey(f.path),
                                  onChanged: (on) =>
                                      _toggle(f.path, f.name, on ?? false),
                                  title: Text(f.name),
                                  secondary: f.hasChildren
                                      ? IconButton(
                                          tooltip: l.openFolder,
                                          icon: const Icon(Icons.chevron_right),
                                          onPressed: () => _open(f.path),
                                        )
                                      : null,
                                ),
                            ],
                          ),
                  ),
                  if (_selected.isNotEmpty) ...[
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    Text(
                      l.newLibraries(_selected.length),
                      style: TextStyle(color: skin.muted, fontSize: 12),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 140),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final MapEntry(key: path, value: name)
                              in _selected.entries)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextField(
                                controller: name,
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: path,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        // Ausweg, wenn der Ordner außerhalb des Bücherordners liegt
        TextButton(onPressed: _manual, child: Text(l.enterPath)),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, [
                  for (final MapEntry(key: path, value: name)
                      in _selected.entries)
                    (name.text.trim().isEmpty ? path : name.text.trim(), path),
                ]),
          child: Text(l.add),
        ),
      ],
    );
  }
}
