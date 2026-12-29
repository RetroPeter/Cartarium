import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../core/models.dart';
import '../core/scope.dart';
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
  square: b.kind.isAudio,
);

/// Cover mit Titel und Autor für Raster und Leisten.
class BookTile extends StatelessWidget {
  const BookTile({
    super.key,
    required this.book,
    this.onChanged,
    this.onRemove,
    this.frame = 2 / 3,
  });

  final Book book;
  final VoidCallback? onChanged;

  /// Aus dem geöffneten Regal nehmen (langer Druck oder Rechtsklick)
  final VoidCallback? onRemove;

  /// Seitenverhältnis des Platzes fürs Cover; das Cover steht darin unten,
  /// damit Cover einer Reihe auf einer Kante stehen und die Titel bündig sind.
  final double frame;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final volumes = book.seriesCount ?? 0;
    return _BookButton(
      book: book,
      // Eine zusammengefasste Reihe steht für mehrere Bücher
      onRemove: book.isCollapsedSeries ? null : onRemove,
      onTap: () => _open(context, book, onChanged),
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: frame,
            // Die Breite der Kachel entscheidet über die Größe des Bandes
            child: LayoutBuilder(
              builder: (context, box) => Align(
                alignment: Alignment.bottomCenter,
                child: Stack(
                  children: [
                    coverOf(book),
                    if (book.shownProgress > 0 && !book.shownRead)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _ProgressBar(book.shownProgress, height: 3),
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
                            color: skin.fill,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            context.l.seriesVolumes(volumes),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: skin.onFill,
                            ),
                          ),
                        ),
                      ),
                    if (book.seriesNumber case final number?)
                      Positioned(
                        left: 10,
                        top: 0,
                        child: _SeriesRibbon(
                          number,
                          small: box.maxWidth < _SeriesRibbon.fullFrom,
                        ),
                      ),
                    // Unten rechts liegt sonst nichts: Der Balken darunter erscheint nur
                    // bei ungelesenen Büchern, der Auswahlkasten sitzt oben rechts
                    if (book.shownRead)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        // Groß und mit dunklem Rand, damit er auch auf hellen Covern auffällt
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: skin.fill,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: skin.background,
                              width: 2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x80000000),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.check,
                            size: 16,
                            color: skin.onFill,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            book.shownTitle,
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

/// Zusammengefasste Reihe: der Tipp öffnet die ganze Reihe, sonst das Buch
void _open(BuildContext context, Book book, VoidCallback? onChanged) =>
    book.isCollapsedSeries
    ? openSeriesNamed(context, book.series!)
    : openBook(context, book.id, onChanged: onChanged);

/// Zeile für die Listenansicht.
class BookRow extends StatelessWidget {
  const BookRow({super.key, required this.book, this.onChanged, this.onRemove});

  final Book book;
  final VoidCallback? onChanged;

  /// Aus dem geöffneten Regal nehmen (langer Druck oder Rechtsklick)
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    // Eine zusammengefasste Reihe heißt schon wie die Reihe; wie auf der Kachel steht die Bandzahl dabei
    final series = book.isCollapsedSeries
        ? context.l.seriesVolumes(book.seriesCount!)
        : book.series == null
        ? null
        : book.seriesIndex == null
        ? book.series!
        : '${book.series} ${formatNumber(book.seriesIndex!)}';
    return _BookButton(
      book: book,
      onRemove: book.isCollapsedSeries ? null : onRemove,
      onTap: () => _open(context, book, onChanged),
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
                    book.shownTitle,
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
            if (book.shownProgress > 0)
              Text(
                book.isCollapsedSeries
                    ? context.l.seriesReadOf(
                        book.seriesRead!,
                        book.seriesCount!,
                      )
                    : context.l.percentDone(book.percent!.round()),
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
        // Kein Interesse mehr: zurück auf ungelesen, dann verschwindet es von der Startseite
        removeLabel: book.kind.isAudio
            ? context.l.markUnheard
            : context.l.markUnread,
        onRemove: () async {
          final repo = context.repo;
          if (await run(
            context,
            () => repo.setStatus(book.id, ReadStatus.unread),
          )) {
            onChanged?.call();
          }
        },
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

/// Lesebändchen an der Oberkante des Covers mit der Nummer in der Reihe. Dunkel mit
/// Gold in jedem Farbschema: Es liegt auf dem Cover, nicht auf der Oberfläche der App.
class _SeriesRibbon extends StatelessWidget {
  const _SeriesRibbon(this.number, {required this.small});

  /// Ab dieser Kachelbreite die volle Größe. Darunter (Handy, kleine Karten) eine Stufe
  /// kleiner, sonst ragt das Band in den Titel auf dem Cover.
  static const fullFrom = 120.0;

  final String number;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final settings = context.app.settings;
    final long = number.length > 2;
    final (width, font, top, bottom) = small
        ? (long ? 30.0 : 24.0, 12.0, 4.0, 10.0)
        : (long ? 34.0 : 28.0, 13.0, 5.0, 12.0);
    // Abschaltbar unter „Ansicht anpassen“; gilt sofort in allen offenen Listen
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => !settings.seriesNumberOnCover
          ? const SizedBox.shrink()
          : ClipPath(
              clipper: const _RibbonClip(),
              child: Container(
                width: width,
                padding: EdgeInsets.fromLTRB(3, top, 3, bottom),
                decoration: BoxDecoration(
                  color: Skin.dark.panel,
                  border: Border.symmetric(
                    vertical: BorderSide(color: Skin.dark.accent),
                  ),
                ),
                // Vier und mehr Zeichen („12.5“) werden kleiner statt abgeschnitten
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    number,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: font,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: Skin.dark.accent,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Unten eingekerbt wie ein Lesebändchen
class _RibbonClip extends CustomClipper<Path> {
  const _RibbonClip();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width / 2, size.height * 0.8)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_RibbonClip old) => false;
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
    this.onRemove,
    this.removeLabel,
    this.borderRadius,
  });

  final Book book;
  final VoidCallback onTap;

  /// Aktion im Menü (langes Drücken, Rechtsklick); ohne [removeLabel] „Aus Regal entfernen“
  final VoidCallback? onRemove;
  final String? removeLabel;
  final Widget child;
  final BorderRadius? borderRadius;

  Future<void> _menu(BuildContext context, Offset at) async {
    final remove = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(
          value: true,
          child: ListTile(
            leading: Icon(
              removeLabel == null
                  ? Icons.bookmark_remove_outlined
                  : Icons.restart_alt,
            ),
            title: Text(removeLabel ?? context.l.removeFromShelf),
          ),
        ),
      ],
    );
    if (remove == true) onRemove!();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final button = Semantics(
      button: true,
      label: [
        book.shownTitle,
        book.authorLine,
        if ((book.series, book.seriesNumber) case (final name?, final number?))
          '$name $number',
        if (book.shownRead) l.statusRead,
      ].where((s) => s.isNotEmpty).join(', '),
      excludeSemantics: true,
      customSemanticsActions: onRemove == null
          ? null
          : {
              CustomSemanticsAction(label: removeLabel ?? l.removeFromShelf):
                  onRemove!,
            },
      child: InkWell(onTap: onTap, borderRadius: borderRadius, child: child),
    );
    if (onRemove == null) return button;
    return GestureDetector(
      onLongPressStart: (d) => _menu(context, d.globalPosition),
      onSecondaryTapUp: (d) => _menu(context, d.globalPosition),
      child: button,
    );
  }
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
                // Cover 2:3 plus zwei Zeilen Titel und eine Zeile Autor
                height: (wide ? 130 : 96) * 1.5 + 66,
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
