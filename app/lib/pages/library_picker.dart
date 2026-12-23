import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_dialogs.dart';

typedef AudioMode = ({BookKind kind, AudioUnit unit});
typedef NewLibrary = ({String name, String path, AudioMode audio});

const standardAudio = (kind: BookKind.audiobook, unit: AudioUnit.folder);

/// Der Ordnername entscheidet: Was nach Hörspielen heißt, wird als Hörspiele angelegt
/// (jede Datei eine Folge), was nach Hörbüchern heißt, als Hörbücher (ein Ordner je Buch).
/// `null` = kein Ordner zum Hören, es bleibt beim Standard.
AudioMode? audioDefaults(String path) {
  final names = path.toLowerCase().split(RegExp(r'[/\\]'));
  bool named(String pattern) => names.any(RegExp('^($pattern)\$').hasMatch);
  if (named('audio[ _-]?dramas?|h(ö|oe)rspiele?'))
    return (kind: BookKind.audiodrama, unit: AudioUnit.file);
  if (named('audio[ _-]?books?|h(ö|oe)rb(u|ü|ue)ch(er)?')) return standardAudio;
  return null;
}

/// Auswahl von Ordnern in den Bücherordnern des Servers. Jeder angehakte Ordner wird
/// eine eigene Bibliothek; der Name ist vorbelegt und lässt sich ändern.
/// `null` = abgebrochen.
Future<List<NewLibrary>?> pickLibraryFolders(BuildContext context) =>
    showDialog<List<NewLibrary>>(
      context: context,
      builder: (_) => const _FolderPicker(),
    );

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

/// Angehakter Ordner: Name der neuen Bibliothek und, bei Ordnern zum Hören, die Aufteilung
class _Pick {
  _Pick(String name, this.audio)
    : name = TextEditingController(text: name),
      unit = audio?.unit ?? standardAudio.unit;

  final TextEditingController name;

  /// Vorgabe aus dem Ordnernamen; `null` = kein Ordner zum Hören
  final AudioMode? audio;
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
      // Die drei üblichen Ordner im Container heißen englisch; die Bibliothek nicht
      final name = switch (folder.toLowerCase()) {
        'books' => l.books,
        'audiobooks' => l.navAudiobooks,
        'audiodramas' => l.navAudiodramas,
        _ => folder,
      };
      _selected.putIfAbsent(path, () => _Pick(name, audioDefaults(path)));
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
                            if (pick.audio case final audio?)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      l.audioAppearsUnder(
                                        audio.kind == BookKind.audiodrama
                                            ? l.navAudiodramas
                                            : l.navAudiobooks,
                                      ),
                                      style: TextStyle(
                                        color: skin.accent,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    AudioUnitChoice(
                                      pick.unit,
                                      (unit) =>
                                          setState(() => pick.unit = unit),
                                    ),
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
                      audio: (
                        kind: (pick.audio ?? standardAudio).kind,
                        unit: pick.unit,
                      ),
                    ),
                ]),
          child: Text(l.add),
        ),
      ],
    );
  }
}
