import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'book_panel.dart';
import 'match_panel.dart';
import 'match_widgets.dart' show CoverCompare, HitCover, SourceBadge;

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

  /// Buch, das in „Prüfen“ gerade angezeigt wird
  var _index = 0;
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
        _index = page.items.isEmpty
            ? 0
            : _index.clamp(0, page.items.length - 1);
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

  Future<void> _clearQueue() async {
    final l = context.l;
    final repo = context.repo;
    if (await confirm(
      context,
      l.clearQueueConfirm,
      action: l.clearQueue,
      danger: true,
    )) {
      await _act(repo.clearAutoMatchQueue);
    }
  }

  /// Selbst prüfen: das Formular des Buchs als eigene Seite über der Liste. Wer von Hand
  /// speichert, nimmt das Buch aus der Liste (der Server trägt es aus); danach neu laden,
  /// die Liste bleibt an ihrem Platz und zeigt das nächste Buch
  Future<void> _edit(int bookId) async {
    final repo = context.repo;
    BookDetail? book;
    if (!await run(context, () async => book = await repo.book(bookId)) ||
        !mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(context.l.navMetadata)),
          body: BookPanel(books: [book!], index: 0, onSaved: () {}),
        ),
      ),
    );
    if (mounted) await _load();
  }

  /// Zum Buch [i] in „Prüfen“; am Ende der geladenen Seite die nächste holen
  Future<void> _go(int i) async {
    if (i >= _items!.length && _cursor != null) await _more();
    if (mounted) setState(() => _index = i % _items!.length);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final step = _status == 'review' && items != null && items.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(context.l.reviewMatches)),
      body: _error != null
          ? ErrorView(_error!, onRetry: _load)
          : _summary == null || items == null
          ? const Center(child: CircularProgressIndicator())
          : step
          ? _step(context, items)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [_content(context)],
            ),
    );
  }

  Widget _step(BuildContext context, List<AutoMatchItem> items) {
    final l = context.l;
    final repo = context.repo;
    final item = items[_index];
    final total = _summary!.review;
    return _Step(
      key: ValueKey(item.bookId),
      header: _content(context),
      item: item,
      position: l.matchStepOf(_index + 1, total),
      onPrevious: _index > 0 ? () => _go(_index - 1) : null,
      onNext: total > 1 ? () => _go(_index + 1) : null,
      // Ohne Meldung: sie läge über den Knöpfen, und das nächste Buch zeigt den Erfolg
      onTake: (fields) =>
          _act(() => repo.acceptAutoMatch(item.bookId, fields: fields)),
      onDone: () => _act(() => repo.dismissAutoMatch(item.bookId)),
      onOther: () => _edit(item.bookId),
    );
  }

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
                Flexible(
                  child: Text(
                    l.autoMatchRunning(
                      summary.currentLibrary ?? '',
                      summary.pending,
                    ),
                    style: TextStyle(color: skin.muted, fontSize: 13),
                  ),
                ),
                if (context.app.session.user!.isAdmin) ...[
                  const SizedBox(width: 8),
                  TextButton(onPressed: _clearQueue, child: Text(l.clearQueue)),
                ],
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
        if (_status != 'review')
          for (final item in items)
            _Row(
              item: item,
              status: _status,
              onCompare: () => _edit(item.bookId),
              onSkip: () =>
                  _act(() => context.repo.dismissAutoMatch(item.bookId)),
              onUndo: () => _act(
                () => context.repo.undoAutoMatch(item.bookId),
                success: l.undone,
              ),
            ),
        if (_cursor != null && _status != 'review')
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
    required this.onCompare,
    required this.onSkip,
    required this.onUndo,
  });

  final AutoMatchItem item;
  final String status;
  final VoidCallback onCompare, onSkip, onUndo;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final hit = item.hit;
    final (fg, bg) = switch (status) {
      'applied' => (Skin.ok, Skin.ok.withValues(alpha: .14)),
      _ => (Skin.danger, Skin.danger.withValues(alpha: .12)),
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
        _ => [
          OutlinedButton(onPressed: onCompare, child: Text(l.searchMyself)),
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

/// Ein Buch aus „Prüfen“: Cover und Felder mit Häkchen, unten die Knöpfe
class _Step extends StatefulWidget {
  const _Step({
    super.key,
    required this.header,
    required this.item,
    required this.position,
    required this.onPrevious,
    required this.onNext,
    required this.onTake,
    required this.onDone,
    required this.onOther,
  });

  /// Laufender Abgleich, Reiter usw.; scrollt mit, damit auf dem Handy Platz bleibt
  final Widget header;
  final AutoMatchItem item;

  /// „1 von 25“
  final String position;
  final VoidCallback? onPrevious, onNext;
  final ValueChanged<Set<String>> onTake;
  final VoidCallback onDone, onOther;

  @override
  State<_Step> createState() => _StepState();
}

class _StepState extends State<_Step> {
  MatchCurrent? _current;
  Object? _error;
  Set<String> _take = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final book = await context.repo.book(widget.item.bookId);
      if (!mounted) return;
      final current = matchCurrentOf(book);
      final hit = widget.item.hit;
      setState(() {
        _current = current;
        _error = null;
        // Vorbelegt wie der automatische Abgleich: seine Felder, ohne Ersetzen nur leere
        _take = hit == null
            ? {}
            : {
                for (final f in current.preset(
                  hit,
                  onlyEmpty: !widget.item.overwrite,
                ))
                  if (widget.item.uses(f)) f,
              };
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _toggle(String field, bool on) =>
      setState(() => on ? _take.add(field) : _take.remove(field));

  /// Gilt, bis man es wieder umstellt: auch beim nächsten Buch und nach einem Neustart
  Future<void> _setShowAll(bool on) async {
    await context.app.settings.setMatchShowAll(on);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              widget.header,
              if (_error != null)
                ErrorView(_error!, onRetry: _load)
              else if (current == null)
                const Center(child: CircularProgressIndicator())
              else
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: _card(context, current),
                  ),
                ),
            ],
          ),
        ),
        if (current != null) _buttons(context),
      ],
    );
  }

  Widget _card(BuildContext context, MatchCurrent current) {
    final l = context.l;
    final skin = context.skin;
    final item = widget.item;
    final hit = item.hit;
    final square = item.kind.isAudio;
    final showAll = context.app.settings.matchShowAll;
    final source = [
      ...item.sources.map(providerName),
      if (item.score case final s?) '$s %',
      _reason(l, item.reason),
    ].join(' · ');
    final rows = [
      if (hit != null)
        for (final f in matchFields)
          if (f != 'cover' && current.offers(f))
            if (hitValue(hit, f) case final v? when v.isNotEmpty)
              if (showAll || !current.same(f, v)) (f, v),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: l.previous,
                  onPressed: widget.onPrevious,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        item.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${widget.position} · $source',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: skin.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.next,
                  onPressed: widget.onNext,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hit != null && hit.coverUrl != null)
              CoverCompare(
                current: current,
                title: item.title,
                covers: hit.covers,
                square: square,
                width: square ? 170 : 130,
                take: _take.contains('cover'),
                locked: current.isLocked('cover'),
                onTake: (on) => _toggle('cover', on),
              ),
            for (final (f, v) in rows)
              MatchFieldRow(
                label: matchFieldLabel(l, f),
                now: matchDisplay(l, f, current.values[f] ?? ''),
                offered: matchDisplay(l, f, v),
                same: current.same(f, v),
                locked: current.isLocked(f),
                take: _take.contains(f),
                onTake: (on) => _toggle(f, on),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _setShowAll(!showAll),
                child: Text(showAll ? l.matchShowDiff : l.matchShowAll),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Fest am unteren Rand, damit die Knöpfe auch bei langer Beschreibung zu sehen sind
  Widget _buttons(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: skin.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: widget.onNext,
                    child: Text(l.skipHit),
                  ),
                  OutlinedButton(
                    onPressed: widget.onDone,
                    child: Text(l.matchDoneNext),
                  ),
                  FilledButton(
                    onPressed: _take.isEmpty
                        ? null
                        : () => widget.onTake({..._take}),
                    child: Text(
                      _take.isEmpty
                          ? l.matchNothingPicked
                          : l.matchTakeNext(_take.length),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: widget.onOther,
                child: Text(l.matchOtherHits),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
