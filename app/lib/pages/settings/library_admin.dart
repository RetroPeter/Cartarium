import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../theme/skin.dart';
import '../../widgets/book_tiles.dart';
import '../../widgets/common.dart';
import '../../metadata/auto_match_settings.dart';
import '../library_picker.dart';
import 'library_list.dart';
import 'library_overlap.dart';

/// Bibliotheken anlegen, einlesen und entfernen (nur Admins).
class LibrariesPage extends StatelessWidget {
  const LibrariesPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l.libraries)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: const [_Libraries()],
    ),
  );
}

/// Hinweis „N Bücher nicht mehr vorhanden“ mit Ignorieren, Alle löschen und Liste.
class _MissingBooks extends StatefulWidget {
  const _MissingBooks();

  @override
  State<_MissingBooks> createState() => _MissingBooksState();
}

class _MissingBooksState extends State<_MissingBooks> {
  late Future<MissingBooks> _future = context.repo.missingBooks();
  bool _expanded = false;

  void _reload() => setState(() => _future = context.repo.missingBooks());

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return FutureBuilder<MissingBooks>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null || data.items.isEmpty) return const SizedBox.shrink();
        final count = data.items.length;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          decoration: BoxDecoration(
            color: skin.warnBackground,
            border: Border.all(color: skin.warnLine),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: skin.accent,
                    size: 26,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.missingTitle(count),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.missingBody,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (await run(context, context.repo.ignoreMissing))
                        _reload();
                    },
                    icon: const Icon(Icons.visibility_off_outlined),
                    label: Text(l.ignore),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Skin.danger,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      if (!await confirm(
                        context,
                        l.deleteMissingConfirm(count),
                        action: l.deleteAll,
                        danger: true,
                      ))
                        return;
                      if (context.mounted &&
                          await run(
                            context,
                            () => context.repo.deleteMissing(),
                          ))
                        _reload();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l.deleteAll),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(_expanded ? l.hideList : l.showList),
                ),
              ),
              if (_expanded)
                for (final b in data.items)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.path ?? b.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ),
                      IconButton(
                        tooltip: l.delete,
                        icon: Icon(
                          Icons.delete_outline,
                          color: skin.muted,
                          size: 20,
                        ),
                        onPressed: () async {
                          if (!await confirm(
                            context,
                            l.deleteMissingConfirm(1),
                            action: l.delete,
                            danger: true,
                          ))
                            return;
                          if (context.mounted &&
                              await run(
                                context,
                                () => context.repo.deleteMissing(id: b.id),
                              ))
                            _reload();
                        },
                      ),
                    ],
                  ),
            ],
          ),
        );
      },
    );
  }
}

/// Bibliotheken mit Scan-Status. Läuft ein Scan, wird alle paar Sekunden nachgesehen –
/// nicht öfter, damit eine offene Seite den Server bei großen Scans nicht beschäftigt.
class _Libraries extends StatefulWidget {
  const _Libraries();

  @override
  State<_Libraries> createState() => _LibrariesState();
}

class _LibrariesState extends State<_Libraries> {
  List<Library>? _libraries;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final libs = await context.repo.libraries();
      if (!mounted) return;
      setState(() {
        _libraries = libs;
        _error = null;
      });
      _poll?.cancel();
      if (libs.any((l) => l.busy))
        _poll = Timer(const Duration(seconds: 4), _load);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _add() async {
    final picked = await pickLibraryFolders(context);
    if (picked == null || !mounted) return;
    final l = context.l;
    final repo = context.repo;
    // Vor doppelt eingelesenen Büchern warnen: auch gewählte Ordner untereinander zählen
    final known = [
      for (final lib in _libraries ?? const <Library>[]) (lib.name, lib.paths),
    ];
    final clashes = <String>[];
    for (final (:name, :path, mode: _) in picked) {
      final other = overlappingLibrary(path, known);
      if (other != null) clashes.add('• ${l.libraryOverlapItem(path, other)}');
      known.add((name, [path]));
    }
    if (clashes.isNotEmpty &&
        !await confirm(
          context,
          l.libraryOverlapConfirm(clashes.join('\n')),
          action: l.libraryOverlapAction,
        )) {
      return;
    }
    if (!mounted) return;
    // Jeder Ordner eine eigene Bibliothek
    if (await run(context, () async {
      for (final (:name, :path, :mode) in picked) {
        await repo.createLibrary(
          name,
          [path],
          kind: mode.kind,
          audioUnit: mode.unit,
        );
      }
    }))
      _load();
  }

  Future<void> _modeSettings(Library lib) async {
    final l = context.l;
    final picked = await showDialog<LibraryMode>(
      context: context,
      builder: (_) => _ModeDialog(lib),
    );
    if (picked == null || !mounted) return;
    // Hörbuch ↔ Hörspiel ist nur ein Etikett; jede andere neue Art liest neu ein
    final relabel = lib.kind?.isAudio == true && picked.kind.isAudio;
    final question = picked.kind != lib.kind && !relabel
        ? l.libraryKindChangeConfirm(libraryKindName(l, picked.kind))
        : picked.kind.isAudio && picked.unit != lib.audioUnit
        ? l.audioUnitChangeConfirm
        : null;
    if (question != null &&
        !await confirm(context, question, action: l.audioUnitChangeAction)) {
      return;
    }
    if (mounted &&
        await run(
          context,
          () => context.repo.setLibraryMode(lib.id, picked.kind, picked.unit),
        ))
      _load();
  }

  Future<void> _act(Library lib, LibraryAction action) async {
    final l = context.l;
    switch (action) {
      case LibraryAction.mode:
        await _modeSettings(lib);
      case LibraryAction.autoMatch:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AutoMatchSettingsPage(library: lib),
          ),
        );
      case LibraryAction.scan:
        if (await run(context, () => context.repo.scanLibrary(lib.id))) _load();
      case LibraryAction.reread:
        if (!await confirm(
          context,
          l.rereadLibraryConfirm(lib.name),
          action: l.rereadLibraryAction,
          danger: true,
        ))
          return;
        if (mounted &&
            await run(context, () => context.repo.rereadLibrary(lib.id)))
          _load();
      case LibraryAction.delete:
        if (!await confirm(
          context,
          l.deleteLibraryConfirm(lib.name),
          action: l.delete,
          danger: true,
        ))
          return;
        if (mounted &&
            await run(context, () => context.repo.deleteLibrary(lib.id)))
          _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    if (_error != null) return ErrorView(_error!, onRetry: _load);
    final libs = _libraries;
    if (libs == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LibraryList(libraries: libs, onAction: _act),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(l.addLibrary),
        ),
      ],
    );
  }
}

/// Art der Bibliothek und bei Hörbibliotheken, was ein Titel ist
class _ModeDialog extends StatefulWidget {
  const _ModeDialog(this.library);

  final Library library;

  @override
  State<_ModeDialog> createState() => _ModeDialogState();
}

class _ModeDialogState extends State<_ModeDialog> {
  late BookKind? _kind = widget.library.kind;
  late AudioUnit _unit = widget.library.audioUnit;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final kind = _kind;
    return AlertDialog(
      title: Text(widget.library.name),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kind == null) ...[
                Text(l.libraryKindMissingOne),
                const SizedBox(height: 16),
              ],
              LibraryKindChoice(kind, (k) => setState(() => _kind = k)),
              if (kind != null && kind.isAudio) ...[
                const SizedBox(height: 20),
                AudioUnitChoice(_unit, (u) => setState(() => _unit = u)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: kind == null
              ? null
              : () => Navigator.pop(context, (kind: kind, unit: _unit)),
          child: Text(l.save),
        ),
      ],
    );
  }
}

/// Mögliche Doppelte (gleiche ISBN oder gleicher Titel und Autor).
class DuplicatesPage extends StatelessWidget {
  const DuplicatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(title: Text(l.sectionDuplicates)),
      body: Loader<List<(DuplicateGroup, List<BookDetail>)>>(
        load: () async {
          final repo = context.repo;
          final groups = await repo.duplicates();
          return [
            for (final g in groups.take(100))
              (g, await Future.wait(g.bookIds.map(repo.book))),
          ];
        },
        builder: (context, groups, reload) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _MissingBooks(),
            const SizedBox(height: 16),
            if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(l.noDuplicates)),
              ),
            for (final (g, books) in groups)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.reason == 'isbn' ? l.duplicateIsbn : l.duplicateTitle,
                        style: TextStyle(color: skin.muted, fontSize: 12),
                      ),
                      for (final b in books)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(b.title),
                          subtitle: Text(
                            [b.authorLine, ?b.format].join(' · '),
                            style: TextStyle(color: skin.muted),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              openBook(context, b.id, onChanged: reload),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
