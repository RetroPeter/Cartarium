import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/repository.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../theme/skin.dart';
import '../../widgets/book_tiles.dart';
import '../../widgets/common.dart';
import '../../metadata/auto_match_settings.dart';
import '../library_picker.dart';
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
      // Scan fertig: Menü und Startseite sollen die neuen Bücher sofort kennen
      final wasBusy = _libraries?.any((l) => l.busy) ?? false;
      if (wasBusy && !libs.any((l) => l.busy))
        Repository.librariesChanged.value++;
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
    for (final (:name, :path, audio: _) in picked) {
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
      for (final (:name, :path, :audio) in picked) {
        await repo.createLibrary(
          name,
          [path],
          audioKind: audio.kind,
          audioUnit: audio.unit,
        );
      }
    }))
      _load();
  }

  Future<void> _audioSettings(Library lib) async {
    final l = context.l;
    final picked = await showDialog<AudioMode>(
      context: context,
      builder: (_) => _AudioDialog(lib),
    );
    if (picked == null || !mounted) return;
    // Anders aufteilen liest neu ein; dabei geht ein Teil des Hörstands verloren
    if (picked.unit != lib.audioUnit &&
        !await confirm(
          context,
          l.audioUnitChangeConfirm,
          action: l.audioUnitChangeAction,
        )) {
      return;
    }
    if (mounted &&
        await run(
          context,
          () => context.repo.setLibraryAudio(lib.id, picked.kind, picked.unit),
        ))
      _load();
  }

  /// Andere Bibliothek, deren Ordner sich mit einem Ordner von [lib] überschneidet
  static String? _overlap(Library lib, List<Library> all) {
    final others = [
      for (final o in all)
        if (o.id != lib.id) (o.name, o.paths),
    ];
    for (final path in lib.paths) {
      if (overlappingLibrary(path, others) case final name?) return name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    if (_error != null) return ErrorView(_error!, onRetry: _load);
    final libs = _libraries;
    if (libs == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final lib in libs)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lib.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lib.paths.join(', ')} · ${l.bookCount(lib.bookCount)}',
                          style: TextStyle(color: skin.muted, fontSize: 13),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              textStyle: const TextStyle(fontSize: 13),
                            ),
                            onPressed: lib.busy
                                ? null
                                : () => _audioSettings(lib),
                            icon: const Icon(Icons.tune, size: 16),
                            label: Text(
                              l.audioSummary(
                                lib.audioKind == BookKind.audiodrama
                                    ? l.navAudiodramas
                                    : l.navAudiobooks,
                                lib.audioUnit == AudioUnit.file
                                    ? l.audioUnitFile
                                    : l.audioUnitFolder,
                              ),
                            ),
                          ),
                        ),
                        if (_overlap(lib, libs) case final other?)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              l.libraryOverlapCard(other),
                              style: const TextStyle(
                                color: Skin.danger,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: lib.scanning || lib.waiting
                                ? skin.accent
                                : Skin.ok,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          lib.scanning
                              ? l.scanning
                              : lib.waiting
                              ? l.scanWaiting
                              : l.ready,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l.autoMatch,
                    icon: Icon(Icons.auto_fix_high, color: skin.accent),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AutoMatchSettingsPage(library: lib),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.scanNow,
                    icon: Icon(Icons.refresh, color: skin.accent),
                    onPressed: lib.scanning || lib.waiting
                        ? null
                        : () async {
                            if (await run(
                              context,
                              () => context.repo.scanLibrary(lib.id),
                            ))
                              _load();
                          },
                  ),
                  IconButton(
                    tooltip: l.delete,
                    icon: Icon(Icons.delete_outline, color: skin.muted),
                    onPressed: () async {
                      if (!await confirm(
                        context,
                        l.deleteLibraryConfirm(lib.name),
                        action: l.delete,
                        danger: true,
                      ))
                        return;
                      if (context.mounted &&
                          await run(
                            context,
                            () => context.repo.deleteLibrary(lib.id),
                          ))
                        _load();
                    },
                  ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(l.addLibrary),
        ),
      ],
    );
  }
}

/// Hörbücher oder Hörspiele, ein Titel je Ordner oder je Datei
class _AudioDialog extends StatefulWidget {
  const _AudioDialog(this.library);

  final Library library;

  @override
  State<_AudioDialog> createState() => _AudioDialogState();
}

class _AudioDialogState extends State<_AudioDialog> {
  late BookKind _kind = widget.library.audioKind;
  late AudioUnit _unit = widget.library.audioUnit;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AlertDialog(
      title: Text(widget.library.name),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.audioKindQuestion),
              const SizedBox(height: 6),
              SegmentedButton<BookKind>(
                segments: [
                  ButtonSegment(
                    value: BookKind.audiobook,
                    label: Text(l.navAudiobooks),
                  ),
                  ButtonSegment(
                    value: BookKind.audiodrama,
                    label: Text(l.navAudiodramas),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 6),
              Text(
                l.audioKindHint,
                style: TextStyle(color: context.skin.muted, fontSize: 13),
              ),
              const SizedBox(height: 20),
              AudioUnitChoice(_unit, (u) => setState(() => _unit = u)),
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
          onPressed: () => Navigator.pop(context, (kind: _kind, unit: _unit)),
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
