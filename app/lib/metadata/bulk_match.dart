import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'bulk.dart';
import 'bulk_panel.dart';
import 'match.dart';
import 'match_panel.dart';

/// Ab dieser Übereinstimmung ist ein Vorschlag vorausgewählt
const sureScore = 80;

/// Höchstens so viele Bücher auf einmal online abgleichen (die Quellen begrenzen Anfragen)
const maxBulkMatch = 50;

/// Abstand zwischen Suche und Nachfrage: Comic Vine bittet um höchstens eine Abfrage je
/// Sekunde und sperrt sonst für eine Stunde
const _detailPause = Duration(seconds: 1);

class _Row {
  _Row(this.book);
  final BookDetail book;
  List<MatchHit>? hits;
  Object? error;
  MatchHit? chosen;
  Set<String> fields = {};
  bool take = false;
}

/// Sammelabgleich: pro Buch der beste Treffer aller Quellen, sichere Vorschläge
/// sind angehakt; unsichere wählt man selbst.
class BulkMatch extends StatefulWidget {
  const BulkMatch({super.key, required this.books, required this.onSaved});
  final List<BookDetail> books;
  final VoidCallback onSaved;

  @override
  State<BulkMatch> createState() => _BulkMatchState();
}

class _BulkMatchState extends State<BulkMatch> {
  late final _rows = [for (final b in widget.books.take(maxBulkMatch)) _Row(b)];
  bool _running = false;
  bool _onlyEmpty = true;
  bool _replaceCover = false;
  List<String> _providers = const [];

  Set<String> _fieldsFor(_Row r, MatchHit hit) {
    final fields = matchCurrentOf(
      r.book,
    ).preset(hit.result, onlyEmpty: _onlyEmpty);
    if (!_replaceCover && r.book.hasCover) fields.remove('cover');
    return fields;
  }

  void _choose(_Row r, MatchHit? hit, {bool? take}) {
    r.chosen = hit;
    r.fields = hit == null ? {} : _fieldsFor(r, hit);
    r.take =
        take ?? (hit != null && hit.score >= sureScore && r.fields.isNotEmpty);
  }

  Future<void> _start() async {
    final repo = context.repo;
    setState(() => _running = true);
    try {
      _providers = [
        for (final (id, ok) in await repo.metadataProviders())
          if (ok) id,
      ];
    } catch (e) {
      if (mounted) showMessage(context, errorText(context, e));
      setState(() => _running = false);
      return;
    }
    // Zwei Bücher gleichzeitig: schneller, ohne die Quellen zu überlasten
    var next = 0;
    Future<void> worker() async {
      while (next < _rows.length && mounted) {
        final r = _rows[next++];
        final target = MatchTarget.of(r.book);
        final query = (target.isbn ?? '').isNotEmpty
            ? target.isbn!
            : target.query;
        try {
          final sources = [
            for (final p in _providers)
              if (!target.offByDefault.contains(p)) p,
          ];
          var hits = (await searchAll(repo, target, query, sources)).hits;
          if (hits.isEmpty && query != target.query) {
            hits = (await searchAll(repo, target, target.query, sources)).hits;
          }
          // Zeichner, Handlungsbögen und Verlag kosten eine eigene Abfrage: nur für den
          // Vorschlag, also höchstens eine je Buch
          if (hits.firstOrNull case final best?
              when best.result.openDetail != null) {
            await Future<void>.delayed(_detailPause);
            if (!mounted) return;
            hits = [await detailedHit(repo, best), ...hits.skip(1)];
          }
          r.hits = hits;
          _choose(r, hits.firstOrNull);
        } catch (e) {
          r.error = e;
        }
        if (mounted) setState(() {});
      }
    }

    await Future.wait([worker(), worker()]);
    if (mounted) setState(() => _running = false);
  }

  /// Unsicherer Vorschlag: Treffer im Dialog vergleichen und wählen
  Future<void> _pick(_Row r) async {
    final picked = await showMatchDialog<(MetadataResult, Set<String>)>(
      context,
      target: MatchTarget.of(r.book),
      current: matchCurrentOf(r.book),
      result: (hit, fields) => (hit, fields),
    );
    if (picked == null || !mounted) return;
    final (hit, fields) = picked;
    setState(() {
      r.chosen = MatchHit(
        hit,
        [hit.provider],
        1,
        matchScore(MatchTarget.of(r.book), hit),
      );
      r.fields = fields;
      r.take = fields.isNotEmpty;
    });
  }

  Future<void> _apply() async {
    final plan = [
      for (final r in _rows)
        if (r.take && r.chosen != null && r.fields.isNotEmpty)
          Planned(
            r.book,
            editFromHit(
              r.chosen!.result,
              r.fields,
              series: r.book.series,
              arcs: r.book.arcs,
              tags: r.book.tags,
            ),
            [
              for (final f in r.fields)
                (
                  field: f,
                  before: f == 'cover'
                      ? (r.book.hasCover ? context.l.coverPresent : '')
                      : matchDisplay(
                          context.l,
                          f,
                          matchCurrentOf(r.book).values[f] ?? '',
                        ),
                  after: f == 'cover'
                      ? context.l.matchNewCover
                      : f == 'tags'
                      ? mergeTags(r.book.tags, r.chosen!.result.tags).join(', ')
                      : matchDisplay(
                          context.l,
                          f,
                          hitValue(r.chosen!.result, f) ?? '',
                        ),
                ),
            ],
          ),
    ];
    final saved = await previewAndApply(context, plan, total: _rows.length);
    if (!saved) return;
    for (final p in plan) {
      if (p.edit.coverUrl != null) forgetCover(p.book.id);
    }
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final started = _rows.any((r) => r.hits != null || r.error != null);
    final count = _rows.where((r) => r.take).length;
    void reselect() => setState(() {
      for (final r in _rows) {
        if (r.chosen != null) _choose(r, r.chosen);
      }
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.books.length > maxBulkMatch
              ? l.bulkMatchLimit(maxBulkMatch, widget.books.length)
              : l.bulkMatchHint(sureScore),
          style: TextStyle(color: skin.muted, fontSize: 13),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _onlyEmpty,
          onChanged: (v) {
            _onlyEmpty = v ?? true;
            reselect();
          },
          title: Text(l.bulkMatchOnlyEmpty),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _replaceCover,
          onChanged: (v) {
            _replaceCover = v ?? false;
            reselect();
          },
          title: Text(l.bulkMatchReplaceCover),
        ),
        Expanded(
          child: !started && !_running
              ? Center(
                  child: FilledButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.travel_explore),
                    label: Text(l.bulkMatchStart(_rows.length)),
                  ),
                )
              : ListView(children: [for (final r in _rows) _row(context, r)]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              if (_running) ...[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  l.bulkMatchRunning(
                    _rows
                        .where((r) => r.hits != null || r.error != null)
                        .length,
                    _rows.length,
                  ),
                  style: TextStyle(color: skin.muted, fontSize: 13),
                ),
              ],
              const Spacer(),
              FilledButton(
                onPressed: _running || count == 0 ? null : _apply,
                child: Text(l.bulkMatchApply(count)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, _Row r) {
    final l = context.l;
    final skin = context.skin;
    final hit = r.chosen;
    final String status;
    Widget? action;
    if (r.error != null) {
      status = errorText(context, r.error!);
    } else if (r.hits == null) {
      status = '…';
    } else if (hit == null) {
      status = l.noResults;
      action = TextButton(
        onPressed: () => _pick(r),
        child: Text(l.matchSearch),
      );
    } else {
      status = [
        hit.result.title,
        if (hit.result.published case final p?) displayDate(l, p),
      ].join(' · ');
      action = hit.score < sureScore || r.fields.isEmpty
          ? TextButton(onPressed: () => _pick(r), child: Text(l.matchCheck))
          : null;
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: skin.line)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: r.take,
            semanticLabel: r.book.title,
            onChanged: hit == null || r.fields.isEmpty
                ? null
                : (v) => setState(() => r.take = v ?? false),
          ),
          BookCover(
            bookId: r.book.id,
            title: r.book.title,
            author: r.book.authors.firstOrNull ?? '',
            hasCover: r.book.hasCover,
            width: 28,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: skin.muted, fontSize: 12.5),
                ),
                if (hit != null && r.fields.isNotEmpty)
                  Text(
                    l.bulkMatchFills(
                      r.fields.map((f) => matchFieldLabel(l, f)).join(', '),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF7C9A6E),
                      fontSize: 12.5,
                    ),
                  ),
              ],
            ),
          ),
          if (hit != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '${hit.score} %',
                style: TextStyle(
                  color: hit.score >= sureScore
                      ? const Color(0xFF7C9A6E)
                      : skin.accent,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
          ?action,
        ],
      ),
    );
  }
}
