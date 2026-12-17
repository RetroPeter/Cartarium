import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/texts.dart';
import '../pages/book_page.dart' show formatBytes;
import '../theme/skin.dart';
import '../widgets/cover.dart';

/// Ladebildschirm des Lesers: oben das Cover, darunter ein Buch, das sich mit
/// dem Download füllt, dann Prozent und MB – alles mittig.
class ReaderLoading extends StatelessWidget {
  const ReaderLoading({super.key, required this.book, this.download});

  final BookDetail book;

  /// Stand des Downloads; ohne ihn (Datei schon da, Comic Seite für Seite)
  /// bleibt das Buch leer und es steht keine Zahl darunter.
  final ({int received, int total})? download;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final d = download;
    final share = d == null || d.total <= 0
        ? 0.0
        : (d.received / d.total).clamp(0.0, 1.0);
    final percent = (share * 100).round();
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: context.l.readerLoading,
      value: d != null && d.total > 0 ? '$percent %' : null,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: BookCover(
                  bookId: book.id,
                  title: book.title,
                  author: book.authorLine,
                  hasCover: book.hasCover,
                  width: 170,
                  square: book.kind == BookKind.audiobook,
                ),
              ),
              const SizedBox(height: 22),
              TweenAnimationBuilder<double>(
                tween: Tween(end: share),
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                builder: (context, value, _) => CustomPaint(
                  size: const Size.square(104),
                  painter: _FillingBook(
                    share: value,
                    line: skin.line,
                    fill: skin.accent,
                  ),
                ),
              ),
              if (d != null) ...[
                if (d.total > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '$percent %',
                    style: TextStyle(
                      fontFamily: 'Cinzel',
                      fontSize: 30,
                      height: 1,
                      color: skin.accent,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  d.total > 0
                      ? context.l.readerLoaded(
                          formatBytes(d.received),
                          formatBytes(d.total),
                        )
                      : formatBytes(d.received),
                  style: TextStyle(fontSize: 14, color: skin.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Aufgeschlagenes Buch (24er-Raster wie die übrigen Symbole), von unten gefüllt.
class _FillingBook extends CustomPainter {
  _FillingBook({required this.share, required this.line, required this.fill});

  final double share;
  final Color line;
  final Color fill;

  static final Path _pages = Path()
    ..moveTo(12, 6.5)
    ..cubicTo(10.3, 5, 7.8, 4.5, 4.5, 4.5)
    ..relativeLineTo(0, 13)
    ..relativeCubicTo(3.3, 0, 5.8, .5, 7.5, 2)
    ..relativeCubicTo(1.7, -1.5, 4.2, -2, 7.5, -2)
    ..relativeLineTo(0, -13)
    ..relativeCubicTo(-3.3, 0, -5.8, .5, -7.5, 2)
    ..close();
  static final Path _outline = Path()
    ..addPath(_pages, Offset.zero)
    ..moveTo(12, 6.5)
    ..lineTo(12, 19.5);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_outline, stroke..color = line);
    if (share <= 0) return;
    // Füllhöhe: die Seiten reichen von y 4,5 bis 19,5
    canvas.clipRect(Rect.fromLTRB(0, 4.5 + 15 * (1 - share), 24, 24));
    canvas.drawPath(_pages, Paint()..color = fill.withValues(alpha: .85));
    canvas.drawPath(_outline, stroke..color = fill);
  }

  @override
  bool shouldRepaint(_FillingBook old) =>
      old.share != share || old.line != line || old.fill != fill;
}
