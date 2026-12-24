import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'editor_page.dart' show openMetadataEditor;
import 'match_panel.dart' show providerName;
import 'match_widgets.dart' show HitCover, SourceBadge;

/// „Abgleich prüfen“: was der automatische Abgleich nicht allein übernommen hat,
/// was er übernommen hat (mit Rückgängig) und wo er nichts fand.
class AutoMatchReviewPage extends StatefulWidget {
  const AutoMatchReviewPage({super.key});

  @override
  State<AutoMatchReviewPage> createState() => _AutoMatchReviewPageState();
}

class _AutoMatchReviewPageState extends State<AutoMatchReviewPage> {
  static const _acceptFrom = 70;
  var _status = 'review';
  AutoMatchSummary? _summary;
  List<AutoMatchItem>? _items;
  String? _cursor;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.repo;
    try {
      final (summary, page) = await (
        repo.autoMatchSummary(),
        repo.autoMatchItems(_status),
      ).wait;
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _items = page.items;
        _cursor = page.nextCursor;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _more() async {
    final page = await context.repo.autoMatchItems(_status, cursor: _cursor);
    if (!mounted) return;
    setState(() {
      _items = [...?_items, ...page.items];
      _cursor = page.nextCursor;
    });
  }

  Future<void> _act(Future<void> Function() action, {String? success}) async {
    if (await run(context, action, success: success)) await _load();
  }

  Future<void> _acceptAll() async {
    final l = context.l;
    final repo = context.repo;
    if (!await confirm(
      context,
      l.acceptAboveConfirm(_acceptFrom),
      action: l.takeOver,
    )) {
      return;
    }
    var n = 0;
    if (!mounted) return;
    await _act(() async => n = await repo.acceptAllAutoMatch(_acceptFrom));
    if (mounted) showMessage(context, l.acceptedCount(n));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l.reviewMatches)),
    body: _error != null
        ? ErrorView(_error!, onRetry: _load)
        : _summary == null || _items == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [_content(context)],
          ),
  );

  Widget _content(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final summary = _summary!;
    final items = _items!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.pending > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Icon(Icons.circle, size: 9, color: Skin.ok),
                const SizedBox(width: 8),
                Text(
                  l.autoMatchRunning(
                    summary.currentLibrary ?? '',
                    summary.pending,
                  ),
                  style: TextStyle(color: skin.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        for (final p in summary.paused)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(Icons.pause_circle_outline, size: 16, color: skin.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.providerPausedUntil(
                      providerName(p.provider),
                      TimeOfDay.fromDateTime(p.until).format(context),
                    ),
                    style: TextStyle(color: skin.muted, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'review',
                  label: Text(l.reviewTab(summary.review)),
                ),
                ButtonSegment(
                  value: 'applied',
                  label: Text(l.appliedTab(summary.applied)),
                ),
                ButtonSegment(
                  value: 'none',
                  label: Text(l.noHitTab(summary.none)),
                ),
              ],
              selected: {_status},
              onSelectionChanged: (s) {
                setState(() {
                  _status = s.first;
                  _items = null;
                });
                _load();
              },
            ),
            if (_status == 'review' && items.isNotEmpty)
              OutlinedButton(
                onPressed: _acceptAll,
                child: Text(l.acceptAbove(_acceptFrom)),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(l.nothingToReview, style: TextStyle(color: skin.muted)),
          ),
        for (final item in items)
          _Row(
            item: item,
            status: _status,
            onAccept: () => _act(
              () => context.repo.acceptAutoMatch(item.bookId),
              success: l.saved,
            ),
            onCompare: () => openMetadataEditor(context, ids: [item.bookId]),
            onSkip: () =>
                _act(() => context.repo.dismissAutoMatch(item.bookId)),
            onUndo: () => _act(
              () => context.repo.undoAutoMatch(item.bookId),
              success: l.undone,
            ),
          ),
        if (_cursor != null)
          Center(
            child: TextButton(onPressed: _more, child: Text(l.loadMore)),
          ),
      ],
    );
  }
}

String _reason(L l, String reason) => switch (reason) {
  'isbn' => l.reasonIsbn,
  'score' => l.reasonScore,
  'manual' => l.reasonManual,
  'below_min' => l.reasonBelowMin,
  'close_second' => l.reasonClose,
  'comic_issue' => l.reasonComic,
  'no_hit' => l.reasonNoHit,
  _ => reason,
};

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.status,
    required this.onAccept,
    required this.onCompare,
    required this.onSkip,
    required this.onUndo,
  });

  final AutoMatchItem item;
  final String status;
  final VoidCallback onAccept, onCompare, onSkip, onUndo;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final hit = item.hit;
    final (fg, bg) = switch (status) {
      'applied' => (Skin.ok, Skin.ok.withValues(alpha: .14)),
      'none' => (Skin.danger, Skin.danger.withValues(alpha: .12)),
      _ => (skin.accent, skin.accent.withValues(alpha: .14)),
    };
    final book = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookCover(
          bookId: item.bookId,
          title: item.title,
          author: item.authors.join(', '),
          hasCover: item.hasCover,
          width: 44,
          square: item.kind.isAudio,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                item.authors.join(', '),
                style: TextStyle(color: skin.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
    final match = hit == null
        ? Text(l.reasonNoHit, style: TextStyle(color: skin.muted))
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HitCover(hit.coverUrl, width: 44, square: item.kind.isAudio),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hit.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (hit.series case final s?)
                      Text(
                        s.number == null
                            ? s.name
                            : l.matchSeries(s.name, formatNumber(s.number!)),
                        style: TextStyle(color: skin.accent, fontSize: 12.5),
                      ),
                    Text(
                      [
                        hit.authors.join(', '),
                        ?hit.publisher,
                        if (hit.published case final p?) displayDate(l, p),
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: TextStyle(color: skin.muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final s in item.sources) SourceBadge(s),
                        if (item.score case final score?)
                          Text(
                            '$score %',
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
    final reason = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        _reason(l, item.reason),
        style: TextStyle(
          color: fg,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: switch (status) {
        'applied' => [
          OutlinedButton(onPressed: onUndo, child: Text(l.undoHit)),
        ],
        'none' => [
          OutlinedButton(onPressed: onCompare, child: Text(l.searchMyself)),
          TextButton(onPressed: onSkip, child: Text(l.skipHit)),
        ],
        _ => [
          FilledButton(onPressed: onAccept, child: Text(l.takeOver)),
          OutlinedButton(onPressed: onCompare, child: Text(l.compareHit)),
          TextButton(onPressed: onSkip, child: Text(l.skipHit)),
        ],
      },
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 900
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: book),
                    Icon(Icons.arrow_forward, color: skin.muted, size: 18),
                    const SizedBox(width: 12),
                    Expanded(child: match),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 190,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: reason,
                      ),
                    ),
                    SizedBox(width: 300, child: actions),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    book,
                    const SizedBox(height: 10),
                    match,
                    const SizedBox(height: 10),
                    reason,
                    const SizedBox(height: 10),
                    actions,
                  ],
                ),
        ),
      ),
    );
  }
}
