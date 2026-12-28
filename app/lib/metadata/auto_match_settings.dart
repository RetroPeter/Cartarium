import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'match_panel.dart' show matchFieldLabel, providerName;

/// Quellen, die der Server kennt, in der Reihenfolge der Voreinstellung
const _allProviders = [
  'dnb',
  'hardcover',
  'google',
  'open_library',
  'comic_vine',
  'audible',
];

/// Felder, die der Abgleich füllen darf (Autoren nie), passend zur Art der Bibliothek.
/// Ohne festgelegte Art (Bibliothek von vor 1.6.3) stehen alle zur Wahl.
List<String> _fieldsFor(BookKind? kind) => [
  'title',
  'subtitle',
  'cover',
  'description',
  'tags',
  'publisher',
  'edition',
  'series',
  if (kind == null || kind == BookKind.comic) 'arcs',
  'credits',
  'published',
  'isbn',
  'language',
  if (kind == null || kind.isAudio) ...['abridgement', 'duration'],
  if (kind == null || !kind.isAudio) 'page_count',
];

/// Einstellung des automatischen Abgleichs für eine Bibliothek (nur Admins)
class AutoMatchSettingsPage extends StatefulWidget {
  const AutoMatchSettingsPage({super.key, required this.library});

  final Library library;

  @override
  State<AutoMatchSettingsPage> createState() => _AutoMatchSettingsPageState();
}

class _AutoMatchSettingsPageState extends State<AutoMatchSettingsPage> {
  AutoMatchConfig? _config;
  int _queued = 0, _unmatched = 0;
  Object? _error;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (config, queued, unmatched) = await context.repo.autoMatchSetting(
        widget.library.id,
      );
      if (!mounted) return;
      setState(() {
        _config = config;
        _queued = queued;
        _unmatched = unmatched;
        _error = null;
        _dirty = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _change(void Function(AutoMatchConfig c) edit) => setState(() {
    edit(_config!);
    _dirty = true;
  });

  Future<void> _save() async {
    final l = context.l;
    if (await run(
      context,
      () => context.repo.saveAutoMatch(widget.library.id, _config!),
      success: l.saved,
    )) {
      await _load();
    }
  }

  Future<void> _runNow() async {
    final l = context.l;
    final repo = context.repo;
    if (_dirty) await _save();
    if (!mounted) return;
    var queued = 0;
    if (await run(context, () async {
          queued = await repo.runAutoMatch(widget.library.id);
        }) &&
        mounted) {
      showMessage(context, l.autoMatchQueued(queued));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final config = _config;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.library.name} · ${l.autoMatch}')),
      body: _error != null
          ? ErrorView(_error!, onRetry: _load)
          : config == null
          ? const Center(child: CircularProgressIndicator())
          : _form(context, l, config),
      bottomNavigationBar: _dirty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: _load, child: Text(l.discard)),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _save, child: Text(l.save)),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _form(BuildContext context, L l, AutoMatchConfig c) {
    final skin = context.skin;
    final hint = TextStyle(color: skin.muted, fontSize: 13);
    final sections = <Widget>[
      _Card(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.enabled,
            onChanged: (v) => _change((c) => c.enabled = v),
            title: Text(l.autoMatchFor),
            subtitle: Text(l.autoMatchHint),
          ),
          const SizedBox(height: 12),
          SectionHeading(l.autoMatchWhen),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: c.onScan,
            onChanged: (v) => _change((c) => c.onScan = v!),
            title: Text(l.autoMatchOnScan),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: c.nightly,
            onChanged: (v) => _change((c) => c.nightly = v!),
            title: Text(l.autoMatchNightly),
            subtitle: c.nightly
                ? _Stepper(
                    label: l.autoMatchNightlyLimit,
                    value: c.nightlyLimit,
                    values: const [10, 25, 50, 100, 200],
                    onChanged: (v) => _change((c) => c.nightlyLimit = v),
                  )
                : null,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                onPressed: c.enabled ? _runNow : null,
                child: Text(l.autoMatchRunNow),
              ),
              Text(l.autoMatchStatus(_unmatched, _queued), style: hint),
            ],
          ),
          const SizedBox(height: 18),
          SectionHeading(l.autoMatchWhat),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(l.autoMatchOnlyEmpty)),
              ButtonSegment(value: true, label: Text(l.autoMatchOverwrite)),
            ],
            selected: {c.overwrite},
            onSelectionChanged: (s) => _change((c) => c.overwrite = s.first),
          ),
          const SizedBox(height: 8),
          Text(l.autoMatchNever, style: hint),
          const SizedBox(height: 6),
          Wrap(
            children: [
              for (final f in _fieldsFor(widget.library.kind))
                SizedBox(
                  width: 220,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: c.fields.contains(f),
                    onChanged: (v) => _change(
                      (c) => v! ? c.fields.add(f) : c.fields.remove(f),
                    ),
                    title: Text(matchFieldLabel(l, f)),
                  ),
                ),
            ],
          ),
          Text(l.autoMatchFile, style: hint),
        ],
      ),
      _Card(
        children: [
          SectionHeading(l.autoMatchSources),
          const SizedBox(height: 6),
          Text(l.autoMatchSourcesHint, style: hint),
          const SizedBox(height: 8),
          _Sources(
            chosen: c.providers,
            onChanged: (list) => _change((c) => c.providers = list),
          ),
        ],
      ),
      _Card(
        children: [
          SectionHeading(l.autoMatchSafe),
          const SizedBox(height: 6),
          Text(l.autoMatchSafeHint, style: hint),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.isbnSure,
            onChanged: (v) => _change((c) => c.isbnSure = v),
            title: Text(l.autoMatchIsbn),
            subtitle: Text(l.autoMatchIsbnHint),
          ),
          _SliderRow(
            title: l.autoMatchMinScore,
            hint: l.autoMatchMinScoreHint,
            value: c.minScore,
            min: 50,
            max: 100,
            label: '${c.minScore} %',
            onChanged: (v) => _change((c) => c.minScore = v),
          ),
          _SliderRow(
            title: l.autoMatchLead,
            hint: l.autoMatchLeadHint,
            value: c.minLead,
            min: 0,
            max: 50,
            label: l.autoMatchLeadValue(c.minLead),
            onChanged: (v) => _change((c) => c.minLead = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.numberBonus,
            onChanged: (v) => _change((c) => c.numberBonus = v),
            title: Text(l.autoMatchBonus),
            subtitle: Text(l.autoMatchBonusHint),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: c.comicIssue,
            onChanged: (v) => _change((c) => c.comicIssue = v),
            title: Text(l.autoMatchComic),
          ),
          const SizedBox(height: 8),
          const ScoreInfo(),
        ],
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 1000;
        final padding = EdgeInsets.all(wide ? 28 : 16);
        if (!wide) {
          return ListView(padding: padding, children: sections);
        }
        return SingleChildScrollView(
          padding: padding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: sections[0]),
              const SizedBox(width: 24),
              Expanded(child: Column(children: sections.sublist(1))),
            ],
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 20),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.title,
    required this.hint,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
  });

  final String title, hint, label;
  final int value, min, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title)),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          Text(hint, style: TextStyle(color: skin.muted, fontSize: 13)),
          Slider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: (max - min) ~/ 5,
            label: label,
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final int value;
  final List<int> values;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(label),
      const SizedBox(width: 10),
      DropdownButton<int>(
        value: values.contains(value) ? value : null,
        hint: Text('$value'),
        items: [
          for (final v in values) DropdownMenuItem(value: v, child: Text('$v')),
        ],
        onChanged: (v) => onChanged(v!),
      ),
    ],
  );
}

/// Gewählte Quellen oben in ihrer Reihenfolge (ziehbar), die übrigen darunter
class _Sources extends StatelessWidget {
  const _Sources({required this.chosen, required this.onChanged});

  final List<String> chosen;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final rest = [
      for (final p in _allProviders)
        if (!chosen.contains(p)) p,
    ];
    return Column(
      children: [
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: (from, to) {
            final list = [...chosen];
            final item = list.removeAt(from);
            list.insert(to > from ? to - 1 : to, item);
            onChanged(list);
          },
          children: [
            for (final (i, p) in chosen.indexed)
              ListTile(
                key: ValueKey(p),
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  value: true,
                  onChanged: (_) => onChanged([...chosen]..remove(p)),
                ),
                title: Text('${i + 1}. ${providerName(p)}'),
                trailing: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle),
                ),
              ),
          ],
        ),
        for (final p in rest)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Checkbox(
              value: false,
              onChanged: (_) => onChanged([...chosen, p]),
            ),
            title: Text(providerName(p)),
          ),
      ],
    );
  }
}

/// Eingeklapptes Info-Feld: wie „passt zu“ gezählt wird
class ScoreInfo extends StatelessWidget {
  const ScoreInfo({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    Widget row(String what, String points, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(what)),
          Text(
            points,
            style: TextStyle(
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final note = TextStyle(color: skin.muted, fontSize: 13, height: 1.45);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: skin.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(Icons.info_outline, color: skin.accent),
          title: Text(
            l.scoreInfo,
            style: TextStyle(color: skin.accent, fontWeight: FontWeight.w600),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.scoreInfoIntro, style: note),
            const SizedBox(height: 6),
            row(l.scoreTitleSame, '60'),
            row(l.scoreTitleStart, '48'),
            row(l.scoreTitlePart, l.scoreTitlePartValue),
            row(l.scoreAuthor, '+ 30'),
            row(l.scoreComic, '+ 30'),
            row(l.scoreYear, '+ 10'),
            row(l.scoreBand, '+ 5'),
            row(l.scoreIsbn, l.scoreIsbnValue, strong: true),
            const SizedBox(height: 8),
            Text(l.scoreNumberNote, style: note),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: skin.line.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(l.scoreExample, style: const TextStyle(height: 1.45)),
            ),
            const SizedBox(height: 8),
            Text(l.scoreLeadNote, style: note),
          ],
        ),
      ),
    );
  }
}
