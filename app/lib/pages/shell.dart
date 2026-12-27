import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/now_playing_bar.dart';
import '../audio/playback.dart';
import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../metadata/editor_page.dart';
import 'catalog_page.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'settings/library_list.dart' show libraryGroup;
import 'settings/settings_page.dart';
import 'shelves_page.dart';

enum Area {
  home,
  library,
  comics,
  series,
  authors,
  audiobooks,
  audiodramas,
  shelves,
  search,
  metadata,
  settings,
}

/// Rahmen der angemeldeten App: unten eine Leiste auf dem Handy, links die Seitenleiste
/// auf breiten Bildschirmen (wie in den Entwürfen der Weboberfläche). Jeder Bereich hat
/// einen eigenen Verlauf, damit „Zurück“ dort bleibt.
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Ab dieser Breite gibt es die Seitenleiste.
  static const wideBreakpoint = 900.0;

  static ShellState? of(BuildContext context) =>
      context.findAncestorStateOfType<ShellState>();

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  Area _tab = Area.home;
  final _navigators = {
    for (final t in Area.values) t: GlobalKey<NavigatorState>(),
  };
  final _visited = <Area>{Area.home};

  /// In der Seitenleiste gewählte Bibliothek je Bereich; fehlt = alle
  final _libraryIds = <Area, int>{};
  List<Library>? _loadedLibraries;

  /// Was die Listen zeigen (ausgeblendete Arten, Menüpunkte); bei Änderung neu aufbauen
  String? _content;

  /// Bereiche, deren Bibliotheken in der Seitenleiste aufgeklappt sind
  final _opened = <Area>{};

  /// Bücher, mit denen der Metadaten-Editor geöffnet wurde; `null` = alle
  List<int>? _metadataIds;

  /// Arten mit Titeln in den sichtbaren Bibliotheken: Ohne Titel gibt es weder Menüpunkt noch Filter
  Set<BookKind> _present = const {};

  Timer? _poll;

  bool has(BookKind kind) => _present.contains(kind);

  @override
  void initState() {
    super.initState();
    _loadOverview();
    Repository.librariesChanged.addListener(_loadOverview);
  }

  // Abmelden: die Shell verschwindet, die Wiedergabe endet mit ihr
  @override
  void dispose() {
    _poll?.cancel();
    Repository.librariesChanged.removeListener(_loadOverview);
    unawaited(Playback.stop());
    super.dispose();
  }

  Future<void> _loadOverview() async {
    final repo = context.repo;
    try {
      // Die Zahlen gelten auch für ausgeblendete Arten: So kommt der Menüpunkt beim
      // Einblenden gleich wieder
      final (libraries, stats) = await (
        repo.libraries(),
        repo.libraryStats(),
      ).wait;
      if (!mounted) return;
      // Während eines Scans nachsehen, ob ein Bereich dazugekommen ist
      _poll?.cancel();
      if (libraries.any((l) => l.busy)) {
        _poll = Timer(const Duration(seconds: 5), _loadOverview);
      }
      setState(() {
        // Bibliothek angelegt, gelöscht oder umgestellt: Die Bereiche zeigen sonst
        // weiter den alten Stand. Bloßes Einlesen ändert hier nichts.
        if (_loadedLibraries case final before?
            when _shape(before) != _shape(libraries)) {
          _renewContent();
        }
        _loadedLibraries = libraries;
        _present = {
          if (stats.ebooks > 0) BookKind.ebook,
          if (stats.comics > 0) BookKind.comic,
          if (stats.audiobooks > 0) BookKind.audiobook,
          if (stats.audiodramas > 0) BookKind.audiodrama,
        };
        // Gelöschte Bibliothek war gewählt: zurück zu allen
        for (final MapEntry(key: area, value: id) in [..._libraryIds.entries])
          if (!libraries.any((l) => l.id == id)) {
            _libraryIds.remove(area);
            _navigators[area] = GlobalKey<NavigatorState>();
          }
      });
    } catch (_) {
      // Ohne Netz bleibt die Seitenleiste schlicht
    }
  }

  /// Alle Bereiche außer den Einstellungen frisch aufbauen. Ein neuer Schlüssel am
  /// Navigator ist nötig: Mit demselben `GlobalKey` hängt Flutter den alten Navigator
  /// samt geladener Liste nur um.
  void _renewContent() {
    for (final tab in Area.values)
      if (tab != Area.settings) _navigators[tab] = GlobalKey<NavigatorState>();
  }

  static String _shape(List<Library> libraries) => [
    for (final l in libraries)
      '${l.id}:${l.kind?.name}:${l.audioKind.name}:${l.audioUnit.name}',
  ].join(',');

  bool _visible(BookKind kind) =>
      !context.app.settings.hiddenKinds.contains(kind);

  bool shown(Area tab) {
    final settings = context.app.settings;
    bool own(BookKind kind) => has(kind) && _visible(kind);
    return !settings.hiddenAreas.contains(tab.name) &&
        switch (tab) {
          // Führt kein anderer Punkt zu den Titeln, bleibt die Bibliothek
          Area.library => libraryKinds.any(_visible),
          Area.metadata =>
            context.app.session.user!.isAdmin ||
                context.app.session.user!.canEdit,
          Area.comics => own(BookKind.comic),
          Area.audiobooks => own(BookKind.audiobook),
          Area.audiodramas => own(BookKind.audiodrama),
          _ => true,
        };
  }

  /// Was „Bibliothek“ zeigt: E-Books und jede Art, deren eigener Menüpunkt ausgeblendet ist
  Set<BookKind> get libraryKinds => {
    BookKind.ebook,
    for (final (area, kind) in const [
      (Area.comics, BookKind.comic),
      (Area.audiobooks, BookKind.audiobook),
      (Area.audiodramas, BookKind.audiodrama),
    ])
      if (has(kind) && !shown(area)) kind,
  };

  /// Eine Bibliothek im Bereich wählen; `null` = alle
  void selectLibrary(Area area, int? id) {
    setState(() {
      if (id == null) {
        _libraryIds.remove(area);
      } else {
        _libraryIds[area] = id;
      }
      // Neuer Inhalt: Verlauf des Bereichs beginnt von vorn
      _navigators[area] = GlobalKey<NavigatorState>();
    });
    select(area);
  }

  /// Metadaten-Editor öffnen, wahlweise nur mit diesen Büchern
  void openMetadata(List<int>? ids) {
    setState(() {
      _metadataIds = ids;
      _navigators[Area.metadata] = GlobalKey<NavigatorState>();
    });
    select(Area.metadata);
  }

  void select(Area tab) {
    if (tab == _tab) {
      // Erneutes Antippen führt zurück zur Übersicht des Bereichs
      _navigators[tab]!.currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() {
      _tab = tab;
      _visited.add(tab);
    });
  }

  Widget _root(Area tab) => switch (tab) {
    Area.home => const HomePage(),
    Area.library => LibraryPage(
      key: ValueKey('library${_libraryIds[Area.library]}'),
      kinds: libraryKinds,
      query: BookQuery(libraryId: _libraryIds[Area.library]),
    ),
    Area.comics => LibraryPage(
      key: ValueKey('comics${_libraryIds[Area.comics]}'),
      kind: BookKind.comic,
      query: BookQuery(libraryId: _libraryIds[Area.comics]),
    ),
    Area.series => const CatalogPage(catalog: Catalog.series),
    Area.authors => const CatalogPage(catalog: Catalog.authors),
    Area.audiobooks => const LibraryPage(
      key: ValueKey('audiobooks'),
      kind: BookKind.audiobook,
    ),
    Area.audiodramas => const LibraryPage(
      key: ValueKey('audiodramas'),
      kind: BookKind.audiodrama,
    ),
    Area.shelves => const ShelvesPage(),
    Area.search => const LibraryPage(
      key: ValueKey('search'),
      searchFirst: true,
    ),
    Area.metadata => MetadataEditorPage(
      key: ValueKey('metadata$_metadataIds'),
      ids: _metadataIds,
    ),
    Area.settings => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    // Ausgeblendete Inhalte geändert, „Bibliothek“ im Menü ein-/ausgeblendet (Startseite:
    // „Alle anzeigen“) oder sie zeigt andere Arten: Listen neu aufbauen, die Einstellungen bleiben
    String names(Iterable<BookKind> kinds) =>
        (kinds.map((k) => k.name).toList()..sort()).join(',');
    final shows =
        '${names(context.app.settings.hiddenKinds)}'
        '|${shown(Area.library)}|${names(libraryKinds)}';
    // Erst mit geladenen Bibliotheken vergleichen: Vorher fehlen die Hörtitel noch
    if (_loadedLibraries != null) {
      if (_content != null && _content != shows) _renewContent();
      _content = shows;
    }
    if (!shown(_tab)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => select(Area.home));
    }
    // Eigene Semantik-Grenze: Sonst blendet der innere Navigator die Seitenleiste für
    // Screenreader (und Tests) aus.
    final content = Semantics(
      container: true,
      explicitChildNodes: true,
      child: IndexedStack(
        index: _tab.index,
        children: [
          for (final tab in Area.values)
            // Bereiche werden erst beim ersten Öffnen aufgebaut
            _visited.contains(tab)
                ? KeyedSubtree(
                    key: ValueKey('$tab|${_navigators[tab].hashCode}'),
                    child: NavigatorPopHandler(
                      onPopWithResult: (_) =>
                          _navigators[tab]!.currentState?.maybePop(),
                      child: Navigator(
                        key: _navigators[tab],
                        onGenerateRoute: (_) =>
                            MaterialPageRoute(builder: (_) => _root(tab)),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
        ],
      ),
    );
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              current: _tab,
              onSelect: select,
              shown: shown,
              libraries: _loadedLibraries ?? const [],
              libraryKinds: libraryKinds,
              libraryIds: _libraryIds,
              opened: _opened,
              onLibrary: selectLibrary,
              onToggleLibraries: (area) => setState(() {
                if (!_opened.remove(area)) _opened.add(area);
              }),
            ),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: content),
                  const NowPlayingBar(),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final l = context.l;
    // Auf dem Handy ohne Reihen und Autoren (die gibt es in der Bibliothek). Mehr als fünf
    // Plätze werden zu eng: Die hinteren kommen unter „Mehr“.
    final mobileTabs = orderedAreas(
      context.app.settings.sidebarOrder,
    ).where((a) => a != Area.series && a != Area.authors).where(shown).toList();
    const maxPlaces = 5;
    final more = mobileTabs.length > maxPlaces
        ? mobileTabs.sublist(maxPlaces - 1)
        : const <Area>[];
    final bar = more.isEmpty
        ? mobileTabs
        : mobileTabs.sublist(0, maxPlaces - 1);
    final index = more.contains(_tab) ? bar.length : bar.indexOf(_tab);
    return Scaffold(
      body: Column(
        children: [
          Expanded(child: content),
          const NowPlayingBar(),
        ],
      ),
      bottomNavigationBar: index < 0
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) =>
                  i < bar.length ? select(bar[i]) : _showMore(more),
              destinations: [
                for (final tab in bar)
                  switch (tab) {
                    Area.home => NavigationDestination(
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home),
                      label: l.navHome,
                    ),
                    Area.library => NavigationDestination(
                      icon: const Icon(Icons.auto_stories_outlined),
                      selectedIcon: const Icon(Icons.auto_stories),
                      label: l.navLibrary,
                    ),
                    Area.comics => NavigationDestination(
                      icon: const Icon(Icons.photo_album_outlined),
                      selectedIcon: const Icon(Icons.photo_album),
                      label: l.navComics,
                    ),
                    Area.audiobooks => NavigationDestination(
                      icon: const Icon(Icons.headphones_outlined),
                      selectedIcon: const Icon(Icons.headphones),
                      label: l.navAudiobooks,
                    ),
                    Area.audiodramas => NavigationDestination(
                      icon: const Icon(Icons.theater_comedy_outlined),
                      selectedIcon: const Icon(Icons.theater_comedy),
                      label: l.navAudiodramas,
                    ),
                    Area.shelves => NavigationDestination(
                      icon: const Icon(Icons.collections_bookmark_outlined),
                      selectedIcon: const Icon(Icons.collections_bookmark),
                      label: l.navShelves,
                    ),
                    _ => NavigationDestination(
                      icon: const Icon(Icons.search),
                      label: l.navSearch,
                    ),
                  },
                if (more.isNotEmpty)
                  NavigationDestination(
                    icon: const Icon(Icons.more_horiz),
                    label: l.navMore,
                  ),
              ],
            ),
    );
  }

  /// Die Bereiche, die in der Leiste keinen Platz mehr haben
  void _showMore(List<Area> areas) {
    final l = context.l;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final a in areas)
              ListTile(
                leading: Icon(areaIcon(a)),
                title: Text(areaLabel(l, a)),
                selected: a == _tab,
                onTap: () {
                  Navigator.pop(sheet);
                  select(a);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Bereiche, die man ordnen kann, in der gewählten Reihenfolge
List<Area> orderedAreas(List<String> order) {
  const movable = [
    Area.home,
    Area.library,
    Area.comics,
    Area.audiobooks,
    Area.audiodramas,
    Area.series,
    Area.authors,
    Area.shelves,
    Area.search,
  ];
  final byName = {for (final a in movable) a.name: a};
  return [
    for (final n in order)
      if (byName.remove(n) case final a?) a,
    ...movable.where((a) => byName.containsKey(a.name)),
  ];
}

IconData areaIcon(Area a) => switch (a) {
  Area.home => Icons.home_outlined,
  Area.library => Icons.auto_stories_outlined,
  Area.comics => Icons.photo_album_outlined,
  Area.series => Icons.layers_outlined,
  Area.authors => Icons.people_outline,
  Area.audiobooks => Icons.headphones_outlined,
  Area.audiodramas => Icons.theater_comedy_outlined,
  Area.shelves => Icons.collections_bookmark_outlined,
  Area.search => Icons.search,
  Area.metadata => Icons.edit_note,
  Area.settings => Icons.settings_outlined,
};

String areaLabel(L l, Area a) => switch (a) {
  Area.home => l.navHome,
  Area.library => l.navLibrary,
  Area.comics => l.navComics,
  Area.series => l.navSeries,
  Area.authors => l.navAuthors,
  Area.audiobooks => l.navAudiobooks,
  Area.audiodramas => l.navAudiodramas,
  Area.shelves => l.navShelves,
  Area.search => l.navSearch,
  Area.metadata => l.navMetadata,
  Area.settings => l.navSettings,
};

/// Knopf oben rechts auf dem Handy: führt zu Profil bzw. Verwaltung.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint)
      return const SizedBox.shrink();
    final skin = context.skin;
    return IconButton(
      tooltip: context.l.navProfile,
      icon: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: skin.line),
        ),
        child: Icon(Icons.person_outline, color: skin.accent, size: 20),
      ),
      onPressed: () => Shell.of(context)?.select(Area.settings),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.current,
    required this.onSelect,
    required this.shown,
    required this.libraries,
    required this.libraryKinds,
    required this.libraryIds,
    required this.opened,
    required this.onLibrary,
    required this.onToggleLibraries,
  });

  final Area current;
  final ValueChanged<Area> onSelect;
  final bool Function(Area) shown;
  final List<Library> libraries;
  final Set<BookKind> libraryKinds;
  final Map<Area, int> libraryIds;
  final Set<Area> opened;
  final void Function(Area, int?) onLibrary;
  final ValueChanged<Area> onToggleLibraries;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final user = context.app.session.user!;
    Widget entry({
      required bool active,
      required VoidCallback onTap,
      required Widget leading,
      required String label,
      Widget? trailing,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? skin.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Semantics(
              selected: active,
              button: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    leading,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: active ? skin.text : skin.body,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Unter „Bibliothek“ und „Comics“ stehen ihre Bibliotheken, eingeteilt wie in den
    // Einstellungen: Ein Begleitheft macht eine Hörbibliothek nicht zur E-Book-Bibliothek
    final sublists = {
      Area.library: [
        for (final lib in libraries)
          if (libraryKinds.contains(libraryGroup(lib))) lib,
      ],
      Area.comics: [
        for (final lib in libraries)
          if (libraryGroup(lib) == BookKind.comic) lib,
      ],
    };

    Widget item(Area tab) {
      // Ab zwei Bibliotheken lässt sich der Bereich aufklappen
      final libs = sublists[tab] ?? const <Library>[];
      final expandable = libs.length > 1;
      final open = expandable && opened.contains(tab);
      final picked = open ? libraryIds[tab] : null;
      final active = tab == current && picked == null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          entry(
            active: active,
            onTap: () => sublists.containsKey(tab)
                ? onLibrary(tab, null)
                : onSelect(tab),
            leading: Icon(
              areaIcon(tab),
              size: 20,
              color: active ? skin.accent : skin.muted,
            ),
            label: areaLabel(l, tab),
            trailing: expandable
                ? IconButton(
                    tooltip: open ? l.collapseLibraries : l.expandLibraries,
                    visualDensity: VisualDensity.compact,
                    iconSize: 20,
                    onPressed: () => onToggleLibraries(tab),
                    icon: AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(Icons.chevron_right, color: skin.muted),
                    ),
                  )
                : null,
          ),
          if (open)
            for (final lib in libs)
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: entry(
                  active: current == tab && picked == lib.id,
                  onTap: () => onLibrary(tab, lib.id),
                  leading: Icon(
                    Icons.folder_outlined,
                    size: 18,
                    color: current == tab && picked == lib.id
                        ? skin.accent
                        : skin.muted,
                  ),
                  label: lib.name,
                ),
              ),
        ],
      );
    }

    return Semantics(
      label: l.mainNavigation,
      container: true,
      child: Container(
        width: 232,
        decoration: BoxDecoration(
          color: skin.sidebar,
          border: Border(right: BorderSide(color: skin.line)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 0, 24),
              child: Align(alignment: Alignment.centerLeft, child: LogoQuer()),
            ),
            // Viele Bibliotheken aufgeklappt: die Mitte scrollt, Logo und Benutzer bleiben stehen
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final a in orderedAreas(
                      context.app.settings.sidebarOrder,
                    ))
                      if (shown(a)) item(a),
                    if (shown(Area.metadata)) item(Area.metadata),
                    const SizedBox(height: 18),
                    item(Area.settings),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelect(Area.settings),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: skin.line),
                      ),
                      child: Icon(
                        Icons.person_outline,
                        color: skin.accent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.displayName,
                            style: TextStyle(fontSize: 13, color: skin.body),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            user.isAdmin ? l.admin : l.user,
                            style: TextStyle(fontSize: 12, color: skin.muted),
                          ),
                        ],
                      ),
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
