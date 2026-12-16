import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'admin_page.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'profile_page.dart';
import 'shelves_page.dart';

enum Area { home, library, audiobooks, shelves, search, admin, profile }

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
    Area.library => const LibraryPage(key: ValueKey('library')),
    Area.audiobooks => const LibraryPage(
      key: ValueKey('audiobooks'),
      kind: BookKind.audiobook,
    ),
    Area.shelves => const ShelvesPage(),
    Area.search => const LibraryPage(
      key: ValueKey('search'),
      searchFirst: true,
    ),
    Area.admin => const AdminPage(),
    Area.profile => const ProfilePage(),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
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
                ? NavigatorPopHandler(
                    onPopWithResult: (_) =>
                        _navigators[tab]!.currentState?.maybePop(),
                    child: Navigator(
                      key: _navigators[tab],
                      onGenerateRoute: (_) =>
                          MaterialPageRoute(builder: (_) => _root(tab)),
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
            _Sidebar(current: _tab, onSelect: select),
            Expanded(child: content),
          ],
        ),
      );
    }
    final l = context.l;
    final mobileTabs = [
      Area.home,
      Area.library,
      Area.audiobooks,
      Area.shelves,
      Area.search,
    ];
    final index = mobileTabs.indexOf(_tab);
    return Scaffold(
      body: content,
      bottomNavigationBar: index < 0
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => select(mobileTabs[i]),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home),
                  label: l.navHome,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.auto_stories_outlined),
                  selectedIcon: const Icon(Icons.auto_stories),
                  label: l.navLibrary,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.headphones_outlined),
                  selectedIcon: const Icon(Icons.headphones),
                  label: l.navAudiobooks,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.collections_bookmark_outlined),
                  selectedIcon: const Icon(Icons.collections_bookmark),
                  label: l.navShelves,
                ),
                NavigationDestination(
                  icon: const Icon(Icons.search),
                  label: l.navSearch,
                ),
              ],
            ),
    );
  }
}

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
      onPressed: () => Shell.of(context)?.select(Area.profile),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onSelect});

  final Area current;
  final ValueChanged<Area> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final user = context.app.session.user!;
    Widget item(Area tab, IconData icon, String label) {
      final active = tab == current;
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? skin.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelect(tab),
            child: Semantics(
              selected: active,
              button: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: active ? skin.accent : skin.muted,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? skin.text : skin.body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
            item(Area.home, Icons.home_outlined, l.navHome),
            item(Area.library, Icons.auto_stories_outlined, l.navLibrary),
            item(Area.audiobooks, Icons.headphones_outlined, l.navAudiobooks),
            item(
              Area.shelves,
              Icons.collections_bookmark_outlined,
              l.navShelves,
            ),
            item(Area.search, Icons.search, l.navSearch),
            if (user.isAdmin) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 22, 0, 8),
                child: Text(
                  l.navAdmin.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'Cinzel',
                    fontSize: 11,
                    letterSpacing: 1.6,
                    color: skin.muted,
                  ),
                ),
              ),
              item(Area.admin, Icons.settings_outlined, l.navSettings),
            ],
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelect(Area.profile),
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
