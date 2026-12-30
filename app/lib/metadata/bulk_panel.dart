import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'bulk.dart';
import 'name_suggest.dart';
import 'match_fields.dart' show lockableOf;
import 'match_panel.dart' show matchFieldLabel;
import 'bulk_match.dart';

List<String> splitList(String text) =>
    text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Wie im Abgleich; bei Sammeländerungen geht es um alle Reihen, nicht nur die Hauptreihe
String changeLabel(L l, String field) =>
    field == 'series' ? l.series : matchFieldLabel(l, field);

/// Vorschau vor dem Speichern; bei „Ändern“ werden die Bücher nacheinander gespeichert.
/// `true`, wenn gespeichert wurde.
Future<bool> previewAndApply(
  BuildContext context,
  List<Planned> plan, {
  required int total,
}) async {
  final l = context.l;
  // Leer als Strich, das Datum in der Sprache der App
  String shown(String field, String value) => value.isEmpty
      ? '—'
      : field == 'published'
      ? displayDate(l, value)
      : value;
  if (plan.isEmpty) {
    showMessage(context, l.previewNothing);
    return false;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) {
      final skin = dialog.skin;
      final ok = const Color(0xFF7C9A6E);
      final error = Theme.of(dialog).colorScheme.error;
      return AlertDialog(
        title: Text(l.previewTitle),
        content: SizedBox(
          width: 560,
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.previewSummary(plan.length, total - plan.length),
                style: TextStyle(color: skin.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (final p in plan)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: skin.line)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.book.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            for (final c in p.changes)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 90,
                                      child: Text(
                                        changeLabel(l, c.field),
                                        style: TextStyle(
                                          color: skin.muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: shown(c.field, c.before),
                                              style: TextStyle(
                                                color: error,
                                                decoration: c.before.isEmpty
                                                    ? null
                                                    : TextDecoration
                                                          .lineThrough,
                                              ),
                                            ),
                                            WidgetSpan(
                                              alignment:
                                                  PlaceholderAlignment.middle,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                    ),
                                                child: Icon(
                                                  Icons.arrow_forward,
                                                  size: 14,
                                                  color: skin.muted,
                                                ),
                                              ),
                                            ),
                                            TextSpan(
                                              text: shown(c.field, c.after),
                                              style: TextStyle(color: ok),
                                            ),
                                          ],
                                        ),
                                        style: const TextStyle(fontSize: 13.5),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.back),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.previewApply(plan.length)),
          ),
        ],
      );
    },
  );
  if (ok != true || !context.mounted) return false;
  return applyPlan(context, plan);
}

/// Speichert Buch für Buch mit Fortschritt; bricht beim ersten Fehler ab.
Future<bool> applyPlan(BuildContext context, List<Planned> plan) async {
  final repo = context.repo;
  final l = context.l;
  final done = ValueNotifier(0);
  // Der Fortschritt liegt über allem; nur ihn schließen, nicht die Seite darunter
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: ValueListenableBuilder<int>(
        valueListenable: done,
        builder: (_, n, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: n / plan.length),
            const SizedBox(height: 12),
            Text(l.saving(n, plan.length)),
          ],
        ),
      ),
    ),
  );
  Object? error;
  for (final p in plan) {
    try {
      await repo.editBook(p.book.id, p.edit);
    } catch (e) {
      error = e;
      break;
    }
    done.value++;
  }
  navigator.pop();
  if (context.mounted) {
    showMessage(
      context,
      error == null ? l.savedBooks(done.value) : errorText(context, error),
    );
  }
  return done.value > 0;
}

/// Sammelbearbeitung für die angehakten Bücher: Felder, Suchen und ersetzen, Abgleich.
class BulkPanel extends StatelessWidget {
  const BulkPanel({
    super.key,
    required this.books,
    required this.onSaved,
    this.onClose,
  });

  final List<BookDetail> books;
  final VoidCallback onSaved;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onClose != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.bulkTitle(books.length),
                      style: const TextStyle(
                        fontFamily: 'EB Garamond',
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.close,
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Text(l.bulkHint, style: TextStyle(color: skin.muted, fontSize: 13)),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: l.bulkFields),
                Tab(text: l.replaceTab),
                Tab(text: l.matchTab),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  _FieldsTab(books: books, onSaved: onSaved),
                  _ReplaceTab(books: books, onSaved: onSaved),
                  BulkMatch(books: books, onSaved: onSaved),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ein Feld mit Häkchen „ändern“. Unterscheiden sich die Bücher, steht dort „Gemischt“.
class _CheckedField extends StatelessWidget {
  const _CheckedField({
    required this.label,
    required this.on,
    required this.onChanged,
    required this.controller,
    required this.mixed,
    this.suggest,
    this.list = false,
    this.hint,
  });

  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;
  final TextEditingController controller;
  final bool mixed;
  final String? hint;

  /// Vorhandene Namen zum Getippten; bei [list] für den Eintrag nach dem letzten Komma
  final NameSource? suggest;
  final bool list;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    Widget input(FocusNode? focus) => TextField(
      controller: controller,
      focusNode: focus,
      onChanged: (_) => onChanged(true),
      decoration: InputDecoration(
        labelText: label,
        helperText: mixed && controller.text.isEmpty ? l.bulkMixed : hint,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Checkbox(
              value: on,
              semanticLabel: l.bulkChange(label),
              onChanged: (v) => onChanged(v ?? false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: switch (suggest) {
              final source? => NameSuggest(
                controller: controller,
                source: source,
                list: list,
                field: input,
              ),
              null => input(null),
            },
          ),
        ],
      ),
    );
  }
}

class _FieldsTab extends StatefulWidget {
  const _FieldsTab({required this.books, required this.onSaved});
  final List<BookDetail> books;
  final VoidCallback onSaved;

  @override
  State<_FieldsTab> createState() => _FieldsTabState();
}

class _FieldsTabState extends State<_FieldsTab> {
  late final _commonAuthors = common(widget.books, (b) => b.authors.join(', '));
  late final _commonNarrators = common(
    widget.books,
    (b) => b.narrators.join(', '),
  );
  late final _commonSeries = common(
    widget.books,
    (b) => b.series.firstOrNull?.name ?? '',
  );
  late final _commonLanguage = common(widget.books, (b) => b.language ?? '');
  late final _commonPublished = common(widget.books, (b) => b.published ?? '');

  late final _authors = TextEditingController(text: _commonAuthors);
  late final _narrators = TextEditingController(text: _commonNarrators);
  late final _series = TextEditingController(text: _commonSeries);
  late final _language = TextEditingController(text: _commonLanguage);
  late final _published = TextEditingController(text: _commonPublished);
  final _start = TextEditingController(text: '1');
  final _tags = TextEditingController();
  final _replacement = TextEditingController();

  final _on = <String>{};
  NumberMode _numbers = NumberMode.keep;
  TagMode _tagMode = TagMode.add;

  late final bool _audio = widget.books.any((b) => b.kind.isAudio);

  var _shownOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Das Datum steht in der Sprache der App im Feld; die braucht den Kontext
    if (_shownOnce) return;
    _shownOnce = true;
    _published.text = editDate(context.l, _published.text);
  }

  @override
  void dispose() {
    for (final c in [
      _authors,
      _narrators,
      _series,
      _language,
      _published,
      _start,
      _tags,
      _replacement,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(String field, bool on) =>
      setState(() => on ? _on.add(field) : _on.remove(field));

  BulkFields get _fields => BulkFields(
    authors: _on.contains('authors') ? splitList(_authors.text) : null,
    narrators: _on.contains('narrators') ? splitList(_narrators.text) : null,
    series: _on.contains('series') ? _series.text.trim() : null,
    numbers: _on.contains('number') ? _numbers : NumberMode.keep,
    startAt: double.tryParse(_start.text.trim().replaceAll(',', '.')) ?? 1,
    tagMode: _on.contains('tags') ? _tagMode : null,
    tags: splitList(_tags.text),
    tagReplacement: _replacement.text,
    language: _on.contains('language') ? _language.text.trim() : null,
    published: _on.contains('published') ? storedDate(_published.text) : null,
  );

  Future<void> _preview() async {
    final saved = await previewAndApply(
      context,
      planBulk(widget.books, _fields),
      total: widget.books.length,
    );
    if (saved) widget.onSaved();
  }

  /// Alle Schlösser der gewählten Bücher schließen oder öffnen
  Future<void> _setLocks({required bool locked}) async {
    final l = context.l;
    final plan = planLocks(
      widget.books,
      (b) => locked ? lockableOf(b) : const {},
    );
    if (plan.isEmpty) return showMessage(context, l.locksAlreadySo);
    final question = locked
        ? l.lockAllConfirm(plan.length)
        : l.unlockAllConfirm(plan.length);
    final action = locked ? l.lockAll : l.unlockAll;
    if (!await confirm(context, question, action: action) || !mounted) return;
    if (await applyPlan(context, plan)) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final repo = context.repo;
    final skin = context.skin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 8),
            children: [
              _CheckedField(
                label: l.authors,
                on: _on.contains('authors'),
                onChanged: (v) => _set('authors', v),
                controller: _authors,
                mixed: _commonAuthors == null,
                hint: l.authorsHint,
                suggest: (q) => repo.catalogNames(Catalog.authors, q),
                list: true,
              ),
              if (_audio)
                _CheckedField(
                  label: l.narrators,
                  on: _on.contains('narrators'),
                  onChanged: (v) => _set('narrators', v),
                  controller: _narrators,
                  mixed: _commonNarrators == null,
                  hint: l.authorsHint,
                  suggest: (q) => repo.catalogNames(Catalog.authors, q),
                  list: true,
                ),
              _CheckedField(
                label: l.mainSeries,
                on: _on.contains('series'),
                onChanged: (v) => _set('series', v),
                controller: _series,
                mixed: _commonSeries == null,
                suggest: (q) => repo.catalogNames(Catalog.series, q),
              ),
              Row(
                children: [
                  Checkbox(
                    value: _on.contains('number'),
                    semanticLabel: l.bulkChange(l.seriesIndex),
                    onChanged: (v) => _set('number', v ?? false),
                  ),
                  const SizedBox(width: 6),
                  Text(l.seriesIndex, style: TextStyle(color: skin.muted)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 46, bottom: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      label: Text(l.numbersSequential),
                      selected: _numbers == NumberMode.sequential,
                      onSelected: (_) => setState(() {
                        _numbers = NumberMode.sequential;
                        _on.add('number');
                      }),
                    ),
                    if (_numbers == NumberMode.sequential)
                      SizedBox(
                        width: 70,
                        child: TextField(
                          controller: _start,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: l.numbersFrom,
                            isDense: true,
                          ),
                        ),
                      ),
                    ChoiceChip(
                      label: Text(l.numbersClear),
                      selected: _numbers == NumberMode.clear,
                      onSelected: (_) => setState(() {
                        _numbers = NumberMode.clear;
                        _on.add('number');
                      }),
                    ),
                    if (_numbers == NumberMode.sequential)
                      Text(
                        l.numbersOrderHint,
                        style: TextStyle(color: skin.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Checkbox(
                    value: _on.contains('tags'),
                    semanticLabel: l.bulkChange(l.tags),
                    onChanged: (v) => _set('tags', v ?? false),
                  ),
                  const SizedBox(width: 6),
                  Text(l.tags, style: TextStyle(color: skin.muted)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 46, bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (mode, label) in [
                          (TagMode.add, l.tagsAdd),
                          (TagMode.remove, l.tagsRemove),
                          (TagMode.replace, l.tagsReplace),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _tagMode == mode,
                            onSelected: (_) => setState(() {
                              _tagMode = mode;
                              _on.add('tags');
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    NameSuggest(
                      controller: _tags,
                      source: (q) => repo.catalogNames(Catalog.tags, q),
                      list: true,
                      field: (focus) => TextField(
                        controller: _tags,
                        focusNode: focus,
                        onChanged: (_) => _set('tags', true),
                        decoration: InputDecoration(
                          labelText: _tagMode == TagMode.replace
                              ? l.tagsReplaceFrom
                              : l.tags,
                          helperText: l.authorsHint,
                        ),
                      ),
                    ),
                    if (_tagMode == TagMode.replace)
                      TextField(
                        controller: _replacement,
                        onChanged: (_) => _set('tags', true),
                        decoration: InputDecoration(labelText: l.tagsReplaceTo),
                      ),
                  ],
                ),
              ),
              _CheckedField(
                label: l.language,
                on: _on.contains('language'),
                onChanged: (v) => _set('language', v),
                controller: _language,
                mixed: _commonLanguage == null,
              ),
              _CheckedField(
                label: l.published,
                on: _on.contains('published'),
                onChanged: (v) => _set('published', v),
                controller: _published,
                mixed: _commonPublished == null,
              ),
              const Divider(height: 28),
              // Wirkt sofort und ohne die Vorschau: An den Angaben ändert sich nichts
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l.locks, style: TextStyle(color: skin.muted)),
                  OutlinedButton.icon(
                    onPressed: () => _setLocks(locked: true),
                    icon: const Icon(Icons.lock),
                    label: Text(l.lockAll),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _setLocks(locked: false),
                    icon: const Icon(Icons.lock_open),
                    label: Text(l.unlockAll),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l.bulkLockHint,
                  style: TextStyle(color: skin.muted, fontSize: 12),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _on.isEmpty ? null : _preview,
                child: Text(l.preview),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReplaceTab extends StatefulWidget {
  const _ReplaceTab({required this.books, required this.onSaved});
  final List<BookDetail> books;
  final VoidCallback onSaved;

  @override
  State<_ReplaceTab> createState() => _ReplaceTabState();
}

class _ReplaceTabState extends State<_ReplaceTab> {
  final _find = TextEditingController();
  final _replace = TextEditingController();
  ReplaceField _field = ReplaceField.authors;
  bool _whole = true;
  bool _case = false;

  @override
  void dispose() {
    _find.dispose();
    _replace.dispose();
    super.dispose();
  }

  List<Planned> get _plan => planReplace(
    widget.books,
    field: _field,
    find: _find.text.trim(),
    replace: _replace.text.trim(),
    whole: _whole,
    caseSensitive: _case,
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final plan = _plan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              Text(
                l.replaceField,
                style: TextStyle(color: skin.muted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in ReplaceField.values)
                    ChoiceChip(
                      label: Text(changeLabel(l, f.name)),
                      selected: _field == f,
                      onSelected: (_) => setState(() => _field = f),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _find,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l.replaceFind),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _replace,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l.replaceWith),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _whole,
                onChanged: (v) => setState(() => _whole = v ?? true),
                title: Text(l.replaceWhole),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _case,
                onChanged: (v) => setState(() => _case = v ?? false),
                title: Text(l.replaceCase),
              ),
              if (_find.text.trim().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: skin.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    plan.isEmpty
                        ? l.replaceNoMatch
                        : l.replaceMatches(
                            plan.length,
                            widget.books.length,
                            plan.first.book.title,
                          ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: plan.isEmpty
                  ? null
                  : () async {
                      final saved = await previewAndApply(
                        context,
                        plan,
                        total: widget.books.length,
                      );
                      if (saved) widget.onSaved();
                    },
              child: Text(l.preview),
            ),
          ),
        ),
      ],
    );
  }
}
