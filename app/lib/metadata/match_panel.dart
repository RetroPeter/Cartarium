import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'match.dart';

/// Felder, die ein Treffer liefern kann, in der Reihenfolge der Anzeige
const matchFields = [
  'title',
  'authors',
  'published',
  'isbn',
  'language',
  'description',
  'cover',
];

String matchFieldLabel(L l, String field) => switch (field) {
  'title' => l.title,
  'authors' => l.authors,
  'published' => l.published,
  'isbn' => l.isbn,
  'language' => l.language,
  'description' => l.description,
  _ => l.cover,
};

String providerName(String id) => switch (id) {
  'open_library' => 'Open Library',
  'google' => 'Google Books',
  'hardcover' => 'Hardcover',
  'comic_vine' => 'Comic Vine',
  _ => id,
};

/// Wert eines Treffers für ein Feld, als Text wie im Formular
String? hitValue(MetadataResult r, String field) => switch (field) {
  'title' => r.title,
  'authors' => r.authors.isEmpty ? null : r.authors.join(', '),
  'published' => r.published,
  'isbn' => r.isbn,
  'language' => r.language,
  'description' => r.description,
  _ => r.coverUrl,
};

/// Was gerade im Buch steht; Cover nur als „vorhanden“
class MatchCurrent {
  const MatchCurrent({
    required this.bookId,
    required this.values,
    required this.hasCover,
    this.locked = const {},
  });

  /// Feld → Text, wie im Formular
  final Map<String, String> values;
  final int bookId;
  final bool hasCover;
  final Set<String> locked;

  bool isEmpty(String field) =>
      field == 'cover' ? !hasCover : (values[field] ?? '').trim().isEmpty;

  bool same(String field, String? offered) {
    if (field == 'cover' || offered == null) return false;
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');
    return norm(values[field] ?? '') == norm(offered);
  }

  /// Vorauswahl: angebotene Felder, die nicht gesperrt und nicht gleich sind;
  /// mit `onlyEmpty` nur die bisher leeren
  Set<String> preset(MetadataResult r, {required bool onlyEmpty}) => {
    for (final f in matchFields)
      if (hitValue(r, f) case final v? when v.isNotEmpty)
        if (!locked.contains(f) && !same(f, v) && (!onlyEmpty || isEmpty(f))) f,
  };
}

/// Online-Abgleich mit allen eingerichteten Quellen. Ohne [current] wählt ein Tipp den
/// Treffer direkt (z. B. im Eingang); mit [current] folgt der Vergleich Feld für Feld.
class MatchPanel extends StatefulWidget {
  const MatchPanel({
    super.key,
    required this.target,
    required this.onApply,
    this.current,
    this.onClose,
  });

  final MatchTarget target;
  final MatchCurrent? current;
  final void Function(MetadataResult hit, Set<String> fields) onApply;
  final VoidCallback? onClose;

  @override
  State<MatchPanel> createState() => _MatchPanelState();
}

class _MatchPanelState extends State<MatchPanel> {
  late final _query = TextEditingController(text: widget.target.query);
  bool _byIsbn = false;

  /// (Kennung, nutzbar); nicht nutzbare Quellen erscheinen nur als Hinweis
  List<(String, bool)> _providers = const [];
  final _off = <String>{};
  Future<List<MatchHit>>? _hits;
  List<MatchHit> _loaded = const [];

  /// Index des verglichenen Treffers; `null` = Liste
  int? _open;
  Set<String> _take = {};
  bool _onlyEmpty = true;

  @override
  void initState() {
    super.initState();
    context.repo.metadataProviders().then(
      (list) {
        if (!mounted) return;
        setState(() => _providers = list);
        _run();
      },
      onError: (Object e) {
        if (mounted) setState(() => _hits = Future.error(e));
      },
    );
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<String> get _active => [
    for (final (id, ok) in _providers)
      if (ok && !_off.contains(id)) id,
  ];

  void _run() {
    final q = _byIsbn ? (widget.target.isbn ?? '') : _query.text.trim();
    if (q.isEmpty || _active.isEmpty) return setState(() => _hits = null);
    final future = searchAll(context.repo, widget.target, q, _active);
    setState(() {
      _open = null;
      _hits = future;
    });
    future.then((h) {
      if (mounted) setState(() => _loaded = h);
    }, onError: (_) {});
  }

  void _openHit(int i) {
    final current = widget.current;
    final hit = _loaded[i].result;
    if (current == null) return widget.onApply(hit, matchFields.toSet());
    setState(() {
      _open = i;
      _take = current.preset(hit, onlyEmpty: _onlyEmpty);
    });
  }

  @override
  Widget build(BuildContext context) => _open == null
      ? _list(context)
      : _compare(context, _open!, widget.current!);

  Widget _list(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final hasIsbn = (widget.target.isbn ?? '').isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _query,
                enabled: !_byIsbn,
                onSubmitted: (_) => _run(),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            if (hasIsbn) ...[
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(l.matchByTitle),
                selected: !_byIsbn,
                onSelected: (_) {
                  setState(() => _byIsbn = false);
                  _run();
                },
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('ISBN'),
                selected: _byIsbn,
                onSelected: (_) {
                  setState(() => _byIsbn = true);
                  _run();
                },
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, ok) in _providers)
              ok
                  ? ChoiceChip(
                      avatar: _Dot(id),
                      label: Text(
                        _loaded.isEmpty
                            ? providerName(id)
                            : '${providerName(id)} · ${_loaded.where((h) => h.sources.contains(id)).length}',
                      ),
                      selected: !_off.contains(id),
                      onSelected: (on) {
                        setState(() => on ? _off.remove(id) : _off.add(id));
                        _run();
                      },
                    )
                  : Chip(
                      avatar: Icon(
                        Icons.lock_outline,
                        size: 16,
                        color: skin.muted,
                      ),
                      label: Text(
                        l.matchSourceNoKey(providerName(id)),
                        style: TextStyle(color: skin.muted),
                      ),
                    ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _hits == null
              ? EmptyView(l.matchNoSources)
              : FutureBuilder<List<MatchHit>>(
                  future: _hits,
                  builder: (context, snap) {
                    if (snap.hasError) return ErrorView(snap.error!);
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final hits = snap.data!;
                    if (hits.isEmpty) return EmptyView(l.noResults);
                    final merged =
                        hits.fold(0, (n, h) => n + h.editions) - hits.length;
                    return ListView(
                      children: [
                        if (hits.first.score >= 50)
                          _BestCard(
                            hit: hits.first,
                            current: widget.current,
                            onOpen: () => _openHit(0),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            l.matchSummary(hits.length, _active.length, merged),
                            style: TextStyle(color: skin.muted, fontSize: 12),
                          ),
                        ),
                        for (final (i, h) in hits.indexed)
                          if (i > 0 || h.score < 50)
                            _HitRow(hit: h, onTap: () => _openHit(i)),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _compare(BuildContext context, int index, MatchCurrent current) {
    final l = context.l;
    final skin = context.skin;
    final hit = _loaded[index];
    final r = hit.result;
    void preset(bool onlyEmpty) => setState(() {
      _onlyEmpty = onlyEmpty;
      _take = current.preset(r, onlyEmpty: onlyEmpty);
    });
    void go(int i) => setState(() {
      _open = i;
      _take = current.preset(_loaded[i].result, onlyEmpty: _onlyEmpty);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: l.back,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() => _open = null),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final s in hit.sources) _SourceBadge(s),
                  _Score(hit.score),
                ],
              ),
            ),
            IconButton(
              tooltip: l.previous,
              onPressed: index > 0 ? () => go(index - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              l.matchHitOf(index + 1, _loaded.length),
              style: TextStyle(color: skin.muted, fontSize: 13),
            ),
            IconButton(
              tooltip: l.next,
              onPressed: index < _loaded.length - 1
                  ? () => go(index + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              if (r.coverUrl != null)
                _CoverCompare(
                  current: current,
                  title: widget.target.title,
                  url: r.coverUrl!,
                  take: _take.contains('cover'),
                  locked: current.locked.contains('cover'),
                  onTake: (on) => setState(
                    () => on ? _take.add('cover') : _take.remove('cover'),
                  ),
                ),
              for (final f in matchFields)
                if (f != 'cover' && hitValue(r, f) != null)
                  _FieldRow(
                    label: matchFieldLabel(l, f),
                    now: current.values[f] ?? '',
                    offered: hitValue(r, f)!,
                    same: current.same(f, hitValue(r, f)),
                    locked: current.locked.contains(f),
                    take: _take.contains(f),
                    onTake: (on) =>
                        setState(() => on ? _take.add(f) : _take.remove(f)),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.end,
          children: [
            ChoiceChip(
              label: Text(l.applyMissing),
              selected: _onlyEmpty,
              onSelected: (_) => preset(true),
            ),
            ChoiceChip(
              label: Text(l.applyAll),
              selected: !_onlyEmpty,
              onSelected: (_) => preset(false),
            ),
            if (widget.onClose != null)
              TextButton(onPressed: widget.onClose, child: Text(l.cancel)),
            FilledButton(
              onPressed: _take.isEmpty ? null : () => widget.onApply(r, _take),
              child: Text(l.matchApplyFields(_take.length)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Farbpunkt je Quelle, damit man sie in Listen schnell auseinanderhält
Color sourceColor(String id) => switch (id) {
  'open_library' => const Color(0xFF7C9A6E),
  'google' => const Color(0xFF6E8BB0),
  'hardcover' => const Color(0xFFB07AA8),
  _ => const Color(0xFFC0634B),
};

class _Dot extends StatelessWidget {
  const _Dot(this.id);
  final String id;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: sourceColor(id), shape: BoxShape.circle),
  );
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final c = sourceColor(id);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(id),
          const SizedBox(width: 5),
          Text(
            providerName(id),
            style: TextStyle(
              color: c,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score(this.score);
  final int score;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final c = score >= 80
        ? const Color(0xFF7C9A6E)
        : score >= 50
        ? skin.accent
        : skin.muted;
    return Semantics(
      label: context.l.matchScore(score),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 44,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: score / 100,
                minHeight: 5,
                color: c,
                backgroundColor: skin.line,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$score %',
            style: TextStyle(
              color: c,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HitCover extends StatelessWidget {
  const _HitCover(this.url, {this.width = 40});
  final String? url;
  final double width;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final empty = Icon(Icons.image_not_supported_outlined, color: skin.muted);
    return SizedBox(
      width: width,
      height: width * 1.5,
      child: url == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: skin.line),
                borderRadius: BorderRadius.circular(4),
              ),
              child: empty,
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.network(
                url!,
                fit: BoxFit.cover,
                // Im Browser als <img>: fremde Bildserver erlauben oft kein CORS
                webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                errorBuilder: (_, _, _) => empty,
              ),
            ),
    );
  }
}

String _meta(MetadataResult r) => [
  r.authors.join(', '),
  ?r.published,
  ?r.isbn,
].where((s) => s.isNotEmpty).join(' · ');

class _BestCard extends StatelessWidget {
  const _BestCard({
    required this.hit,
    required this.current,
    required this.onOpen,
  });
  final MatchHit hit;
  final MatchCurrent? current;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final r = hit.result;
    final fills = current?.preset(r, onlyEmpty: true).length;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: skin.accent),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HitCover(r.coverUrl, width: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.matchBest.toUpperCase(),
                      style: TextStyle(
                        color: skin.accent,
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _meta(r),
                      style: TextStyle(color: skin.muted, fontSize: 13),
                    ),
                    if (fills != null && fills > 0)
                      Text(
                        l.matchFillsEmpty(fills),
                        style: TextStyle(color: skin.body, fontSize: 13),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in hit.sources) _SourceBadge(s),
                        _Score(hit.score),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onOpen,
                child: Text(current == null ? l.apply : l.matchCompare),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HitRow extends StatelessWidget {
  const _HitRow({required this.hit, required this.onTap});
  final MatchHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final r = hit.result;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            _HitCover(r.coverUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _meta(r),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: skin.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final s in hit.sources) _SourceBadge(s),
                      if (hit.editions > 1)
                        Text(
                          context.l.matchEditions(hit.editions),
                          style: TextStyle(color: skin.muted, fontSize: 12),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _Score(hit.score),
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.now,
    required this.offered,
    required this.same,
    required this.locked,
    required this.take,
    required this.onTake,
  });

  final String label;
  final String now;
  final String offered;
  final bool same;
  final bool locked;
  final bool take;
  final ValueChanged<bool> onTake;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final ok = const Color(0xFF7C9A6E);
    final lead = same
        ? Icon(Icons.check, size: 18, color: ok)
        : locked
        ? Icon(Icons.lock, size: 18, color: skin.accent)
        : Checkbox(
            value: take,
            visualDensity: VisualDensity.compact,
            onChanged: (v) => onTake(v ?? false),
          );
    final nowText = now.trim().isEmpty
        ? Text(
            l.fieldMissing,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        : Text(now, maxLines: 3, overflow: TextOverflow.ellipsis);
    final offeredText = same
        ? Text(l.matchSame, style: TextStyle(color: skin.muted))
        : locked
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: offered,
                  style: TextStyle(
                    color: skin.muted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                TextSpan(
                  text: '  ${l.matchLocked}',
                  style: TextStyle(color: skin.accent, fontSize: 12),
                ),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          )
        : Text(
            offered,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: take ? ok : skin.text),
          );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: take ? ok.withValues(alpha: 0.06) : null,
        border: Border(bottom: BorderSide(color: skin.line)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final labelText = Text(
            label,
            style: TextStyle(color: skin.muted, fontSize: 13),
          );
          // Schmal: alter und neuer Wert untereinander
          if (box.maxWidth < 520) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 36, child: lead),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      labelText,
                      nowText,
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.arrow_forward,
                            size: 14,
                            color: skin.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(child: offeredText),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 36, child: lead),
              SizedBox(width: 110, child: labelText),
              Expanded(child: nowText),
              const SizedBox(width: 14),
              Expanded(child: offeredText),
            ],
          );
        },
      ),
    );
  }
}

class _CoverCompare extends StatelessWidget {
  const _CoverCompare({
    required this.current,
    required this.title,
    required this.url,
    required this.take,
    required this.locked,
    required this.onTake,
  });

  final MatchCurrent current;
  final String title;
  final String url;
  final bool take;
  final bool locked;
  final ValueChanged<bool> onTake;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Column(
            children: [
              BookCover(
                bookId: current.bookId,
                title: title,
                author: '',
                hasCover: current.hasCover,
                width: 72,
              ),
              const SizedBox(height: 4),
              Text(
                l.matchNow,
                style: TextStyle(color: skin.muted, fontSize: 12),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 50),
            child: Icon(Icons.arrow_forward, color: skin.muted),
          ),
          Column(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: take ? skin.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: _HitCover(url, width: 72),
                ),
              ),
              Row(
                children: [
                  locked
                      ? Icon(Icons.lock, size: 16, color: skin.accent)
                      : Checkbox(
                          value: take,
                          visualDensity: VisualDensity.compact,
                          onChanged: (v) => onTake(v ?? false),
                        ),
                  Text(
                    locked ? l.matchLocked : l.matchNewCover,
                    style: TextStyle(color: skin.muted, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog um [MatchPanel]; auf dem Handy bildschirmfüllend.
Future<T?> showMatchDialog<T>(
  BuildContext context, {
  required MatchTarget target,
  MatchCurrent? current,
  required T Function(MetadataResult hit, Set<String> fields) result,
}) {
  final narrow = MediaQuery.sizeOf(context).width < 700;
  return showDialog<T>(
    context: context,
    builder: (dialog) {
      final l = dialog.l;
      final panel = MatchPanel(
        target: target,
        current: current,
        onClose: () => Navigator.pop(dialog),
        onApply: (hit, fields) => Navigator.pop(dialog, result(hit, fields)),
      );
      final title = Row(
        children: [
          Expanded(
            child: Text(
              l.matchTitle,
              style: Theme.of(dialog).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: l.cancel,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(dialog),
          ),
        ],
      );
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          children: [
            title,
            const SizedBox(height: 8),
            Expanded(child: panel),
          ],
        ),
      );
      return narrow
          ? Dialog.fullscreen(child: SafeArea(child: body))
          : Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 980,
                  maxHeight: 820,
                ),
                child: body,
              ),
            );
    },
  );
}

/// Werte aus dem Formular in der Form, die der Abgleich vergleicht
MatchCurrent matchCurrentOf(BookDetail b, {Set<String>? locked}) =>
    MatchCurrent(
      bookId: b.id,
      hasCover: b.hasCover,
      locked: locked ?? b.lockedFields,
      values: {
        'title': b.title,
        'authors': b.authors.join(', '),
        'published': b.published ?? '',
        'isbn': b.isbn ?? '',
        'language': b.language ?? '',
        'description': b.description ?? '',
      },
    );

/// Übernommene Felder als Änderung für den Server
BookEdit editFromHit(MetadataResult r, Set<String> fields) => BookEdit(
  title: fields.contains('title') ? r.title : null,
  authors: fields.contains('authors') && r.authors.isNotEmpty
      ? r.authors
      : null,
  published: fields.contains('published') ? r.published : null,
  isbn: fields.contains('isbn') ? r.isbn : null,
  language: fields.contains('language') ? r.language : null,
  description: fields.contains('description') ? r.description : null,
  coverUrl: fields.contains('cover') ? r.coverUrl : null,
);
