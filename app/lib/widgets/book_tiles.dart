import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/texts.dart';
import '../pages/book_page.dart';
import '../pages/catalog_page.dart' show openSeriesNamed;
import '../theme/skin.dart';
import 'common.dart';
import 'cover.dart';

/// Öffnet die Buchseite im aktuellen Bereich; danach wird die Liste neu geladen,
/// falls sich etwas geändert hat (Fortschritt, Metadaten).
Future<void> openBook(
  BuildContext context,
  int id, {
  VoidCallback? onChanged,
}) async {
  final changed = await Navigator.of(
    context,
  ).push<bool>(MaterialPageRoute(builder: (_) => BookPage(bookId: id)));
  if (changed == true) onChanged?.call();
}

BookCover coverOf(Book b, {double? width}) => BookCover(
  bookId: b.id,
  title: b.title,
  author: b.authorLine,
  hasCover: b.hasCover,
  width: width,
  square: b.kind == BookKind.audiobook,
);

/// Cover mit Titel und Autor für Raster und Leisten.
class BookTile extends StatelessWidget {
  const BookTile({super.key, required this.book, this.onChanged});

  final Book book;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final volumes = book.seriesCount ?? 0;
    return _BookButton(
      book: book,
      // Zusammengefasste Reihe: der Tipp öffnet die ganze Reihe
      onTap: volumes > 1 && book.series != null
          ? () => openSeriesNamed(context, book.series!)
          : () => openBook(context, book.id, onChanged: onChanged),
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              coverOf(book),
              if ((book.percent ?? 0) > 0 && book.status != ReadStatus.read)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _ProgressBar(book.percent! / 100, height: 3),
                ),
              if (volumes > 1)
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: skin.accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      context.l.seriesVolumes(volumes),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: skin.onAccent,
                      ),
                    ),
                  ),
                ),
              if (book.status == ReadStatus.read)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: skin.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check,
                      size: 12,
                      color: skin.onAccent,
                      semanticLabel: context.l.markRead,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, height: 1.3, color: skin.text),
          ),
          if (book.authors.isNotEmpty)
            Text(
              book.authorLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: skin.muted),
            ),
        ],
      ),
    );
  }
}

/// Zeile für die Listenansicht.
class BookRow extends StatelessWidget {
  const BookRow({super.key, required this.book, this.onChanged});

  final Book book;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final series = book.series == null
        ? null
        : book.seriesIndex == null
        ? book.series!
        : '${book.series} ${formatNumber(book.seriesIndex!)}';
    return _BookButton(
      book: book,
      onTap: () => openBook(context, book.id, onChanged: onChanged),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            coverOf(book, width: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: skin.text),
                  ),
                  Text(
                    [
                      book.authorLine,
                      ?series,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: skin.muted),
                  ),
                ],
              ),
            ),
            if (book.percent != null && book.percent! > 0)
              Text(
                context.l.percentDone(book.percent!.round()),
                style: TextStyle(fontSize: 12, color: skin.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Karte „Weiterlesen“ mit Fortschritt.
class ContinueCard extends StatelessWidget {
  const ContinueCard({super.key, required this.book, this.onChanged});

  final Book book;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final percent = (book.percent ?? 0).round();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: _BookButton(
        book: book,
        onTap: () => openBook(context, book.id, onChanged: onChanged),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              coverOf(book, width: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'EB Garamond',
                        fontSize: 20,
                        height: 1.15,
                        color: skin.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      book.authorLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: skin.muted),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      context.l.percentDone(percent),
                      style: TextStyle(fontSize: 12, color: skin.muted),
                    ),
                    const SizedBox(height: 6),
                    _ProgressBar(percent / 100),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar(this.value, {this.height = 4});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: height),
  );
}

/// Ein Buch als ein einziger Knopf für Screenreader: „Titel, Autor“ statt Bild, Text und Text.
class _BookButton extends StatelessWidget {
  const _BookButton({
    required this.book,
    required this.onTap,
    required this.child,
    this.borderRadius,
  });

  final Book book;
  final VoidCallback onTap;
  final Widget child;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: [book.title, book.authorLine].where((s) => s.isNotEmpty).join(', '),
    excludeSemantics: true,
    child: InkWell(onTap: onTap, borderRadius: borderRadius, child: child),
  );
}

/// Überschrift mit einer waagrechten Reihe Cover, z. B. „Mehr aus der Reihe“.
/// Ohne Treffer bleibt sie unsichtbar.
class BookStrip extends StatefulWidget {
  const BookStrip({
    super.key,
    required this.title,
    required this.load,
    this.exclude,
    this.onChanged,
  });

  final String title;
  final Future<List<Book>> Function() load;

  /// Dieses Buch nicht zeigen (das gerade geöffnete)
  final int? exclude;
  final VoidCallback? onChanged;

  @override
  State<BookStrip> createState() => _BookStripState();
}

class _BookStripState extends State<BookStrip> {
  late final _books = widget.load().catchError((_) => <Book>[]);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return FutureBuilder<List<Book>>(
      future: _books,
      builder: (context, snap) {
        final books = [
          for (final b in snap.data ?? const <Book>[])
            if (b.id != widget.exclude) b,
        ];
        if (books.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(widget.title),
              const SizedBox(height: 14),
              SizedBox(
                height: wide ? 250 : 200,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 16),
                  itemBuilder: (context, i) => SizedBox(
                    width: wide ? 130 : 96,
                    child: BookTile(
                      book: books[i],
                      onChanged: widget.onChanged,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
