import 'package:flutter/material.dart' hide Page;

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';

/// Filter der Bücherliste: Status, Genres (alle oder eins), Sprache, Jahr, Bewertung.
/// Gibt den neuen Filter zurück oder `null` bei Abbruch.
Future<BookFilter?> showFilterSheet(BuildContext context, BookFilter current) =>
    showModalBottomSheet<BookFilter>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(initial: current),
    );

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final BookFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late ReadStatus? _status = widget.initial.status;
  late List<(int, String)> _tags = [...widget.initial.tags];
  late bool _tagsAny = widget.initial.tagsAny;
  late String? _language = widget.initial.language;
  late int? _ratingMin = widget.initial.ratingMin;
  late final _from = TextEditingController(
    text: widget.initial.yearFrom?.toString() ?? '',
  );
  late final _to = TextEditingController(
    text: widget.initial.yearTo?.toString() ?? '',
  );
  late final Future<List<(String, int)>> _languages = context.repo
      .languages()
      .catchError((_) => <(String, int)>[]);

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  BookFilter get _result => BookFilter(
    status: _status,
    tags: _tags,
    tagsAny: _tagsAny,
    language: _language,
    yearFrom: int.tryParse(_from.text.trim()),
    yearTo: int.tryParse(_to.text.trim()),
    ratingMin: _ratingMin,
  );

  Future<void> _addTag() async {
    final picked = await showDialog<(int, String)>(
      context: context,
      builder: (_) => const _TagPicker(),
    );
    if (picked != null && !_tags.any((t) => t.$1 == picked.$1))
      setState(() => _tags = [..._tags, picked]);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        t,
        style: TextStyle(fontWeight: FontWeight.w600, color: skin.body),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.filters, style: Theme.of(context).textTheme.titleLarge),
              label(l.status),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (s, t) in [
                    (null, l.filterAll),
                    (ReadStatus.unread, l.statusUnread),
                    (ReadStatus.reading, l.statusReading),
                    (ReadStatus.read, l.statusRead),
                  ])
                    ChoiceChip(
                      label: Text(t),
                      selected: _status == s,
                      onSelected: (_) => setState(() => _status = s),
                    ),
                ],
              ),
              label(l.tags),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in _tags)
                    InputChip(
                      label: Text(t.$2),
                      onDeleted: () =>
                          setState(() => _tags = [..._tags]..remove(t)),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: Text(l.addTag),
                    onPressed: _addTag,
                  ),
                ],
              ),
              if (_tags.length > 1) ...[
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(l.tagsAll)),
                    ButtonSegment(value: true, label: Text(l.tagsAny)),
                  ],
                  selected: {_tagsAny},
                  onSelectionChanged: (s) => setState(() => _tagsAny = s.first),
                ),
              ],
              label(l.language),
              FutureBuilder<List<(String, int)>>(
                future: _languages,
                builder: (context, snap) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l.filterAll),
                      selected: _language == null,
                      onSelected: (_) => setState(() => _language = null),
                    ),
                    for (final (code, count)
                        in snap.data ?? const <(String, int)>[])
                      ChoiceChip(
                        label: Text('$code ($count)'),
                        selected: _language == code,
                        onSelected: (_) => setState(() => _language = code),
                      ),
                  ],
                ),
              ),
              label(l.publishedBetween),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _from,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: l.yearFrom),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _to,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: l.yearTo),
                    ),
                  ),
                ],
              ),
              label(l.ratingAtLeast),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l.filterAll),
                    selected: _ratingMin == null,
                    onSelected: (_) => setState(() => _ratingMin = null),
                  ),
                  for (var i = 1; i <= 5; i++)
                    ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$i'),
                          const SizedBox(width: 2),
                          Icon(Icons.star, size: 14, color: skin.accent),
                        ],
                      ),
                      selected: _ratingMin == i,
                      onSelected: (_) => setState(() => _ratingMin = i),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, const BookFilter()),
                    child: Text(l.resetFilters),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, _result),
                    child: Text(l.apply),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Genre suchen und auswählen
class _TagPicker extends StatefulWidget {
  const _TagPicker();

  @override
  State<_TagPicker> createState() => _TagPickerState();
}

class _TagPickerState extends State<_TagPicker> {
  late Future<Page<CatalogEntry>> _results = _search('');

  Future<Page<CatalogEntry>> _search(String q) =>
      context.repo.catalog(Catalog.tags, q: q);

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return AlertDialog(
      title: Text(l.addTag),
      content: SizedBox(
        width: 360,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.namesSearch,
              ),
              onChanged: (v) => setState(() => _results = _search(v.trim())),
            ),
            Expanded(
              child: FutureBuilder<Page<CatalogEntry>>(
                future: _results,
                builder: (context, snap) => ListView(
                  children: [
                    for (final e in snap.data?.items ?? const <CatalogEntry>[])
                      ListTile(
                        title: Text(e.name),
                        trailing: Text('${e.bookCount}'),
                        onTap: () => Navigator.pop(context, (e.id, e.name)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
      ],
    );
  }
}
