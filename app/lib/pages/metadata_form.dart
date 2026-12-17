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

  Future<void> _search() async {
    final result = await searchMetadataDialog(
      context,
      '${_title.text} ${_split(_authors.text).firstOrNull ?? ''}'.trim(),
    );
    if (result == null || !mounted) return;
    final current = {
      'title': _title.text,
      'authors': _authors.text,
      'description': _description.text,
      'published': _published.text,
      'isbn': _isbn.text,
      'language': _language.text,
      'cover': widget.book.hasCover ? 'x' : '',
    };
    final take = await applyMetadataSheet(context, result, current, _locked);
    if (take == null) return;
    setState(() {
      if (take.contains('title')) _title.text = result.title;
      if (take.contains('authors')) _authors.text = result.authors.join(', ');
      if (take.contains('description'))
        _description.text = result.description ?? '';
      if (take.contains('published')) _published.text = result.published ?? '';
      if (take.contains('isbn')) _isbn.text = result.isbn ?? '';
      if (take.contains('language')) _language.text = result.language ?? '';
      if (take.contains('cover')) _coverUrl = result.coverUrl;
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
  List<String> _providers = const ['open_library', 'google'];
  Future<List<MetadataResult>>? _results;

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) _results = _run();
    context.repo.metadataProviders().then((list) {
      final usable = [
        for (final (id, ok) in list)
          if (ok) id,
      ];
      if (!mounted || usable.isEmpty) return;
      setState(() {
        _providers = usable;
        if (!usable.contains(_provider)) {
          _provider = usable.first;
          if (_results != null) _results = _run();
        }
      });
    }, onError: (_) {});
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
                  items: [
                    for (final p in _providers)
                      DropdownMenuItem(value: p, child: Text(providerName(p))),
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
                                leading: SizedBox(
                                  width: 44,
                                  height: 64,
                                  child: r.coverUrl == null
                                      ? Icon(
                                          Icons.image_not_supported_outlined,
                                          color: skin.muted,
                                        )
                                      : ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          child: Image.network(
                                            r.coverUrl!,
                                            fit: BoxFit.cover,
                                            // Im Browser als <img>: fremde Bildserver erlauben oft kein CORS
                                            webHtmlElementStrategy:
                                                WebHtmlElementStrategy.prefer,
                                            errorBuilder: (_, _, _) => Icon(
                                              Icons.broken_image_outlined,
                                              color: skin.muted,
                                            ),
                                          ),
                                        ),
                                ),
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

String providerName(String id) => switch (id) {
  'open_library' => 'Open Library',
  'google' => 'Google Books',
  'hardcover' => 'Hardcover',
  'comic_vine' => 'Comic Vine',
  _ => id,
};

/// Welche Angaben des Treffers übernommen werden. Vorauswahl: nur leere Felder
/// („Fehlende übernehmen“) oder alle; gesperrte Felder bleiben aus.
Future<Set<String>?> applyMetadataSheet(
  BuildContext context,
  MetadataResult r,
  Map<String, String> current,
  Set<String> locked,
) {
  final l = context.l;
  final offered = <String, String?>{
    'title': r.title,
    'authors': r.authors.isEmpty ? null : r.authors.join(', '),
    'description': r.description,
    'published': r.published,
    'isbn': r.isbn,
    'language': r.language,
    'cover': r.coverUrl,
  };
  final labels = {
    'title': l.title,
    'authors': l.authors,
    'description': l.description,
    'published': l.published,
    'isbn': l.isbn,
    'language': l.language,
    'cover': l.cover,
  };
  Set<String> pick({required bool onlyMissing}) => {
    for (final e in offered.entries)
      if (e.value != null &&
          !locked.contains(e.key) &&
          (!onlyMissing || (current[e.key]?.trim().isEmpty ?? true)))
        e.key,
  };
  var chosen = pick(onlyMissing: false);
  return showDialog<Set<String>>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setDialog) => AlertDialog(
        title: Text(l.applyMetadata),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    TextButton(
                      onPressed: () =>
                          setDialog(() => chosen = pick(onlyMissing: false)),
                      child: Text(l.applyAll),
                    ),
                    TextButton(
                      onPressed: () =>
                          setDialog(() => chosen = pick(onlyMissing: true)),
                      child: Text(l.applyMissing),
                    ),
                  ],
                ),
                for (final e in offered.entries)
                  if (e.value != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: chosen.contains(e.key),
                      onChanged: locked.contains(e.key)
                          ? null
                          : (on) => setDialog(
                              () => on == true
                                  ? chosen.add(e.key)
                                  : chosen.remove(e.key),
                            ),
                      title: Text(labels[e.key]!),
                      subtitle: e.key == 'cover'
                          ? SizedBox(
                              height: 90,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Image.network(
                                  e.value!,
                                  webHtmlElementStrategy:
                                      WebHtmlElementStrategy.prefer,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            )
                          : Text(
                              locked.contains(e.key) ? l.fieldLocked : e.value!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, chosen),
            child: Text(l.apply),
          ),
        ],
      ),
    ),
  );
}
