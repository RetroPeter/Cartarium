import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'bulk.dart';
import 'bulk_panel.dart' show applyPlan, previewAndApply, splitList;
import 'match_fields.dart' show abridgementLabel, lockOf, lockableOf;
import 'match_panel.dart' show matchFieldLabel;
import 'name_suggest.dart';

/// Reiter „Felder“ der Sammelbearbeitung. Gleiche Werte stehen im Feld; bei verschiedenen
/// bleibt das Feld zu, bis „Für alle ändern“ es öffnet. Gespeichert wird nur, was abweicht.
class BulkFieldsTab extends StatefulWidget {
  const BulkFieldsTab({super.key, required this.books, required this.onSaved});
  final List<BookDetail> books;
  final VoidCallback onSaved;

  @override
  State<BulkFieldsTab> createState() => _BulkFieldsTabState();
}

class _BulkFieldsTabState extends State<BulkFieldsTab> {
  late final List<BookDetail> _audio = [
    for (final b in widget.books)
      if (b.kind.isAudio) b,
  ];

  /// Bücher, für die ein Feld gilt: Sprecher und Fassung nur beim Hören
  List<BookDetail> _booksFor(String key) =>
      key == 'narrators' || key == 'abridgement' ? _audio : widget.books;

  /// Gemeinsamer Wert je Feld wie im Feld angezeigt; `null` = verschieden
  late final Map<String, String?> _common = {
    for (final key in bulkTexts)
      key: common(_booksFor(key), (b) => bulkText(b, key)),
    for (final key in bulkLists)
      key: common(_booksFor(key), (b) => bulkList(b, key).join(', ')),
    'series': common(widget.books, (b) => b.series.firstOrNull?.name ?? ''),
  };

  late final Map<String, TextEditingController> _text = {
    for (final MapEntry(:key, :value) in _common.entries)
      key: TextEditingController(text: value ?? ''),
  };

  /// Felder mit verschiedenen Werten, die „Für alle ändern“ geöffnet hat
  final _opened = <String>{};

  /// Schloss je Angabe, das der Nutzer umgeschaltet hat
  final _locks = <String, bool>{};

  final _start = TextEditingController(text: '1');
  final _tags = TextEditingController();
  final _replacement = TextEditingController();
  NumberMode _numbers = NumberMode.keep;
  TagMode _tagMode = TagMode.add;

  var _shownOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Das Datum steht in der Sprache der App im Feld; die braucht den Kontext
    if (_shownOnce) return;
    _shownOnce = true;
    _text['published']!.text = editDate(context.l, _text['published']!.text);
  }

  @override
  void dispose() {
    for (final c in [..._text.values, _start, _tags, _replacement]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasAudio => _audio.isNotEmpty;

  /// Eingabe eines Felds in gespeicherter Form
  String _value(String key) {
    final text = _text[key]!.text.trim();
    return key == 'published' ? storedDate(text) : text;
  }

  /// Wert, der gespeichert wird; `null` = Feld bleibt, wie es ist
  String? _changed(String key) {
    final before = _common[key];
    if (before == null) return _opened.contains(key) ? _value(key) : null;
    final now = _value(key);
    final same = bulkLists.contains(key)
        ? splitList(now).join(', ') == before
        : now == before;
    return same ? null : now;
  }

  BulkFields get _fields => BulkFields(
    texts: {
      for (final key in bulkTexts)
        if (_changed(key) case final v?) key: v,
    },
    lists: {
      for (final key in bulkLists)
        if (_changed(key) case final v?) key: splitList(v),
    },
    locks: _locks,
    series: _changed('series'),
    numbers: _numbers,
    startAt: double.tryParse(_start.text.trim().replaceAll(',', '.')) ?? 1,
    tagMode: _tags.text.trim().isEmpty ? null : _tagMode,
    tags: splitList(_tags.text),
    tagReplacement: _replacement.text,
  );

  bool get _dirty {
    final f = _fields;
    return f.texts.isNotEmpty ||
        f.lists.isNotEmpty ||
        f.locks.isNotEmpty ||
        f.series != null ||
        f.numbers != NumberMode.keep ||
        f.tagMode != null;
  }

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

  /// Schloss im Feld: wie beim einzelnen Buch, nur für alle; halb, wenn nur einige gesperrt
  Widget _lock(String key, {required bool edited}) {
    final l = context.l;
    final skin = context.skin;
    final lock = lockOf(key);
    final books = [
      for (final b in _booksFor(key))
        if (lockableOf(b).contains(lock)) b,
    ];
    final locked = books.where((b) => b.lockedFields.contains(lock)).length;
    final all = _locks[lock] ?? (books.isNotEmpty && locked == books.length);
    final some = _locks[lock] == null && locked > 0 && !all;
    final shut = edited || all;
    return IconButton(
      tooltip: edited
          ? l.fieldLockedByEdit
          : shut
          ? l.fieldLocked
          : some
          ? l.bulkSomeLocked(locked, books.length)
          : l.fieldUnlocked,
      icon: Icon(
        shut ? Icons.lock : Icons.lock_open,
        size: 18,
        color: shut
            ? skin.accent
            : some
            ? skin.accent.withValues(alpha: 0.5)
            : skin.muted,
      ),
      onPressed: edited
          ? null
          : () => setState(() {
              final want = !all;
              // Zurück zum Ausgangsstand: nichts zu speichern
              final before = books.isNotEmpty && locked == books.length;
              if (want == before && !some) {
                _locks.remove(lock);
              } else {
                _locks[lock] = want;
              }
            }),
    );
  }

  /// Ein Feld mit Schloss; bei verschiedenen Werten zu, bis „Für alle ändern“ es öffnet
  Widget _field(
    String key, {
    String? label,
    String? hint,
    NameSource? suggest,
    bool list = false,
    bool long = false,
    Widget Function(InputDecoration decoration)? input,
  }) {
    final l = context.l;
    final skin = context.skin;
    final name = label ?? matchFieldLabel(l, key);
    final count = _booksFor(key).length;
    final mixed = _common[key] == null;
    final open = _opened.contains(key);
    final shut = mixed && !open;
    final edited = _changed(key) != null;
    final clears = open && _value(key).isEmpty;
    final decoration = InputDecoration(
      labelText: open ? l.bulkFieldForAll(name, count) : name,
      hintText: shut ? l.bulkDiffers : null,
      // Sonst erscheint „Verschieden“ erst beim Antippen, das beim gesperrten Feld nicht geht
      floatingLabelBehavior: shut ? FloatingLabelBehavior.always : null,
      helperText: clears ? l.bulkClearsAll(name, count) : (shut ? null : hint),
      helperStyle: clears ? TextStyle(color: skin.accent) : null,
      helperMaxLines: 2,
      enabled: !shut,
      disabledBorder: _DashedBorder(color: skin.muted),
      enabledBorder: edited
          ? OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: skin.accent, width: 1.5),
            )
          : null,
      suffixIcon: _lock(key, edited: edited),
    );
    Widget text(FocusNode? focus) => TextField(
      controller: _text[key],
      focusNode: focus,
      enabled: !shut,
      minLines: long ? 2 : 1,
      maxLines: long ? 6 : 1,
      onChanged: (_) => setState(() {}),
      decoration: decoration,
    );
    final field = switch ((input, suggest)) {
      (final build?, _) => build(decoration),
      (null, final source?) when !shut => NameSuggest(
        controller: _text[key]!,
        source: source,
        list: list,
        field: text,
      ),
      _ => text(null),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: field),
          if (mixed) ...[
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(
                onPressed: () => setState(() {
                  if (open) {
                    _opened.remove(key);
                  } else {
                    _opened.add(key);
                  }
                  _text[key]!.clear();
                }),
                child: Text(open ? l.back : l.bulkForAll),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Fassung als Auswahl; leer = unbekannt
  Widget _abridgement(InputDecoration decoration) {
    final l = context.l;
    final c = _text['abridgement']!;
    final shut =
        _common['abridgement'] == null && !_opened.contains('abridgement');
    return DropdownButtonFormField<String>(
      key: ValueKey(('abridgement', shut)),
      initialValue: shut ? null : c.text,
      isExpanded: true,
      // Das Schloss ersetzt sonst den Pfeil des Auswahlfelds; deshalb beide
      decoration: decoration.copyWith(
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_drop_down, color: context.skin.muted),
            ?decoration.suffixIcon,
          ],
        ),
      ),
      disabledHint: Text(l.bulkDiffers),
      items: [
        DropdownMenuItem(value: '', child: Text(l.unknown)),
        for (final value in const ['unabridged', 'abridged'])
          DropdownMenuItem(
            value: value,
            child: Text(abridgementLabel(l, value)),
          ),
      ],
      onChanged: shut ? null : (v) => setState(() => c.text = v ?? ''),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final repo = context.repo;
    final skin = context.skin;
    Future<List<String>> people(String q) =>
        repo.catalogNames(Catalog.authors, q);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 8),
            children: [
              _field('subtitle'),
              _field(
                'authors',
                hint: l.authorsHint,
                suggest: people,
                list: true,
              ),
              if (_hasAudio)
                _field(
                  'narrators',
                  hint: l.authorsHint,
                  suggest: people,
                  list: true,
                ),
              _field(
                'translator',
                hint: l.authorsHint,
                suggest: people,
                list: true,
              ),
              _field(
                'series',
                label: l.mainSeries,
                suggest: (q) => repo.catalogNames(Catalog.series, q),
              ),
              Text(l.seriesIndex, style: TextStyle(color: skin.muted)),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Nochmals antippen: Band bleibt, wie er ist
                    ChoiceChip(
                      label: Text(l.numbersSequential),
                      selected: _numbers == NumberMode.sequential,
                      onSelected: (on) => setState(
                        () => _numbers = on
                            ? NumberMode.sequential
                            : NumberMode.keep,
                      ),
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
                      onSelected: (on) => setState(
                        () =>
                            _numbers = on ? NumberMode.clear : NumberMode.keep,
                      ),
                    ),
                    if (_numbers == NumberMode.sequential)
                      Text(
                        l.numbersOrderHint,
                        style: TextStyle(color: skin.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              Text(l.tags, style: TextStyle(color: skin.muted)),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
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
                            onSelected: (_) => setState(() => _tagMode = mode),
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
                        onChanged: (_) => setState(() {}),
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
                        decoration: InputDecoration(labelText: l.tagsReplaceTo),
                      ),
                  ],
                ),
              ),
              _field('language'),
              _field('published'),
              _field('isbn'),
              _field('publisher'),
              _field('edition'),
              if (_hasAudio) _field('abridgement', input: _abridgement),
              _field('description', long: true),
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
                onPressed: _dirty ? _preview : null,
                child: Text(l.preview),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Gestrichelter Rahmen für Felder, deren Werte sich unterscheiden
class _DashedBorder extends OutlineInputBorder {
  _DashedBorder({required Color color})
    : super(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color),
      );

  @override
  _DashedBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _DashedBorder(color: (borderSide ?? this.borderSide).color);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    final paint = borderSide.toPaint();
    final outline = Path()..addRRect(borderRadius.toRRect(rect).deflate(0.5));
    // Oben bleibt wie beim normalen Rahmen eine Lücke für das Label
    final from = rect.left + (gapStart ?? 0) - gapPadding;
    final to = from + (gapExtent + 2 * gapPadding) * gapPercentage;
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        final at = metric.getTangentForOffset(d)!.position;
        if (at.dy < rect.top + 2 && at.dx > from && at.dx < to) continue;
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }
}
