import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'match.dart';
import 'match_fields.dart';
import 'match_widgets.dart';

export 'match_fields.dart';

String providerName(String id) => switch (id) {
  'open_library' => 'Open Library',
  'google' => 'Google Books',
  'dnb' => 'Deutsche Nationalbibliothek',
  'audible' => 'Audible',
  'hardcover' => 'Hardcover',
  'comic_vine' => 'Comic Vine',
  _ => id,
};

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
  late final _off = {...widget.target.offByDefault};
  Future<MatchSearch>? _hits;
  List<MatchHit> _loaded = const [];
  Set<String> _failed = const {};

  /// Index des verglichenen Treffers; `null` = Liste
  int? _open;
  Set<String> _take = {};

  /// Genres, die man im Vergleich per × herausgenommen hat
  final _dropTags = <String>{};

  /// Treffer ohne die herausgenommenen Genres
  MetadataResult _kept(MetadataResult r) => _dropTags.isEmpty
      ? r
      : r.copyWith(
          tags: [
            for (final t in r.tags)
              if (!_dropTags.contains(t)) t,
          ],
        );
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
    future.then((r) {
      if (mounted) {
        setState(() {
          _loaded = r.hits;
          _failed = r.failed;
        });
      }
    }, onError: (_) {});
  }

  /// Lädt nach, was die Quelle erst auf Nachfrage liefert (Comic Vine: Mitwirkende und
  /// Handlungsbögen eines Hefts). Klappt das nicht, bleibt der Treffer, wie er ist.
  Future<MetadataResult> _detailed(int i) async {
    final hit = _loaded[i];
    final full = await detailedHit(context.repo, hit);
    // Nichts Neues? Oder inzwischen neu gesucht? Dann gehört die Antwort zu keinem
    // Treffer mehr
    if (identical(full, hit) ||
        !mounted ||
        i >= _loaded.length ||
        !identical(_loaded[i], hit)) {
      return hit.result;
    }
    setState(() => _loaded = [..._loaded]..[i] = full);
    return full.result;
  }

  Future<void> _openHit(int i) async {
    final current = widget.current;
    if (current == null) {
      final hit = await _detailed(i);
      if (mounted) widget.onApply(hit, matchFields.toSet());
      return;
    }
    final known = _loaded[i].result;
    Set<String> preset(MetadataResult r) =>
        current.preset(r, onlyEmpty: _onlyEmpty);
    setState(() {
      _open = i;
      _dropTags.clear();
      _take = preset(known);
    });
    final full = await _detailed(i);
    if (!mounted || _open != i || identical(full, known)) return;
    // Was erst jetzt bekannt ist, kommt zur Vorauswahl dazu; schon Gewähltes bleibt
    setState(
      () => _take = {..._take, ...preset(full).difference(preset(known))},
    );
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
                      avatar: SourceDot(id),
                      label: Text(
                        _failed.contains(id)
                            ? l.matchSourceFailed(providerName(id))
                            : _loaded.isEmpty || _off.contains(id)
                            ? providerName(id)
                            : '${providerName(id)} · ${_loaded.where((h) => h.sources.contains(id)).length}',
                        style: _failed.contains(id)
                            ? TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              )
                            : null,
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
              : FutureBuilder<MatchSearch>(
                  future: _hits,
                  builder: (context, snap) {
                    if (snap.hasError) return ErrorView(snap.error!);
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final hits = snap.data!.hits;
                    if (hits.isEmpty) return EmptyView(l.noResults);
                    final merged =
                        hits.fold(0, (n, h) => n + h.editions) - hits.length;
                    return ListView(
                      children: [
                        if (hits.first.score >= 50)
                          _BestCard(
                            square: widget.target.audiobook,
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
                            _HitRow(
                              hit: h,
                              square: widget.target.audiobook,
                              onTap: () => _openHit(i),
                            ),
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
                  for (final s in hit.sources) SourceBadge(s),
                  ScoreBar(hit.score),
                ],
              ),
            ),
            IconButton(
              tooltip: l.previous,
              onPressed: index > 0 ? () => _openHit(index - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              l.matchHitOf(index + 1, _loaded.length),
              style: TextStyle(color: skin.muted, fontSize: 13),
            ),
            IconButton(
              tooltip: l.next,
              onPressed: index < _loaded.length - 1
                  ? () => _openHit(index + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              if (r.coverUrl != null)
                CoverCompare(
                  current: current,
                  title: widget.target.title,
                  covers: r.covers,
                  square: widget.target.audiobook,
                  take: _take.contains('cover'),
                  locked: current.isLocked('cover'),
                  onTake: (on) => setState(
                    () => on ? _take.add('cover') : _take.remove('cover'),
                  ),
                ),
              for (final f in matchFields)
                if (f != 'cover' && hitValue(r, f) != null && current.offers(f))
                  MatchFieldRow(
                    label: matchFieldLabel(l, f),
                    now: matchDisplay(l, f, current.values[f] ?? ''),
                    offered: matchDisplay(l, f, hitValue(r, f)!),
                    same: current.same(f, hitValue(r, f)),
                    locked: current.isLocked(f),
                    take: _take.contains(f),
                    onTake: (on) =>
                        setState(() => on ? _take.add(f) : _take.remove(f)),
                    offeredChild: f == 'tags'
                        ? TagChips(
                            current: CurrentTags.of(current.values['tags']),
                            offered: r.tags,
                            dropped: _dropTags,
                            onToggle: (t) => setState(
                              () => _dropTags.remove(t) || _dropTags.add(t),
                            ),
                          )
                        : null,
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
              onPressed: _take.isEmpty
                  ? null
                  : () => widget.onApply(_kept(r), _take),
              child: Text(l.matchApplyFields(_take.length)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Autor, Verlag, Jahr, ISBN; bei Comic Vine die Heftzahl der Reihe
String _meta(BuildContext context, MetadataResult r) => [
  r.authors.join(', '),
  ?r.publisher,
  if (r.published case final p?) displayDate(context.l, p),
  ?r.isbn,
  if (r.issueCount case final n?) context.l.matchIssues(n),
].where((s) => s.isNotEmpty).join(' · ');

/// „Clever & Smart Taschenbuch · Band 2“
String? _series(BuildContext context, MetadataResult r) => switch (r.series) {
  null => null,
  SeriesRef(:final name, number: null) => name,
  SeriesRef(:final name, :final number?) => context.l.matchSeries(
    name,
    formatNumber(number),
  ),
};

class _BestCard extends StatelessWidget {
  const _BestCard({
    required this.square,
    required this.hit,
    required this.current,
    required this.onOpen,
  });

  /// Hörbuch oder Hörspiel
  final bool square;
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
              HitCover(r.coverUrl, width: 60, square: square),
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
                    if (_series(context, r) case final series?)
                      Text(
                        series,
                        style: TextStyle(color: skin.accent, fontSize: 13),
                      ),
                    Text(
                      _meta(context, r),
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
                        for (final s in hit.sources) SourceBadge(s),
                        ScoreBar(hit.score),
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
  const _HitRow({required this.hit, required this.square, required this.onTap});
  final MatchHit hit;

  /// Hörbuch oder Hörspiel
  final bool square;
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
            HitCover(r.coverUrl, square: square),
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
                  if (_series(context, r) case final series?)
                    Text(
                      series,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: skin.accent, fontSize: 12.5),
                    ),
                  Text(
                    _meta(context, r),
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
                      for (final s in hit.sources) SourceBadge(s),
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
            ScoreBar(hit.score),
          ],
        ),
      ),
    );
  }
}

class MatchFieldRow extends StatelessWidget {
  const MatchFieldRow({
    super.key,
    required this.label,
    required this.now,
    required this.offered,
    required this.same,
    required this.locked,
    required this.take,
    required this.onTake,
    this.offeredChild,
  });

  /// Statt des Textes, z. B. Genres als einzeln abwählbare Chips
  final Widget? offeredChild;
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
    final offeredText = offeredChild != null && !same && !locked
        ? offeredChild!
        : same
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
    // Häkchen (40 hoch, gut zu treffen) und erste Textzeile stehen auf einer Höhe
    const lineTop = EdgeInsets.symmetric(vertical: 10);
    final leadBox = SizedBox(width: 36, height: 40, child: Center(child: lead));
    // Genres sind Chips, je nach Gerät 26 bis 40 hoch
    final chips = identical(offeredText, offeredChild);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 2),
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
                leadBox,
                Expanded(
                  child: Padding(
                    padding: lineTop,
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
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leadBox,
              // Breit genug für „Handlungsbogen“ und „Cover-Zeichner“
              SizedBox(
                width: 126,
                child: Padding(padding: lineTop, child: labelText),
              ),
              Expanded(
                child: Padding(padding: lineTop, child: nowText),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: chips
                    ? ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: offeredText,
                        ),
                      )
                    : Padding(padding: lineTop, child: offeredText),
              ),
            ],
          );
        },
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
