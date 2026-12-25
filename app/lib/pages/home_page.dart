import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import 'home_layout.dart';
import 'library_page.dart';
import 'shell.dart';

/// Startseite: Weiterlesen, Neu im Archiv, Regale.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomeData {
  _HomeData(
    this.sections,
    this.reading,
    this.recent,
    this.shelves,
    this.libraries,
  );

  final List<HomeSection> sections;
  final List<Book> reading;
  final List<Book> recent;
  final List<Shelf> shelves;
  final List<Library> libraries;
}

/// Bibliotheken, die der Benutzer auf der Startseite ausgeblendet hat (gespeichert am Server).
const hiddenLibrariesKey = 'home_hidden_libraries';

class _HomePageState extends State<HomePage> {
  List<int> _hidden = const [];

  Future<_HomeData> _load() async {
    final repo = context.repo;
    final prefs = await repo.preferences();
    final hidden = _hidden = [
      for (final id in prefs[hiddenLibrariesKey] as List? ?? const [])
        id as int,
    ];
    final (reading, recent, shelves, libraries) = await (
      repo.books(
        BookQuery(
          status: ReadStatus.reading,
          sort: BookSort.recent,
          excludeLibraries: hidden,
        ),
        limit: 12,
      ),
      repo.books(
        BookQuery(sort: BookSort.added, excludeLibraries: hidden),
        limit: 18,
      ),
      repo.shelves(),
      repo.libraries(),
    ).wait;
    return _HomeData(
      homeSections(prefs, libraries, shelves),
      reading.items,
      recent.items,
      shelves,
      libraries,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              title: const LogoQuer(height: 24),
              centerTitle: false,
              actions: const [AccountButton(), SizedBox(width: 8)],
            ),
      body: Loader<_HomeData>(
        load: _load,
        builder: (context, data, reload) {
          if (data.recent.isEmpty) {
            return EmptyView(
              context.app.session.user!.isAdmin
                  ? l.emptyLibrary
                  : l.emptyLibraryUser,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 40 : 20,
                vertical: wide ? 32 : 12,
              ),
              children: [
                for (final s in data.sections)
                  if (s.on) _section(context, s, data, reload, wide),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context)
                          .push(
                            MaterialPageRoute<void>(
                              builder: (_) => const HomeLayoutPage(),
                            ),
                          )
                          .then((_) => reload()),
                      icon: const Icon(Icons.dashboard_customize_outlined),
                      label: Text(l.customizeHome),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _section(
    BuildContext context,
    HomeSection s,
    _HomeData data,
    VoidCallback reload,
    bool wide,
  ) {
    final l = context.l;
    final repo = context.repo;
    Widget strip(String title, Future<List<Book>> Function() load) => BookStrip(
      // Neu laden heißt neu abfragen
      key: ValueKey('${s.id}|${data.hashCode}'),
      title: title,
      load: load,
      onChanged: reload,
    );
    Widget cards(List<Book> books, String title) => books.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeading(title),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, box) {
                    const gap = 16.0;
                    // Karten ab 320 breit: Handy eine, iPad hochkant zwei
                    final n = ((box.maxWidth + gap) ~/ (320 + gap)).clamp(1, 6);
                    final w = (box.maxWidth - gap * (n - 1)) / n;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final b in books.take(6))
                          SizedBox(
                            width: w,
                            child: ContinueCard(book: b, onChanged: reload),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 28),
              ],
            ),
          );
    final audio = [
      for (final b in data.reading)
        if (b.kind.isAudio) b,
    ];
    if (s.libraryId case final id?) {
      final lib = data.libraries.firstWhere((x) => x.id == id);
      return strip(
        lib.name,
        () async => (await repo.books(
          BookQuery(libraryId: id, sort: BookSort.added),
          limit: 18,
        )).items,
      );
    }
    if (s.shelfId case final id?) {
      final shelf = data.shelves.firstWhere((x) => x.id == id);
      return strip(
        shelf.name,
        () async => (await repo.books(BookQuery(shelfId: id), limit: 18)).items,
      );
    }
    return switch (s.block!) {
      HomeBlock.continueReading => cards([
        for (final b in data.reading)
          if (!b.kind.isAudio) b,
      ], l.continueReading),
      HomeBlock.continueListening => cards(audio, l.continueListening),
      HomeBlock.newBooks => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeading(
              l.newInArchive,
              // Ohne „Bibliothek“ im Menü gäbe es kein Ziel für „Alle anzeigen“
              trailing: Shell.of(context)?.shown(Area.library) == false
                  ? null
                  : TextButton(
                      onPressed: () => Shell.of(context)?.select(Area.library),
                      child: Text(l.showAll),
                    ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              // Cover 2:3 plus zwei Zeilen Titel und eine Zeile Autor
              height: (wide ? 140 : 96) * 1.5 + 66,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: data.recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: 16),
                itemBuilder: (context, i) => SizedBox(
                  width: wide ? 140 : 96,
                  child: BookTile(book: data.recent[i], onChanged: reload),
                ),
              ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
      HomeBlock.finished => strip(
        l.recentlyFinished,
        () async => (await repo.books(
          BookQuery(
            status: ReadStatus.read,
            sort: BookSort.recent,
            excludeLibraries: _hidden,
          ),
          limit: 18,
        )).items,
      ),
      HomeBlock.random => strip(
        l.randomPicks,
        () async => (await repo.books(
          BookQuery(sort: BookSort.random, excludeLibraries: _hidden),
          limit: 12,
        )).items,
      ),
      HomeBlock.wishlist => strip(
        l.wishlist,
        () async => (await repo.books(
          const BookQuery(wishlist: true, sort: BookSort.added),
          limit: 18,
        )).items,
      ),
      HomeBlock.shelves => _shelves(context, data.shelves),
    };
  }

  Widget _shelves(BuildContext context, List<Shelf> shelves) {
    final l = context.l;
    final skin = context.skin;
    if (shelves.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        SectionHeading(l.yourShelves),
        const SizedBox(height: 6),
        for (final s in shelves)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              s.smart
                  ? Icons.auto_awesome_outlined
                  : Icons.collections_bookmark_outlined,
            ),
            title: Text(s.name),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.bookCount != null)
                  Text('${s.bookCount}', style: TextStyle(color: skin.muted)),
                Icon(Icons.chevron_right, color: skin.muted),
              ],
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => LibraryPage(
                  title: s.name,
                  query: BookQuery(shelfId: s.id),
                  manualShelf: !s.smart,
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}
