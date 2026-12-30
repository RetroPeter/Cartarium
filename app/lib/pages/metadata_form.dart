import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../metadata/edit_guard.dart';
import '../metadata/name_suggest.dart';
import '../metadata/match.dart';
import '../metadata/match_panel.dart';
import '../widgets/common.dart';

/// Metadaten bearbeiten, online abgleichen und in die Datei schreiben.
/// Speichern und Verwerfen laufen über [guard]; die Leiste dazu zeigt das Elternteil.
class MetadataForm extends StatefulWidget {
  const MetadataForm({
    super.key,
    required this.book,
    required this.onSaved,
    required this.guard,
  });

  final BookDetail book;
  final void Function({bool coverChanged}) onSaved;
  final EditGuard guard;

  @override
  State<MetadataForm> createState() => _MetadataFormState();
}

/// Textfelder in der Reihenfolge des Formulars, mit den Schlüsseln des Abgleichs.
/// Die Beschreibung steht für sich am Ende.
const _textFields = [
  'title',
  'subtitle',
  'authors',
  'narrators',
  ...creditRoles,
  'tags',
  'language',
  'published',
  'isbn',
  'publisher',
  'edition',
  'description',
];

/// Felder mit mehreren Namen, durch Komma getrennt
const _listFields = {'authors', 'narrators', 'tags', ...creditRoles};

List<String> _split(String text) =>
    text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

double? _number(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Eine Zeile aus Name und Nummer: eine Reihe mit Band oder ein Handlungsbogen mit Teil
class _EntryRow {
  _EntryRow(SeriesRef? entry, VoidCallback onChange)
    : name = TextEditingController(text: entry?.name ?? ''),
      number = TextEditingController(
        text: switch (entry?.number) {
          final n? => formatNumber(n),
          null => '',
        },
      ) {
    name.addListener(onChange);
    number.addListener(onChange);
  }

  final TextEditingController name;
  final TextEditingController number;

  /// `null`: leere Zeile; sie zählt weder als Änderung noch wird sie gespeichert
  SeriesRef? get entry => switch (name.text.trim()) {
    '' => null,
    final name => SeriesRef(name, _number(number.text)),
  };

  void dispose() {
    name.dispose();
    number.dispose();
  }
}

/// Die Zeilen eines Buchs für Reihen oder Handlungsbögen. Eine leere Zeile steht immer da,
/// damit das Feld gleich zu sehen ist.
class _Entries {
  _Entries(this.saved, this._onChange) {
    reset();
  }

  final List<SeriesRef> saved;
  final VoidCallback _onChange;
  final rows = <_EntryRow>[];

  List<SeriesRef> get entries => [for (final r in rows) ?r.entry];

  bool get changed => _text(entries) != _text(saved);

  static String _text(List<SeriesRef> list) =>
      list.map((e) => '${e.name}#${e.number ?? ''}').join('|');

  void add([SeriesRef? entry]) => rows.add(_EntryRow(entry, _onChange));

  void removeAt(int i) {
    rows.removeAt(i).dispose();
    if (rows.isEmpty) add();
  }

  void set(List<SeriesRef> list) {
    dispose();
    rows.clear();
    list.forEach(add);
    if (rows.isEmpty) add();
  }

  void reset() => set(saved);

  void dispose() {
    for (final r in rows) {
      r.dispose();
    }
  }
}

class _MetadataFormState extends State<MetadataForm>
    with AutomaticKeepAliveClientMixin {
  // Im Reiter bleibt das Formular erhalten, sonst gingen Eingaben beim Reiterwechsel verloren
  @override
  bool get wantKeepAlive => true;

  BookDetail get _book => widget.book;
  bool get _audio => _book.kind.isAudio;
  bool get _comic => _book.kind == BookKind.comic;

  /// Gespeicherter Stand als Text je Feld. Welche Felder es bei diesem Buch gibt
  /// (Sprecher beim Hören, Zeichner bei Comics), entscheidet der Abgleich – so zeigen
  /// Formular und Vergleich dieselben.
  late final Map<String, String> _saved = matchCurrentOf(_book).values;
  late final Map<String, TextEditingController> _text = {
    for (final f in _textFields)
      if (_saved[f] case final text?) f: TextEditingController(text: text),
  };
  late final _series = _Entries(_book.series, _report);
  late final _arcs = _Entries(_book.arcs, _report);
  late String _abridgement = _book.abridgement ?? '';

  /// Aus dem Abgleich übernommen und noch nicht gespeichert; für sie gibt es kein
  /// Eingabefeld: das Cover (mit seinen Fassungen bei den anderen Quellen) sowie
  /// Seitenzahl und Dauer, wo die Datei keine liefert
  List<String> _covers = const [];
  int? _pageCount, _durationMs;
  bool _busy = false;
  late final Set<String> _locked = {..._book.lockedFields};

  /// Schlösser der Angaben, die gerade vom gespeicherten Stand abweichen. Was von Hand
  /// gesetzt wird, sperrt der Server beim Speichern; das Formular zeigt es schon vorher.
  Set<String> _edited = const {};

  /// Alle Schlösser, die das Formular bei diesem Buch zeigt
  late final Set<String> _locks = lockableOf(_book);

  @override
  void initState() {
    super.initState();
    _attach();
  }

  var _shownOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Das Datum steht in der Sprache der App im Feld; die braucht den Kontext
    if (_shownOnce) return;
    _shownOnce = true;
    for (final MapEntry(key: field, value: c) in _text.entries) {
      c.text = _shown(field, c.text);
      c.addListener(_report);
    }
  }

  /// Wie eine Angabe im Feld steht; das Datum in der Sprache der App
  String _shown(String field, String stored) =>
      field == 'published' ? editDate(context.l, stored) : stored;

  /// Was im Feld steht, so wie es gespeichert wird
  String _value(String field) {
    final text = _text[field]!.text;
    return field == 'published' ? storedDate(text) : text;
  }

  @override
  void didUpdateWidget(MetadataForm old) {
    super.didUpdateWidget(old);
    if (old.guard != widget.guard) old.guard.detach(_save);
    _attach();
  }

  void _attach() =>
      widget.guard.attach(title: _book.title, save: _save, discard: _discard);

  /// Weicht das Feld vom gespeicherten Stand ab? Listen (Autoren, Genres) ohne
  /// Leerzeichen-Unterschiede
  bool _isChanged(String field) {
    final text = _value(field);
    final now = _listFields.contains(field)
        ? _split(text).join(', ')
        : text.trim();
    return now != _saved[field]!.trim();
  }

  /// Wie viele Angaben vom gespeicherten Stand abweichen
  int _changedCount() => [
    for (final f in _text.keys) _isChanged(f),
    _series.changed,
    _arcs.changed,
    _abridgement != (_book.abridgement ?? ''),
    _covers.isNotEmpty,
    _pageCount != null,
    _durationMs != null,
    !_sameSet(_locked, _book.lockedFields),
  ].where((c) => c).length;

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  Set<String> _editedLocks() => {
    for (final f in _text.keys)
      if (_isChanged(f)) lockOf(f),
    if (_series.changed) 'series',
    if (_arcs.changed) 'arcs',
    if (_abridgement != (_book.abridgement ?? '')) 'abridgement',
    if (_covers.isNotEmpty) 'cover',
  };

  void _report() {
    if (!mounted) return;
    widget.guard.report(_changedCount());
    final edited = _editedLocks();
    if (!_sameSet(edited, _edited)) setState(() => _edited = edited);
  }

  /// Zurück auf den gespeicherten Stand
  void _discard() {
    setState(() {
      for (final MapEntry(key: field, value: c) in _text.entries) {
        c.text = _shown(field, _saved[field]!);
      }
      _series.reset();
      _arcs.reset();
      _abridgement = _book.abridgement ?? '';
      _covers = const [];
      _pageCount = _durationMs = null;
      _locked
        ..clear()
        ..addAll(_book.lockedFields);
    });
    _report();
  }

  @override
  void dispose() {
    widget.guard.detach(_save);
    for (final c in _text.values) {
      c.dispose();
    }
    _series.dispose();
    _arcs.dispose();
    super.dispose();
  }

  String? _trimmed(String field) =>
      _text.containsKey(field) ? _value(field).trim() : null;
  List<String>? _names(String field) => switch (_text[field]) {
    final c? => _split(c.text),
    null => null,
  };

  BookEdit _edit() => BookEdit(
    title: _trimmed('title'),
    subtitle: _trimmed('subtitle'),
    authors: _names('authors'),
    narrators: _names('narrators'),
    credits: {for (final role in creditRoles) role: ?_names(role)},
    tags: _names('tags'),
    series: _series.entries,
    arcs: _comic ? _arcs.entries : null,
    description: _trimmed('description'),
    language: _trimmed('language'),
    published: _trimmed('published'),
    isbn: _trimmed('isbn'),
    publisher: _trimmed('publisher'),
    edition: _trimmed('edition'),
    abridgement: _audio ? _abridgement : null,
    pageCount: _pageCount,
    durationMs: _durationMs,
    coverUrl: _covers.firstOrNull,
    coverUrls: _covers.skip(1).toList(),
    lockedFields: {..._locked, ..._edited},
  );

  Future<bool> _save() async {
    if (_trimmed('title')!.isEmpty) {
      showMessage(context, context.l.fieldRequired);
      return false;
    }
    setState(() => _busy = true);
    final cover = _covers.isNotEmpty;
    final ok = await run(
      context,
      () => context.repo.editBook(_book.id, _edit()),
      success: context.l.saved,
    );
    if (!mounted) return ok;
    setState(() => _busy = false);
    if (ok) {
      // Bis der frische Stand da ist, gilt das Formular als gespeichert
      widget.guard.report(0);
      widget.onSaved(coverChanged: cover);
    }
    return ok;
  }

  Future<void> _writeToFile() async {
    setState(() => _busy = true);
    await run(
      context,
      () => context.repo.writeToFile(_book.id),
      success: context.l.writtenToFile,
    );
    if (mounted) setState(() => _busy = false);
  }

  /// Online-Abgleich: der Vergleich zeigt die Werte, die gerade im Formular stehen
  Future<void> _search() async {
    final picked = await showMatchDialog<(MetadataResult, Set<String>)>(
      context,
      target: MatchTarget(
        title: _text['title']!.text,
        authors: _names('authors')!,
        isbn: _text['isbn']!.text,
        published: _value('published'),
        audiobook: _audio,
      ),
      current: MatchCurrent(
        bookId: _book.id,
        hasCover: _book.hasCover || _covers.isNotEmpty,
        locked: {..._locked, ..._edited},
        values: {
          // Seitenzahl und Dauer: nur angeboten, wo die Datei keine liefert
          ..._saved,
          for (final field in _text.keys) field: _value(field),
          'series': _series.entries.firstOrNull?.label ?? '',
          if (_comic) 'arcs': _arcs.entries.map((a) => a.name).join(', '),
          if (_audio) 'abridgement': _abridgement,
        },
      ),
      result: (hit, fields) => (hit, fields),
    );
    if (picked == null || !mounted) return;
    final (r, take) = picked;
    setState(() {
      for (final f in take) {
        switch (f) {
          case 'series' when r.series != null:
            _series.rows.first.name.text = r.series!.name;
            _series.rows.first.number.text = switch (r.series!.number) {
              final n? => formatNumber(n),
              null => '',
            };
          case 'arcs':
            _arcs.set(arcsFromHit(r, _arcs.entries));
          case 'tags':
            _text[f]!.text = mergeTags(_names(f)!, r.tags).join(', ');
          case 'cover':
            _covers = r.covers;
          case 'abridgement':
            _abridgement = r.abridgement ?? '';
          case 'page_count':
            _pageCount = r.pageCount;
          case 'duration':
            _durationMs = r.durationMs;
          default:
            _text[f]?.text = _shown(f, hitValue(r, f) ?? '');
        }
      }
    });
  }

  /// Schloss am Feld: Gesperrtes ändern weder Scan noch Abgleich. Ein von Hand geändertes
  /// Feld ist zu und lässt sich hier nicht öffnen, denn der Server sperrt es beim Speichern.
  Widget _lock(String field) {
    final l = context.l;
    final edited = _edited.contains(field);
    final locked = edited || _locked.contains(field);
    return IconButton(
      tooltip: edited
          ? l.fieldLockedByEdit
          : locked
          ? l.fieldLocked
          : l.fieldUnlocked,
      icon: Icon(
        locked ? Icons.lock : Icons.lock_open,
        size: 18,
        color: locked ? context.skin.accent : context.skin.muted,
      ),
      onPressed: edited
          ? null
          : () => setState(
              () => locked ? _locked.remove(field) : _locked.add(field),
            ),
    );
  }

  /// Geändert und noch nicht gespeichert: goldener Rahmen
  InputBorder? _changedBorder(bool changed) => changed
      ? OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: context.skin.accent, width: 1.5),
        )
      : null;

  Widget _field(String field, {int lines = 1}) {
    final l = context.l;
    final repo = context.repo;
    final c = _text[field]!;
    final list = _listFields.contains(field);
    // Sprecher haben kein eigenes Schloss: Das der Autoren schützt sie mit
    final lock = field == 'narrators' ? null : lockOf(field);
    final NameSource? suggest = switch (field) {
      'tags' => (q) => repo.catalogNames(Catalog.tags, q),
      'publisher' => repo.publishers,
      _ when list => (q) => repo.catalogNames(Catalog.authors, q),
      _ => null,
    };
    Widget input(FocusNode? focus) => ValueListenableBuilder(
      valueListenable: c,
      builder: (context, _, _) => TextField(
        controller: c,
        focusNode: focus,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: matchFieldLabel(l, field),
          helperText: list ? l.authorsHint : null,
          suffixIcon: lock == null ? null : _lock(lock),
          enabledBorder: _changedBorder(_isChanged(field)),
        ),
      ),
    );
    // Listenfelder (Autoren, Genres) schlagen für den gerade getippten Eintrag vor,
    // der Verlag fürs ganze Feld
    return suggest == null
        ? input(null)
        : NameSuggest(controller: c, source: suggest, list: list, field: input);
  }

  /// Gekürzt oder ungekürzt (nur bei Titeln zum Hören)
  Widget _abridgementField() {
    final l = context.l;
    return DropdownButtonFormField<String>(
      initialValue: _abridgement,
      // Nach „Verwerfen“ oder dem Abgleich steht ein anderer Wert da
      key: ValueKey(_abridgement),
      decoration: InputDecoration(
        labelText: l.abridgement,
        // Das eigene Symbol ersetzt den Pfeil des Auswahlfelds; deshalb beide
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_drop_down, color: context.skin.muted),
            _lock('abridgement'),
          ],
        ),
        enabledBorder: _changedBorder(
          _abridgement != (_book.abridgement ?? ''),
        ),
      ),
      items: [
        DropdownMenuItem(value: '', child: Text(l.unknown)),
        for (final value in const ['unabridged', 'abridged'])
          DropdownMenuItem(
            value: value,
            child: Text(abridgementLabel(l, value)),
          ),
      ],
      onChanged: (v) => setState(() => _abridgement = v ?? ''),
    );
  }

  /// Überschrift mit Schloss und die Zeilen einer Reihen- oder Bogenliste
  List<Widget> _entryRows(
    _Entries entries, {
    required String heading,
    required String lock,
    required String Function(int index) label,
    required String numberLabel,
    required String addLabel,
    NameSource? suggest,
    Widget? trailing,
  }) {
    final l = context.l;
    final skin = context.skin;
    Widget name(_EntryRow row, int i, FocusNode? focus) => TextField(
      controller: row.name,
      focusNode: focus,
      decoration: InputDecoration(labelText: label(i)),
    );
    return [
      Row(
        children: [
          Text(heading, style: TextStyle(color: skin.muted, fontSize: 13)),
          _lock(lock),
          const Spacer(),
          ?trailing,
        ],
      ),
      const SizedBox(height: 8),
      for (final (i, row) in entries.rows.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: suggest == null
                    ? name(row, i, null)
                    : NameSuggest(
                        controller: row.name,
                        source: suggest,
                        field: (focus) => name(row, i, focus),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: row.number,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: numberLabel),
                ),
              ),
              IconButton(
                tooltip: l.delete,
                icon: Icon(Icons.close, color: skin.muted),
                onPressed: () {
                  setState(() => entries.removeAt(i));
                  // Eine entfernte Zeile zählt als Änderung
                  _report();
                },
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(entries.add),
          icon: const Icon(Icons.add),
          label: Text(addLabel),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = context.l;
    final skin = context.skin;
    final repo = context.repo;
    // CBR, CB7, MOBI, AZW3 und FB2 lassen sich nicht beschreiben; ihre Datei daneben
    // schreibt der Server beim Speichern von selbst, falls eingeschaltet
    final writable = [
      'epub',
      'cbz',
      'pdf',
      'm4b',
      'm4a',
      'mp3',
      'opus',
    ].contains(_book.files.firstOrNull?.format);

    // Schlösser, Reihen und Cover ändern sich per setState; danach Stand melden
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            widget.guard.save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            widget.guard.save,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _search,
                icon: const Icon(Icons.travel_explore),
                label: Text(l.searchMetadata),
              ),
              // Ein Tipp für alle Schlösser des Buchs. Gefüllt, sobald alles geschützt
              // ist; wie jedes Schloss gilt es nach dem Speichern.
              if ({..._locked, ..._edited}.containsAll(_locks))
                FilledButton.icon(
                  onPressed: _busy ? null : () => setState(_locked.clear),
                  icon: const Icon(Icons.lock_open),
                  label: Text(l.unlockAll),
                )
              else
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _locked.addAll(_locks)),
                  icon: const Icon(Icons.lock),
                  label: Text(l.lockAll),
                ),
              if (_covers.isNotEmpty)
                Chip(
                  avatar: Icon(Icons.image_outlined, color: skin.accent),
                  label: Text(l.newCoverSelected),
                ),
              if (_pageCount case final pages?)
                Chip(label: Text(l.pageCount(pages))),
              if (_durationMs case final ms?)
                Chip(
                  label: Text(
                    '${l.duration}: ${formatDuration(Duration(milliseconds: ms))}',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth > 640 ? 2 : 1;
              final w = (box.maxWidth - (columns - 1) * 16) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final f in _text.keys)
                    if (f != 'description')
                      SizedBox(width: w, child: _field(f)),
                  if (_audio) SizedBox(width: w, child: _abridgementField()),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          ..._entryRows(
            _series,
            heading: l.series,
            lock: 'series',
            label: (i) => i == 0 ? l.mainSeries : l.series,
            numberLabel: l.seriesIndex,
            addLabel: l.addSeries,
            suggest: (q) => repo.catalogNames(Catalog.series, q),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.coverLock,
                  style: TextStyle(color: skin.muted, fontSize: 13),
                ),
                _lock('cover'),
              ],
            ),
          ),
          if (_comic) ...[
            const SizedBox(height: 12),
            ..._entryRows(
              _arcs,
              heading: l.storyArcs,
              lock: 'arcs',
              label: (_) => l.storyArc,
              numberLabel: l.storyArcPart,
              addLabel: l.addStoryArc,
            ),
          ],
          const SizedBox(height: 12),
          _field('description', lines: 5),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (writable)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _writeToFile,
                  icon: const Icon(Icons.save_as_outlined),
                  label: Text(l.writeToFile),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l.lockHint, style: TextStyle(color: skin.muted, fontSize: 12)),
          if (writable) ...[
            const SizedBox(height: 8),
            Text(
              l.writeToFileHint,
              style: TextStyle(color: skin.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
