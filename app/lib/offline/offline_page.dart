import 'package:flutter/material.dart';

import '../audio/audiobook_page.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../core/session.dart';
import '../core/texts.dart';
import '../reader/reader_page.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'offline_store.dart';

/// Offline gespeicherte Bücher. Als Startseite, wenn der Server nicht erreichbar
/// ist ([standalone]), sonst aus den Einstellungen geöffnet.
class OfflinePage extends StatelessWidget {
  const OfflinePage({super.key, this.standalone = false});

  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final session = context.app.session;
    final store = context.offline!;
    return Scaffold(
      appBar: AppBar(
        title: standalone ? const LogoQuer() : Text(l.offlineBooks),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final books = store.books;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (standalone) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: skin.warnBackground,
                    border: Border.all(color: skin.warnLine),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (session.offlineReason case final reason?
                          when reason.code == 'wrong_server') ...[
                        Text(
                          errorText(context, reason),
                          style: const TextStyle(color: Skin.danger),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(l.offlineBanner, style: TextStyle(color: skin.body)),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: Text(l.reconnect),
                        onPressed: () => run(context, session.reconnect),
                      ),
                      if (!Session.fixedServer)
                        TextButton(
                          onPressed: session.editServer,
                          child: Text(l.changeServer),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (books.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l.offlineEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: skin.muted),
                  ),
                )
              else
                for (final book in books) _OfflineTile(store, book),
            ],
          );
        },
      ),
    );
  }
}

class _OfflineTile extends StatelessWidget {
  const _OfflineTile(this.store, this.book);

  final OfflineStore store;
  final BookDetail book;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final cover = store.cover(book.id);
    final percent = store.progressOf(book)?.percent.round() ?? 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: SizedBox(
        width: 44,
        height: 64,
        child: cover != null
            ? Image.file(cover, fit: BoxFit.cover)
            : ColoredBox(
                color: skin.panel,
                child: Icon(
                  book.kind.isAudio
                      ? Icons.headphones
                      : Icons.menu_book_outlined,
                  color: skin.muted,
                ),
              ),
      ),
      title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (book.authors.isNotEmpty) book.authorLine,
          '$percent %',
        ].join(' · '),
        style: TextStyle(color: skin.muted),
      ),
      trailing: IconButton(
        tooltip: l.remove,
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          if (await confirm(
            context,
            l.removeOfflineQuestion(book.title),
            action: l.remove,
            danger: true,
          ))
            await store.remove(book.id);
        },
      ),
      onTap: () => book.kind.isAudio
          ? openAudiobook(context, book)
          : openReader(context, book),
    );
  }
}

/// Knopf auf der Buchseite: speichern, Fortschritt beim Laden, entfernen.
class OfflineButton extends StatelessWidget {
  const OfflineButton({super.key, required this.book});

  final BookDetail book;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final store = context.offline;
    if (store == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final progress = store.downloads[book.id];
        if (progress != null)
          return OutlinedButton.icon(
            onPressed: null,
            icon: SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(value: progress, strokeWidth: 2),
            ),
            label: Text('${(progress * 100).round()} %'),
          );
        if (store.has(book.id))
          return OutlinedButton.icon(
            icon: const Icon(Icons.offline_pin),
            label: Text(l.savedOffline),
            onPressed: () async {
              if (await confirm(
                context,
                l.removeOfflineQuestion(book.title),
                action: l.remove,
                danger: true,
              ))
                await store.remove(book.id);
            },
          );
        final repo = context.repo;
        return OutlinedButton.icon(
          icon: const Icon(Icons.download_for_offline_outlined),
          label: Text(l.saveOffline),
          onPressed: () => run(context, () => store.save(repo, book)),
        );
      },
    );
  }
}
