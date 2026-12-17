import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';

/// Bausteine der Startseite. Bibliotheken und Regale können zusätzlich als eigene
/// Reihe erscheinen (`library:3`, `shelf:5`).
enum HomeBlock {
  continueReading,
  continueListening,
  newBooks,
  finished,
  random,
  wishlist,
  shelves;

  String title(L l) => switch (this) {
    continueReading => l.continueReading,
    continueListening => l.continueListening,
    newBooks => l.newInArchive,
    finished => l.recentlyFinished,
    random => l.randomPicks,
    wishlist => l.wishlist,
    shelves => l.yourShelves,
  };
}

/// Ein Eintrag der Startseite: Baustein oder Reihe einer Bibliothek bzw. eines Regals
class HomeSection {
  const HomeSection(this.id, {this.on = true});

  HomeSection.fromJson(Map<String, Object?> j)
    : id = j['id'] as String,
      on = j['on'] != false;

  final String id;
  final bool on;

  Map<String, Object?> toJson() => {'id': id, 'on': on};

  HomeBlock? get block => HomeBlock.values.asNameMap()[id];
  int? get libraryId =>
      id.startsWith('library:') ? int.tryParse(id.substring(8)) : null;
  int? get shelfId =>
      id.startsWith('shelf:') ? int.tryParse(id.substring(6)) : null;
}

/// Gespeichert am Server, damit die Startseite auf allen Geräten gleich aussieht
const homeSectionsKey = 'home_sections';

const _defaults = [
  HomeSection('continueReading'),
  HomeSection('continueListening'),
  HomeSection('newBooks'),
  HomeSection('finished'),
  HomeSection('wishlist'),
  HomeSection('random', on: false),
  HomeSection('shelves'),
];

/// Gespeicherte Reihenfolge, ergänzt um neue Bausteine, Bibliotheken und Regale (aus)
List<HomeSection> homeSections(
  Json prefs,
  List<Library> libraries,
  List<Shelf> shelves,
) {
  final stored = [
    for (final j in prefs[homeSectionsKey] as List? ?? const [])
      if (j is Map<String, Object?>) HomeSection.fromJson(j),
  ];
  final out = stored.isEmpty ? [..._defaults] : stored;
  bool has(String id) => out.any((s) => s.id == id);
  for (final d in _defaults) {
    if (!has(d.id)) out.add(d);
  }
  for (final lib in libraries) {
    if (!has('library:${lib.id}'))
      out.add(HomeSection('library:${lib.id}', on: false));
  }
  for (final s in shelves) {
    if (!has('shelf:${s.id}')) out.add(HomeSection('shelf:${s.id}', on: false));
  }
  // Gelöschte Bibliotheken und Regale fallen weg
  return [
    for (final s in out)
      if (s.block != null ||
          libraries.any((l) => l.id == s.libraryId) ||
          shelves.any((x) => x.id == s.shelfId))
        s,
  ];
}

/// Startseite anpassen: Bausteine ein- und ausschalten und per Ziehen ordnen.
class HomeLayoutPage extends StatelessWidget {
  const HomeLayoutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final repo = context.repo;
    return Scaffold(
      appBar: AppBar(title: Text(l.customizeHome)),
      body: Loader<(Json, List<Library>, List<Shelf>)>(
        load: () async =>
            await (repo.preferences(), repo.libraries(), repo.shelves()).wait,
        builder: (context, data, _) {
          final (prefs, libraries, shelves) = data;
          return _Editor(
            initial: homeSections(prefs, libraries, shelves),
            libraries: libraries,
            shelves: shelves,
          );
        },
      ),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.initial,
    required this.libraries,
    required this.shelves,
  });

  final List<HomeSection> initial;
  final List<Library> libraries;
  final List<Shelf> shelves;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late var _sections = widget.initial;

  Future<void> _save(List<HomeSection> next) async {
    final old = _sections;
    setState(() => _sections = next);
    if (!await run(
          context,
          () => context.repo.patchPreferences({
            homeSectionsKey: [for (final s in next) s.toJson()],
          }),
        ) &&
        mounted) {
      setState(() => _sections = old);
    }
  }

  String _label(L l, HomeSection s) {
    if (s.block case final b?) return b.title(l);
    if (s.libraryId case final id?)
      return l.homeLibraryRow(
        widget.libraries.firstWhere((x) => x.id == id).name,
      );
    final id = s.shelfId!;
    return l.homeShelfRow(widget.shelves.firstWhere((x) => x.id == id).name);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.all(16),
      header: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(l.customizeHomeHint, style: TextStyle(color: skin.muted)),
      ),
      itemCount: _sections.length,
      onReorder: (from, to) {
        final next = [..._sections];
        final item = next.removeAt(from);
        next.insert(to > from ? to - 1 : to, item);
        _save(next);
      },
      itemBuilder: (context, i) {
        final s = _sections[i];
        void toggle(bool on) => _save([
          for (final x in _sections)
            x.id == s.id ? HomeSection(x.id, on: on) : x,
        ]);
        return ReorderableDelayedDragStartListener(
          key: ValueKey(s.id),
          index: i,
          child: ListTile(
            contentPadding: const EdgeInsets.only(left: 16),
            onTap: () => toggle(!s.on),
            leading: Icon(
              s.libraryId != null
                  ? Icons.local_library_outlined
                  : s.shelfId != null
                  ? Icons.collections_bookmark_outlined
                  : Icons.dashboard_outlined,
              color: skin.accent,
            ),
            title: Text(_label(l, s)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(value: s.on, onChanged: toggle),
                DragHandle(i),
              ],
            ),
          ),
        );
      },
    );
  }
}
