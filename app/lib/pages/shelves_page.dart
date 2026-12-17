import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_dialogs.dart';
import 'library_page.dart';
import 'shell.dart';

/// Eigene Regale: anlegen, öffnen, löschen.
class ShelvesPage extends StatelessWidget {
  const ShelvesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    return Loader<List<Shelf>>(
      load: context.repo.shelves,
      builder: (context, shelves, reload) => Scaffold(
        appBar: AppBar(
          title: Text(l.shelves),
          toolbarHeight: wide ? 84 : null,
          titleSpacing: wide ? 40 : null,
          titleTextStyle: wide
              ? TextStyle(
                  fontFamily: 'Cinzel',
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: skin.text,
                )
              : null,
          actions: [
            IconButton(
              tooltip: l.newShelf,
              icon: const Icon(Icons.add),
              onPressed: () async {
                final name = await promptText(context, l.newShelf, l.shelfName);
                if (name == null || !context.mounted) return;
                if (await run(context, () => context.repo.createShelf(name)))
                  reload();
              },
            ),
            const AccountButton(),
            SizedBox(width: wide ? 32 : 8),
          ],
        ),
        body: ListView.separated(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 40 : 16,
            vertical: 8,
          ),
          // Die Merkliste steht immer oben
          itemCount: shelves.length + 1,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) {
            if (i == 0)
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.bookmark_outline, color: skin.accent),
                title: Text(l.wishlist),
                subtitle: Text(
                  l.wishlistHint,
                  style: TextStyle(color: skin.muted),
                ),
                onTap: () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) => LibraryPage(
                          title: l.wishlist,
                          query: const BookQuery(wishlist: true),
                        ),
                      ),
                    )
                    .then((_) => reload()),
              );
            final s = shelves[i - 1];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                s.smart
                    ? Icons.auto_awesome_outlined
                    : Icons.collections_bookmark_outlined,
              ),
              title: Text(s.name),
              subtitle: Text(
                s.smart ? l.smartShelf : l.bookCount(s.bookCount ?? 0),
                style: TextStyle(color: skin.muted),
              ),
              trailing: IconButton(
                tooltip: l.delete,
                icon: Icon(Icons.delete_outline, color: skin.muted),
                onPressed: () async {
                  if (!await confirm(
                    context,
                    l.deleteShelfConfirm(s.name),
                    action: l.delete,
                    danger: true,
                  ))
                    return;
                  if (context.mounted &&
                      await run(context, () => context.repo.deleteShelf(s.id)))
                    reload();
                },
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
            );
          },
        ),
      ),
    );
  }
}
