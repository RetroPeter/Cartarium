import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import 'library_page.dart';
import 'shell.dart';

/// Startseite: Weiterlesen, Neu im Archiv, Regale.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomeData {
  _HomeData(this.reading, this.recent, this.shelves);

  final List<Book> reading;
  final List<Book> recent;
  final List<Shelf> shelves;
}

/// Bibliotheken, die der Benutzer auf der Startseite ausgeblendet hat (gespeichert am Server).
const hiddenLibrariesKey = 'home_hidden_libraries';

class _HomePageState extends State<HomePage> {
  Future<_HomeData> _load() async {
    final repo = context.repo;
    final prefs = await repo.preferences();
    final hidden = [
      for (final id in prefs[hiddenLibrariesKey] as List? ?? const [])
        id as int,
    ];
    final (reading, recent, shelves) = await (
      repo.books(
        BookQuery(
          status: ReadStatus.reading,
          sort: BookSort.recent,
          excludeLibraries: hidden,
        ),
        limit: 6,
      ),
      repo.books(
        BookQuery(sort: BookSort.added, excludeLibraries: hidden),
        limit: 18,
      ),
      repo.shelves(),
    ).wait;
    return _HomeData(reading.items, recent.items, shelves);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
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
                if (data.reading.isNotEmpty) ...[
                  SectionHeading(l.continueReading),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final b in data.reading)
                        SizedBox(
                          width: wide ? 360 : double.infinity,
                          child: ContinueCard(book: b, onChanged: reload),
                        ),
                    ],
                  ),
                  const SizedBox(height: 32),
                ],
                SectionHeading(
                  l.newInArchive,
                  trailing: TextButton(
                    onPressed: () => Shell.of(context)?.select(Area.library),
                    child: Text(l.showAll),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: wide ? 270 : 200,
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
                if (data.shelves.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  SectionHeading(l.yourShelves),
                  const SizedBox(height: 6),
                  for (final s in data.shelves)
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
                            Text(
                              '${s.bookCount}',
                              style: TextStyle(color: skin.muted),
                            ),
                          Icon(Icons.chevron_right, color: skin.muted),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => LibraryPage(
                            title: s.name,
                            query: BookQuery(shelfId: s.id),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
