import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../metadata/match.dart';
import '../metadata/match_panel.dart';
import '../widgets/common.dart';

/// Metadaten bearbeiten, online abgleichen und in die Datei schreiben.
class MetadataForm extends StatefulWidget {
  const MetadataForm({super.key, required this.book, required this.onSaved});

  final BookDetail book;
  final void Function({bool coverChanged}) onSaved;

  @override
  State<MetadataForm> createState() => _MetadataFormState();
}

class _SeriesRow {
  _SeriesRow(String name, double? number)
    : name = TextEditingController(text: name),
      number = TextEditingController(
        text: number == null ? '' : formatNumber(number),
      );

  final TextEditingController name;
  final TextEditingController number;

  void dispose() {
    name.dispose();
    number.dispose();
  }
}

class _MetadataFormState extends State<MetadataForm> {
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
  late final _series = [
    for (final s in widget.book.series) _SeriesRow(s.name, s.number),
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
  ];

  @override
  void dispose() {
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
    narrators: widget.book.kind == BookKind.audiobook
        ? _split(_narrators.text)
        : null,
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
    coverUrl: _coverUrl,
    lockedFields: _locked,
  );

  Future<void> _save() async {
    if (_title.text.trim().isEmpty)
      return showMessage(context, context.l.fieldRequired);
    setState(() => _busy = true);
    final cover = _coverUrl != null;
    final ok = await run(
      context,
      () => context.repo.editBook(widget.book.id, _edit()),
      success: context.l.saved,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onSaved(coverChanged: cover);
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
      ),
      current: MatchCurrent(
        bookId: widget.book.id,
        hasCover: widget.book.hasCover || _coverUrl != null,
        locked: _locked,
        values: {
          'title': _title.text,
          'authors': _authors.text,
          'published': _published.text,
          'isbn': _isbn.text,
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
          case 'description':
            _description.text = v;
          case 'published':
            _published.text = v;
          case 'isbn':
            _isbn.text = v;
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
    final l = context.l;
    final skin = context.skin;
    final writable = [
      'epub',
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
    }) => TextField(
      controller: c,
      maxLines: lines,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        suffixIcon: lock == null ? null : _lock(lock),
      ),
    );

    return Column(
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
                  ),
                ),
                if (widget.book.kind == BookKind.audiobook)
                  SizedBox(
                    width: w,
                    child: field(_narrators, l.narrators, hint: l.authorsHint),
                  ),
                SizedBox(
                  width: w,
                  child: field(
                    _tags,
                    l.tags,
                    hint: l.authorsHint,
                    lock: 'tags',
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
                  child: TextField(
                    controller: row.name,
                    decoration: InputDecoration(
                      labelText: i == 0 ? l.mainSeries : l.series,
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
                  onPressed: () =>
                      setState(() => _series.removeAt(i).dispose()),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _series.add(_SeriesRow('', null))),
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
            FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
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
    );
  }
}
