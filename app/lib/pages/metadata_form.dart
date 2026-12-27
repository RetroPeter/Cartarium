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

class _SeriesRow {
  _SeriesRow(String name, double? number, VoidCallback onChange)
    : name = TextEditingController(text: name),
      number = TextEditingController(
        text: number == null ? '' : formatNumber(number),
      ) {
    this.name.addListener(onChange);
    this.number.addListener(onChange);
  }

  final TextEditingController name;
  final TextEditingController number;

  void dispose() {
    name.dispose();
    number.dispose();
  }
}

class _MetadataFormState extends State<MetadataForm>
    with AutomaticKeepAliveClientMixin {
  // Im Reiter bleibt das Formular erhalten, sonst gingen Eingaben beim Reiterwechsel verloren
  @override
  bool get wantKeepAlive => true;

  late final _title = TextEditingController(text: widget.book.title);
  late final _authors = TextEditingController(
    text: widget.book.authors.join(', '),
  );
  late final _narrators = TextEditingController(
    text: widget.book.narrators.join(', '),
  );
  late final _tags = TextEditingController(text: widget.book.tags.join(', '));
  late final _description = TextEditingController(
    text: widget.book.description ?? '',
  );
  late final _language = TextEditingController(
    text: widget.book.language ?? '',
  );
  late final _published = TextEditingController(
    text: widget.book.published ?? '',
  );
  late final _isbn = TextEditingController(text: widget.book.isbn ?? '');
  late final _publisher = TextEditingController(
    text: widget.book.publisher ?? '',
  );
  late final _series = _seriesRows(widget.book);

  /// Reihen des Buchs; ohne Reihe eine leere Zeile, damit das Feld gleich da ist.
  /// Leere Zeilen zählen weder als Änderung noch werden sie gespeichert.
  List<_SeriesRow> _seriesRows(BookDetail b) => [
    for (final s in b.series) _SeriesRow(s.name, s.number, _report),
    if (b.series.isEmpty) _SeriesRow('', null, _report),
  ];
  String? _coverUrl;
  bool _busy = false;
  late final Set<String> _locked = {...widget.book.lockedFields};

  List<TextEditingController> get _fields => [
    _title,
    _authors,
    _narrators,
    _tags,
    _description,
    _language,
    _published,
    _isbn,
    _publisher,
  ];

  @override
  void initState() {
    super.initState();
    for (final c in _fields) {
      c.addListener(_report);
    }
    _attach();
  }

  @override
  void didUpdateWidget(MetadataForm old) {
    super.didUpdateWidget(old);
    if (old.guard != widget.guard) old.guard.detach(_save);
    _attach();
  }

  void _attach() => widget.guard.attach(
    title: widget.book.title,
    save: _save,
    discard: _discard,
  );

  /// Wie viele Felder vom gespeicherten Stand abweichen
  int _changedCount() {
    final b = widget.book;
    final series = [
      for (final s in _series)
        if (s.name.text.trim().isNotEmpty)
          '${s.name.text.trim()}#${s.number.text.trim().replaceAll(',', '.')}',
    ].join('|');
    final saved = [
      for (final s in b.series)
        '${s.name}#${s.number == null ? '' : formatNumber(s.number!).replaceAll(',', '.')}',
    ].join('|');
    return [
      for (final c in _fields)
        // Sprecher gibt es nur bei Hörbüchern
        if (c != _narrators || b.kind.isAudio) _isChanged(c),
      series != saved,
      _coverUrl != null,
      !_sameSet(_locked, b.lockedFields),
    ].where((c) => c).length;
  }

  /// Weicht das Feld vom gespeicherten Stand ab? Listen (Autoren, Genres) ohne Leerzeichen-Unterschiede
  bool _isChanged(TextEditingController c) {
    final b = widget.book;
    String list(List<String> v) => v.join(', ');
    final (saved, isList) = switch (c) {
      _ when c == _title => (b.title, false),
      _ when c == _authors => (list(b.authors), true),
      _ when c == _narrators => (list(b.narrators), true),
      _ when c == _tags => (list(b.tags), true),
      _ when c == _description => (b.description ?? '', false),
      _ when c == _language => (b.language ?? '', false),
      _ when c == _published => (b.published ?? '', false),
      _ when c == _isbn => (b.isbn ?? '', false),
      _ when c == _publisher => (b.publisher ?? '', false),
      _ => (c.text, false),
    };
    final now = isList ? _split(c.text).join(', ') : c.text.trim();
    return now != saved.trim();
  }

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  void _report() {
    if (mounted) widget.guard.report(_changedCount());
  }

  /// Zurück auf den gespeicherten Stand
  void _discard() {
    final b = widget.book;
    setState(() {
      _title.text = b.title;
      _authors.text = b.authors.join(', ');
      _narrators.text = b.narrators.join(', ');
      _tags.text = b.tags.join(', ');
      _description.text = b.description ?? '';
      _language.text = b.language ?? '';
      _published.text = b.published ?? '';
      _isbn.text = b.isbn ?? '';
      _publisher.text = b.publisher ?? '';
      for (final s in _series) {
        s.dispose();
      }
      _series
        ..clear()
        ..addAll(_seriesRows(b));
      _coverUrl = null;
      _locked
        ..clear()
        ..addAll(b.lockedFields);
    });
    _report();
  }

  @override
  void dispose() {
    widget.guard.detach(_save);
    for (final c in _fields) {
      c.dispose();
    }
    for (final s in _series) {
      s.dispose();
    }
    super.dispose();
  }

  static List<String> _split(String text) =>
      text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  BookEdit _edit() => BookEdit(
    title: _title.text.trim(),
    authors: _split(_authors.text),
    narrators: widget.book.kind.isAudio ? _split(_narrators.text) : null,
    tags: _split(_tags.text),
    series: [
      for (final s in _series)
        if (s.name.text.trim().isNotEmpty)
          SeriesRef(
            s.name.text.trim(),
            double.tryParse(s.number.text.trim().replaceAll(',', '.')),
          ),
    ],
    description: _description.text.trim(),
    language: _language.text.trim(),
    published: _published.text.trim(),
    isbn: _isbn.text.trim(),
    publisher: _publisher.text.trim(),
    coverUrl: _coverUrl,
    lockedFields: _locked,
  );

  Future<bool> _save() async {
    if (_title.text.trim().isEmpty) {
      showMessage(context, context.l.fieldRequired);
      return false;
    }
    setState(() => _busy = true);
    final cover = _coverUrl != null;
    final ok = await run(
      context,
      () => context.repo.editBook(widget.book.id, _edit()),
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
      () => context.repo.writeToFile(widget.book.id),
      success: context.l.writtenToFile,
    );
    if (mounted) setState(() => _busy = false);
  }

  /// Online-Abgleich: der Vergleich zeigt die Werte, die gerade im Formular stehen
  Future<void> _search() async {
    final picked = await showMatchDialog<(MetadataResult, Set<String>)>(
      context,
      target: MatchTarget(
        title: _title.text,
        authors: _split(_authors.text),
        isbn: _isbn.text,
        published: _published.text,
        audiobook: widget.book.kind.isAudio,
      ),
      current: MatchCurrent(
        bookId: widget.book.id,
        hasCover: widget.book.hasCover || _coverUrl != null,
        locked: _locked,
        values: {
          'title': _title.text,
          'authors': _authors.text,
          if (widget.book.kind.isAudio) 'narrators': _narrators.text,
          'series': _series.firstOrNull == null
              ? ''
              : SeriesRef(
                  _series.first.name.text.trim(),
                  double.tryParse(
                    _series.first.number.text.trim().replaceAll(',', '.'),
                  ),
                ).label,
          'published': _published.text,
          'isbn': _isbn.text,
          'publisher': _publisher.text,
          'tags': _tags.text,
          'language': _language.text,
          'description': _description.text,
        },
      ),
      result: (hit, fields) => (hit, fields),
    );
    if (picked == null || !mounted) return;
    final (r, take) = picked;
    setState(() {
      for (final f in take) {
        final v = hitValue(r, f) ?? '';
        switch (f) {
          case 'title':
            _title.text = v;
          case 'authors':
            _authors.text = v;
          case 'narrators':
            _narrators.text = v;
          case 'series' when r.series != null:
            final number = r.series!.number;
            if (_series.isEmpty) _series.add(_SeriesRow('', null, _report));
            _series.first.name.text = r.series!.name;
            _series.first.number.text = number == null
                ? ''
                : formatNumber(number);
          case 'description':
            _description.text = v;
          case 'published':
            _published.text = v;
          case 'isbn':
            _isbn.text = v;
          case 'publisher':
            _publisher.text = v;
          case 'tags':
            _tags.text = mergeTags(_split(_tags.text), r.tags).join(', ');
          case 'language':
            _language.text = v;
          case 'cover':
            _coverUrl = r.coverUrl;
        }
      }
    });
  }

  /// Schloss am Feld: gesperrte Felder überschreibt der Abgleich aus der Datei nicht
  Widget _lock(String field) {
    final l = context.l;
    final locked = _locked.contains(field);
    return IconButton(
      tooltip: locked ? l.fieldLocked : l.fieldUnlocked,
      icon: Icon(
        locked ? Icons.lock : Icons.lock_open,
        size: 18,
        color: locked ? context.skin.accent : context.skin.muted,
      ),
      onPressed: () =>
          setState(() => locked ? _locked.remove(field) : _locked.add(field)),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = context.l;
    final skin = context.skin;
    final repo = context.repo;
    // CBR und CB7 lassen sich nicht beschreiben
    final writable = [
      'epub',
      'cbz',
      'pdf',
      'm4b',
      'm4a',
      'mp3',
      'opus',
    ].contains(widget.book.files.firstOrNull?.format);
    Widget field(
      TextEditingController c,
      String label, {
      String? hint,
      int lines = 1,
      String? lock,
      NameSource? suggest,
      bool list = true,
    }) {
      Widget input(FocusNode? focus) => ValueListenableBuilder(
        valueListenable: c,
        builder: (context, _, _) => TextField(
          controller: c,
          focusNode: focus,
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            helperText: hint,
            suffixIcon: lock == null ? null : _lock(lock),
            // Geändert und noch nicht gespeichert: goldener Rahmen
            enabledBorder: _isChanged(c)
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: skin.accent, width: 1.5),
                  )
                : null,
          ),
        ),
      );
      // Listenfelder (Autoren, Genres) schlagen für den gerade getippten Eintrag vor, der Verlag fürs ganze Feld
      return suggest == null
          ? input(null)
          : NameSuggest(
              controller: c,
              source: suggest,
              list: list,
              field: input,
            );
    }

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
              if (_coverUrl != null)
                Chip(
                  avatar: Icon(Icons.image_outlined, color: skin.accent),
                  label: Text(l.newCoverSelected),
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
                  SizedBox(
                    width: w,
                    child: field(_title, l.title, lock: 'title'),
                  ),
                  SizedBox(
                    width: w,
                    child: field(
                      _authors,
                      l.authors,
                      hint: l.authorsHint,
                      lock: 'authors',
                      suggest: (q) => repo.catalogNames(Catalog.authors, q),
                    ),
                  ),
                  if (widget.book.kind.isAudio)
                    SizedBox(
                      width: w,
                      child: field(
                        _narrators,
                        l.narrators,
                        hint: l.authorsHint,
                        suggest: (q) => repo.catalogNames(Catalog.authors, q),
                      ),
                    ),
                  SizedBox(
                    width: w,
                    child: field(
                      _tags,
                      l.tags,
                      hint: l.authorsHint,
                      lock: 'tags',
                      suggest: (q) => repo.catalogNames(Catalog.tags, q),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: field(_language, l.language, lock: 'language'),
                  ),
                  SizedBox(
                    width: w,
                    child: field(_published, l.published, lock: 'published'),
                  ),
                  SizedBox(
                    width: w,
                    child: field(_isbn, l.isbn, lock: 'isbn'),
                  ),
                  SizedBox(
                    width: w,
                    child: field(
                      _publisher,
                      l.publisher,
                      lock: 'publisher',
                      suggest: repo.publishers,
                      list: false,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(l.series, style: TextStyle(color: skin.muted, fontSize: 13)),
              _lock('series'),
              const Spacer(),
              Text(
                l.coverLock,
                style: TextStyle(color: skin.muted, fontSize: 13),
              ),
              _lock('cover'),
            ],
          ),
          const SizedBox(height: 8),
          for (final (i, row) in _series.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: NameSuggest(
                      controller: row.name,
                      source: (q) => repo.catalogNames(Catalog.series, q),
                      field: (focus) => TextField(
                        controller: row.name,
                        focusNode: focus,
                        decoration: InputDecoration(
                          labelText: i == 0 ? l.mainSeries : l.series,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: row.number,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(labelText: l.seriesIndex),
                    ),
                  ),
                  IconButton(
                    tooltip: l.delete,
                    icon: Icon(Icons.close, color: skin.muted),
                    onPressed: () {
                      setState(() {
                        _series.removeAt(i).dispose();
                        // Ein Feld für die Reihe bleibt immer stehen
                        if (_series.isEmpty) {
                          _series.add(_SeriesRow('', null, _report));
                        }
                      });
                      // Entfernte Reihe zählt als Änderung
                      _report();
                    },
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => _series.add(_SeriesRow('', null, _report))),
              icon: const Icon(Icons.add),
              label: Text(l.addSeries),
            ),
          ),
          const SizedBox(height: 12),
          field(_description, l.description, lines: 5, lock: 'description'),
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
