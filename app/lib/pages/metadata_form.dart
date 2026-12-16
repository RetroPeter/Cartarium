import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';

/// Metadaten bearbeiten, aus Open Library bzw. Google Books übernehmen und in die Datei schreiben.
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

  Future<void> _search() async {
    final result = await searchMetadataDialog(
      context,
      '${_title.text} ${_split(_authors.text).firstOrNull ?? ''}'.trim(),
    );
    if (result == null) return;
    setState(() {
      _title.text = result.title;
      if (result.authors.isNotEmpty) _authors.text = result.authors.join(', ');
      if (result.description != null) _description.text = result.description!;
      if (result.published != null) _published.text = result.published!;
      if (result.isbn != null) _isbn.text = result.isbn!;
      if (result.language != null) _language.text = result.language!;
      _coverUrl = result.coverUrl;
    });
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
    }) => TextField(
      controller: c,
      maxLines: lines,
      decoration: InputDecoration(labelText: label, helperText: hint),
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
                SizedBox(width: w, child: field(_title, l.title)),
                SizedBox(
                  width: w,
                  child: field(_authors, l.authors, hint: l.authorsHint),
                ),
                if (widget.book.kind == BookKind.audiobook)
                  SizedBox(
                    width: w,
                    child: field(_narrators, l.narrators, hint: l.authorsHint),
                  ),
                SizedBox(
                  width: w,
                  child: field(_tags, l.tags, hint: l.authorsHint),
                ),
                SizedBox(width: w, child: field(_language, l.language)),
                SizedBox(width: w, child: field(_published, l.published)),
                SizedBox(width: w, child: field(_isbn, l.isbn)),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Text(l.series, style: TextStyle(color: skin.muted, fontSize: 13)),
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
        field(_description, l.description, lines: 5),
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

/// Sucht Angaben bei Open Library oder Google Books; Ergebnis ist der gewählte Treffer.
Future<MetadataResult?> searchMetadataDialog(
  BuildContext context,
  String initial,
) => showDialog<MetadataResult>(
  context: context,
  builder: (_) => _SearchDialog(initial: initial),
);

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.initial});

  final String initial;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  late final _query = TextEditingController(text: widget.initial);
  String _provider = 'open_library';
  Future<List<MetadataResult>>? _results;

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) _results = _run();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<List<MetadataResult>> _run() =>
      context.repo.searchMetadata(_provider, _query.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return AlertDialog(
      title: Text(l.searchMetadata),
      content: SizedBox(
        width: 560,
        height: 480,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    onSubmitted: (_) => setState(() => _results = _run()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _provider,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                      value: 'open_library',
                      child: Text('Open Library'),
                    ),
                    DropdownMenuItem(
                      value: 'google',
                      child: Text('Google Books'),
                    ),
                  ],
                  onChanged: (v) => setState(() {
                    _provider = v!;
                    _results = _run();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _results == null
                  ? const SizedBox.shrink()
                  : FutureBuilder<List<MetadataResult>>(
                      future: _results,
                      builder: (context, snap) {
                        if (snap.hasError) return ErrorView(snap.error!);
                        if (!snap.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        if (snap.data!.isEmpty) return EmptyView(l.noResults);
                        return ListView(
                          children: [
                            for (final r in snap.data!)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(r.title),
                                subtitle: Text(
                                  [
                                    r.authors.join(', '),
                                    ?r.published,
                                    ?r.isbn,
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  style: TextStyle(color: skin.muted),
                                ),
                                trailing: r.coverUrl != null
                                    ? Icon(
                                        Icons.image_outlined,
                                        color: skin.accent,
                                      )
                                    : null,
                                onTap: () => Navigator.pop(context, r),
                              ),
                          ],
                        );
                      },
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
