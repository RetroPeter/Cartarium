import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_dialogs.dart';

/// Art einer Bibliothek und, bei Hörbibliotheken, was ein Titel ist
typedef LibraryMode = ({BookKind kind, AudioUnit unit});
typedef NewLibrary = ({String name, String path, LibraryMode mode});

/// Vorschlag nach dem Ordnernamen, den der Admin beim Anlegen sieht und ändern kann:
/// Hörspiele (jede Datei eine Folge), Hörbücher (ein Ordner je Buch), Comics, sonst E-Books.
LibraryMode libraryDefaults(String path) {
  final names = path.toLowerCase().split(RegExp(r'[/\\]'));
  bool named(String pattern) => names.any(RegExp('^($pattern)\$').hasMatch);
  final kind = named('audio[ _-]?dramas?|h(ö|oe)rspiele?')
      ? BookKind.audiodrama
      : named('audio[ _-]?books?|h(ö|oe)rb(u|ü|ue)ch(er)?')
      ? BookKind.audiobook
      : named('comics?|mangas?')
      ? BookKind.comic
      : BookKind.ebook;
  return (kind: kind, unit: usualUnit(kind));
}

/// Hörspiele kommen meist als einzelne Folgen, Hörbücher als Ordner je Buch
AudioUnit usualUnit(BookKind kind) =>
    kind == BookKind.audiodrama ? AudioUnit.file : AudioUnit.folder;

/// Name einer Bibliotheksart, wie sie im Menü heißt
String libraryKindName(L l, BookKind kind) => switch (kind) {
  BookKind.ebook => l.kindEbook,
  BookKind.comic => l.kindComic,
  BookKind.audiobook => l.navAudiobooks,
  BookKind.audiodrama => l.navAudiodramas,
};

/// Auswahl von Ordnern in den Bücherordnern des Servers. Jeder angehakte Ordner wird
/// eine eigene Bibliothek; der Name ist vorbelegt und lässt sich ändern.
/// `null` = abgebrochen.
Future<List<NewLibrary>?> pickLibraryFolders(BuildContext context) =>
    showDialog<List<NewLibrary>>(
      context: context,
      builder: (_) => const _FolderPicker(),
    );

/// Art der Bibliothek: Sie nimmt nur auf, was dazu passt
class LibraryKindChoice extends StatelessWidget {
  const LibraryKindChoice(this.value, this.onChanged, {super.key});

  /// `null`: noch nicht festgelegt (Bibliothek von vor 1.6.3)
  final BookKind? value;
  final ValueChanged<BookKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return DropdownButtonFormField<BookKind>(
      initialValue: value,
      isDense: true,
      decoration: InputDecoration(
        isDense: true,
        labelText: l.libraryKind,
        helperText: switch (value) {
          null => null,
          BookKind.ebook => l.libraryKindEbookHint,
          BookKind.comic => l.libraryKindComicHint,
          BookKind.audiobook || BookKind.audiodrama => l.libraryKindAudioHint,
        },
        helperMaxLines: 3,
      ),
      items: [
        for (final kind in BookKind.values)
          DropdownMenuItem(value: kind, child: Text(libraryKindName(l, kind))),
      ],
      onChanged: (kind) {
        if (kind != null) onChanged(kind);
      },
    );
  }
}

/// „Was ist ein Titel?“: jeder Ordner oder jede Datei
class AudioUnitChoice extends StatelessWidget {
  const AudioUnitChoice(this.value, this.onChanged, {super.key});

  final AudioUnit value;
  final ValueChanged<AudioUnit> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.audioUnitQuestion),
        const SizedBox(height: 6),
        SegmentedButton<AudioUnit>(
          segments: [
            ButtonSegment(
              value: AudioUnit.folder,
              label: Text(l.audioUnitFolder),
            ),
            ButtonSegment(value: AudioUnit.file, label: Text(l.audioUnitFile)),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        const SizedBox(height: 6),
        Text(
          value == AudioUnit.file ? l.audioUnitFileHint : l.audioUnitFolderHint,
          style: TextStyle(color: context.skin.muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// Angehakter Ordner: Name, Art und bei Hörbibliotheken die Aufteilung der neuen Bibliothek
class _Pick {
  _Pick(String name, LibraryMode mode)
    : name = TextEditingController(text: name),
      kind = mode.kind,
      unit = mode.unit;

  final TextEditingController name;
  BookKind kind;
  AudioUnit unit;
}

class _FolderPicker extends StatefulWidget {
  const _FolderPicker();

  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  FolderListing? _listing;
  Object? _error;
  bool _loading = true;
  // Pfad -> neue Bibliothek
  final _selected = <String, _Pick>{};

  @override
  void initState() {
    super.initState();
    _open(null);
  }

  @override
  void dispose() {
    for (final pick in _selected.values) {
      pick.name.dispose();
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

  void _toggle(String path, String folder, bool on) => setState(() {
    if (on) {
      final l = context.l;
      // Die üblichen Ordner im Container heißen englisch; die Bibliothek nicht
      final name = switch (folder.toLowerCase()) {
        'books' => l.books,
        'comics' => l.kindComic,
        'audiobooks' => l.navAudiobooks,
        'audiodramas' => l.navAudiodramas,
        _ => folder,
      };
      _selected.putIfAbsent(path, () => _Pick(name, libraryDefaults(path)));
    } else {
      _selected.remove(path)?.name.dispose();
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
    final height = (MediaQuery.sizeOf(context).height * .55).clamp(
      480.0,
      560.0,
    );
    final parent = listing?.parent;
    // Anzeige relativ zum Bücherordner, z. B. „/books › Krimi“
    final crumbs = listing == null
        ? ''
        : listing.isOverview
        ? l.bookFolders
        : listing.path == listing.root
        ? listing.root
        : '${listing.root} › ${listing.path.substring(listing.root.length + 1).replaceAll('/', ' › ')}';

    return AlertDialog(
      // Mit offener Tastatur bleibt auf dem Handy wenig Platz
      scrollable: true,
      title: Text(l.addLibrary),
      content: SizedBox(
        width: 480,
        height: height,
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
                        onPressed: parent == null || _loading
                            ? null
                            : () => _open(parent),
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
                                // Kein CheckboxListTile: das verschluckt den Pfeil für Screenreader
                                ListTile(
                                  leading: Checkbox(
                                    value: _selected.containsKey(f.path),
                                    semanticLabel: f.name,
                                    onChanged: (on) =>
                                        _toggle(f.path, f.name, on ?? false),
                                  ),
                                  title: Text(f.name),
                                  subtitle: listing.isOverview
                                      ? Text(f.path)
                                      : null,
                                  onTap: () => _toggle(
                                    f.path,
                                    f.name,
                                    !_selected.containsKey(f.path),
                                  ),
                                  trailing: f.hasChildren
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
                      constraints: BoxConstraints(maxHeight: height * .4),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final MapEntry(key: path, value: pick)
                              in _selected.entries) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextField(
                                controller: pick.name,
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText: path,
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  LibraryKindChoice(
                                    pick.kind,
                                    (kind) => setState(() {
                                      pick.kind = kind;
                                      pick.unit = usualUnit(kind);
                                    }),
                                  ),
                                  if (pick.kind.isAudio) ...[
                                    const SizedBox(height: 12),
                                    AudioUnitChoice(
                                      pick.unit,
                                      (unit) =>
                                          setState(() => pick.unit = unit),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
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
                  for (final MapEntry(key: path, value: pick)
                      in _selected.entries)
                    (
                      name: pick.name.text.trim().isEmpty
                          ? path
                          : pick.name.text.trim(),
                      path: path,
                      mode: (kind: pick.kind, unit: pick.unit),
                    ),
                ]),
          child: Text(l.add),
        ),
      ],
    );
  }
}
