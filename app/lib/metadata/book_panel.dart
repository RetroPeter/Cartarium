import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../pages/metadata_form.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'match.dart';
import 'match_panel.dart';

/// Ein Buch im Editor: Kopf mit ◀ ▶ durch die Liste, Reiter „Angaben“ (Formular)
/// und „Abgleich“ (online, übernimmt direkt).
class BookPanel extends StatefulWidget {
  const BookPanel({
    super.key,
    required this.books,
    required this.index,
    required this.onSaved,
    this.onNavigate,
    this.onClose,
  });

  final List<BookDetail> books;
  final int index;
  final VoidCallback onSaved;

  /// Blättern über die Liste des Editors (breit); ohne blättert das Feld selbst (Handy)
  final ValueChanged<BookDetail>? onNavigate;
  final VoidCallback? onClose;

  @override
  State<BookPanel> createState() => _BookPanelState();
}

class _BookPanelState extends State<BookPanel> {
  late int _index = widget.index;

  /// Nach dem Speichern frisch vom Server
  final _fresh = <int, BookDetail>{};

  BookDetail get _book {
    final b = widget.books[_index];
    return _fresh[b.id] ?? b;
  }

  void _go(int i) {
    final b = widget.books[i];
    if (widget.onNavigate != null) return widget.onNavigate!(b);
    setState(() => _index = i);
  }

  Future<void> _refresh() async {
    final id = _book.id;
    try {
      final b = await context.repo.book(id);
      if (mounted) setState(() => _fresh[id] = b);
    } catch (_) {}
    widget.onSaved();
  }

  Future<void> _applyHit(MetadataResult hit, Set<String> fields) async {
    final ok = await run(
      context,
      () => context.repo.editBook(_book.id, editFromHit(hit, fields)),
      success: context.l.saved,
    );
    if (ok) {
      if (fields.contains('cover')) forgetCover(_book.id);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final b = _book;
    final format = b.files.firstOrNull?.format.toUpperCase();
    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: l.previous,
                  onPressed: _index > 0 ? () => _go(_index - 1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  l.metadataBookOf(_index + 1, widget.books.length),
                  style: TextStyle(color: skin.muted, fontSize: 13),
                ),
                IconButton(
                  tooltip: l.next,
                  onPressed: _index < widget.books.length - 1
                      ? () => _go(_index + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
                const Spacer(),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: l.close,
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            Row(
              children: [
                BookCover(
                  bookId: b.id,
                  title: b.title,
                  author: b.authors.firstOrNull ?? '',
                  hasCover: b.hasCover,
                  width: 54,
                  square: b.kind == BookKind.audiobook,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'EB Garamond',
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        [
                          b.authors.join(', '),
                          ?format,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: TextStyle(color: skin.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: l.metadataDetails),
                Tab(text: l.matchTab),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: MetadataForm(
                      key: ValueKey('${b.id}-${b.updatedAt}'),
                      book: b,
                      onSaved: ({bool coverChanged = false}) {
                        if (coverChanged) forgetCover(b.id);
                        _refresh();
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: MatchPanel(
                      key: ValueKey('match${b.id}-${b.updatedAt}'),
                      target: MatchTarget.of(b),
                      current: matchCurrentOf(b),
                      onApply: _applyHit,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
