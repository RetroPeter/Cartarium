import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../pages/book_page.dart' show FactRow, bookFacts;
import '../theme/skin.dart';
import 'reader_prefs.dart';

/// Farben für Markierungen (Gelb zuerst)
const highlightColors = ['#FACC15', '#4ADE80', '#38BDF8', '#F472B6', '#FB923C'];

Color _color(String hex) =>
    Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));

// ---- Über dieses Buch ----

/// Eckdaten und Beschreibung, ohne den Leser zu verlassen
Future<void> showBookInfoSheet(BuildContext context, BookDetail book) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) {
        final l = sheet.l;
        final skin = sheet.skin;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          builder: (_, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text(book.title, style: Theme.of(sheet).textTheme.titleLarge),
              if (book.authors.isNotEmpty)
                Text(book.authorLine, style: TextStyle(color: skin.muted)),
              if (book.series.isNotEmpty)
                Text(
                  book.series.map((s) => s.label).join(' · '),
                  style: TextStyle(color: skin.muted),
                ),
              const SizedBox(height: 12),
              for (final (label, value) in bookFacts(l, book))
                FactRow(label, value),
              if (book.tags.isNotEmpty) FactRow(l.tags, book.tags.join(', ')),
              if (book.description != null) ...[
                const SizedBox(height: 16),
                SelectableText(book.description!),
              ],
            ],
          ),
        );
      },
    );

// ---- Inhaltsverzeichnis ----

class TocItem {
  TocItem(Map<String, Object?> j)
    : label = j['label'] as String? ?? '',
      href = j['href'] as String?,
      children = [
        for (final c in j['subitems'] as List? ?? const [])
          TocItem((c as Map).cast()),
      ];

  final String label;
  final String? href;
  final List<TocItem> children;
}

Iterable<(TocItem, int)> _flatten(List<TocItem> items, int depth) sync* {
  for (final i in items) {
    yield (i, depth);
    yield* _flatten(i.children, depth + 1);
  }
}

Future<void> showTocSheet(
  BuildContext context,
  List<TocItem> toc,
  String? current,
  ValueChanged<String> onOpen,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (sheet) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.6,
    builder: (_, scroll) => ListView(
      controller: scroll,
      children: [
        for (final (item, depth) in _flatten(toc, 0))
          ListTile(
            contentPadding: EdgeInsets.only(left: 16.0 + depth * 18, right: 16),
            title: Text(item.label),
            selected: item.label == current,
            onTap: item.href == null
                ? null
                : () {
                    Navigator.pop(sheet);
                    onOpen(item.href!);
                  },
          ),
      ],
    ),
  ),
);

// ---- Suche im Buch ----

class SearchHit {
  SearchHit(this.chapter, Map<String, Object?> j)
    : cfi = j['cfi'] as String,
      pre = j['pre'] as String? ?? '',
      match = j['match'] as String? ?? '',
      post = j['post'] as String? ?? '';

  final String chapter;
  final String cfi;
  final String pre;
  final String match;
  final String post;
}

/// Treffer der laufenden Suche; der Leser liefert sie nach und nach.
class ReaderSearch extends ChangeNotifier {
  String query = '';
  final hits = <SearchHit>[];
  double? running; // Fortschritt 0–1, `null` = fertig

  void start(String q) {
    query = q;
    hits.clear();
    running = 0;
    notifyListeners();
  }

  void add(Map<String, Object?> m) {
    final chapter = m['label'] as String? ?? '';
    for (final i in m['items'] as List? ?? const [])
      hits.add(SearchHit(chapter, (i as Map).cast()));
    notifyListeners();
  }

  void progress(double p) {
    running = p;
    notifyListeners();
  }

  void done() {
    running = null;
    notifyListeners();
  }
}

Future<void> showSearchSheet(
  BuildContext context,
  ReaderSearch search, {
  required ValueChanged<String> onSearch,
  required ValueChanged<String> onOpen,
}) {
  final controller = TextEditingController(text: search.query);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final l = sheet.l;
      final skin = sheet.skin;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, scroll) => ListenableBuilder(
          listenable: search,
          builder: (context, _) => ListView(
            controller: scroll,
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: controller,
                autofocus: search.query.isEmpty,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.searchInBook,
                  prefixIcon: const Icon(Icons.search),
                ),
                onSubmitted: (q) {
                  if (q.trim().isNotEmpty) onSearch(q.trim());
                },
              ),
              if (search.running != null)
                LinearProgressIndicator(value: search.running),
              if (search.running == null && search.query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    l.searchHits(search.hits.length),
                    style: TextStyle(color: skin.muted, fontSize: 12),
                  ),
                ),
              for (final hit in search.hits)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: hit.pre),
                        TextSpan(
                          text: hit.match,
                          style: TextStyle(
                            color: skin.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(text: hit.post),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: hit.chapter.isEmpty ? null : Text(hit.chapter),
                  onTap: () {
                    Navigator.pop(sheet);
                    onOpen(hit.cfi);
                  },
                ),
            ],
          ),
        ),
      );
    },
  ).whenComplete(controller.dispose);
}

// ---- Lesezeichen, Markierungen, Notizen ----

Future<void> showNotesSheet(
  BuildContext context,
  List<Annotation> annotations, {
  required ValueChanged<Annotation> onOpen,
  required Future<void> Function(Annotation) onEdit,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (sheet) {
    final l = sheet.l;
    final skin = sheet.skin;
    final bookmarks = annotations
        .where((a) => a.kind == AnnotationKind.bookmark)
        .toList();
    final marks = annotations
        .where((a) => a.kind != AnnotationKind.bookmark)
        .toList();
    Widget tile(Annotation a) => ListTile(
      leading: a.kind == AnnotationKind.bookmark
          ? Icon(Icons.bookmark, color: skin.accent)
          : Icon(
              a.kind == AnnotationKind.note
                  ? Icons.sticky_note_2
                  : Icons.border_color,
              color: _color(a.color ?? highlightColors.first),
            ),
      title: Text(a.text ?? '', maxLines: 3, overflow: TextOverflow.ellipsis),
      subtitle: a.note == null || a.note!.isEmpty ? null : Text(a.note!),
      trailing: a.kind == AnnotationKind.bookmark
          ? null
          : IconButton(
              tooltip: l.edit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                Navigator.pop(sheet);
                onEdit(a);
              },
            ),
      onTap: () {
        Navigator.pop(sheet);
        onOpen(a);
      },
    );
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          if (annotations.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l.noNotesYet,
                textAlign: TextAlign.center,
                style: TextStyle(color: skin.muted),
              ),
            ),
          if (bookmarks.isNotEmpty) ...[
            _SheetHeading(l.bookmarks),
            for (final a in bookmarks) tile(a),
          ],
          if (marks.isNotEmpty) ...[
            _SheetHeading(l.highlightsAndNotes),
            for (final a in marks) tile(a),
          ],
        ],
      ),
    );
  },
);

class _SheetHeading extends StatelessWidget {
  const _SheetHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: 'Cinzel',
        fontSize: 12,
        letterSpacing: 1.4,
        color: context.skin.accent,
      ),
    ),
  );
}

sealed class AnnotationResult {}

class AnnotationDeleted extends AnnotationResult {}

class AnnotationChanged extends AnnotationResult {
  AnnotationChanged(this.note, this.color);
  final String? note;
  final String? color;
}

/// Markierung oder Notiz ansehen, Farbe und Notiz ändern oder löschen
Future<AnnotationResult?> editAnnotationSheet(
  BuildContext context,
  Annotation a,
) {
  final note = TextEditingController(text: a.note ?? '');
  var color = a.color ?? highlightColors.first;
  return showModalBottomSheet<AnnotationResult>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final l = sheet.l;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(sheet).bottom,
        ),
        child: StatefulBuilder(
          builder: (sheet, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((a.text ?? '').isNotEmpty)
                Text(
                  '„${a.text}“',
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  for (final c in highlightColors)
                    Semantics(
                      selected: c == color,
                      button: true,
                      label: c,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => color = c),
                        child: CircleAvatar(
                          radius: 14,
                          backgroundColor: _color(c),
                          child: c == color
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Colors.black,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                minLines: 2,
                maxLines: 6,
                decoration: InputDecoration(labelText: l.note),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton.icon(
                    icon: Icon(Icons.delete_outline, color: Skin.danger),
                    label: Text(l.delete, style: TextStyle(color: Skin.danger)),
                    onPressed: () => Navigator.pop(sheet, AnnotationDeleted()),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(
                      sheet,
                      AnnotationChanged(note.text.trim(), color),
                    ),
                    child: Text(l.save),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  ).whenComplete(note.dispose);
}

/// Notiz zu einer neuen Markierung; `null` = abgebrochen
Future<String?> promptNote(BuildContext context, String initial) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(dialog.l.addNote),
      content: TextField(
        controller: controller,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, controller.text.trim()),
          child: Text(dialog.l.save),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

// ---- Einstellungen ----

/// Welche Gruppen das Blatt zeigt: im Leser die zum Buch passenden, im Profil alle.
enum ReaderKind { text, pdf, comic }

Future<void> showReaderSettings(
  BuildContext context, {
  required ReaderPrefs prefs,
  required Set<ReaderKind> kinds,
  required ValueChanged<ReaderPrefs> onChanged,
  List<ReaderFontFile> fonts = const [],
  bool? perBook,
  ValueChanged<bool>? onPerBook,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: kinds.contains(ReaderKind.text) ? 0.75 : 0.45,
    builder: (_, scroll) => ReaderSettingsPanel(
      prefs: prefs,
      kinds: kinds,
      fonts: fonts,
      onChanged: onChanged,
      perBook: perBook,
      onPerBook: onPerBook,
      scroll: scroll,
    ),
  ),
);

/// Inhalt der Lese-Einstellungen: im Leser als Blatt, in den Einstellungen als Seite.
class ReaderSettingsPanel extends StatefulWidget {
  const ReaderSettingsPanel({
    super.key,
    required this.prefs,
    required this.kinds,
    required this.onChanged,
    this.fonts = const [],
    this.perBook,
    this.onPerBook,
    this.scroll,
  });

  final ReaderPrefs prefs;
  final Set<ReaderKind> kinds;
  final ValueChanged<ReaderPrefs> onChanged;
  final List<ReaderFontFile> fonts;
  final bool? perBook;
  final ValueChanged<bool>? onPerBook;
  final ScrollController? scroll;

  @override
  State<ReaderSettingsPanel> createState() => _ReaderSettingsPanelState();
}

class _ReaderSettingsPanelState extends State<ReaderSettingsPanel> {
  late var p = widget.prefs;
  late var own = widget.perBook;

  @override
  Widget build(BuildContext context) {
    final kinds = widget.kinds;
    final fonts = widget.fonts;
    final onPerBook = widget.onPerBook;
    final text = kinds.contains(ReaderKind.text);
    final fixed =
        kinds.contains(ReaderKind.pdf) || kinds.contains(ReaderKind.comic);
    final sheet = context;
    final l = sheet.l;
    final skin = sheet.skin;
    void set(ReaderPrefs next) {
      setState(() => p = next);
      widget.onChanged(next);
    }

    Widget row(String label, Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: skin.muted, fontSize: 12)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );

    Widget choice<T>(
      List<(T, String)> options,
      T selected,
      ValueChanged<T> pick,
    ) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            onSelected: (_) => pick(value),
          ),
      ],
    );

    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (own != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.readerPerBook),
            subtitle: Text(own! ? l.readerPerBookOn : l.readerPerBookOff),
            value: own!,
            onChanged: (v) {
              setState(() => own = v);
              onPerBook?.call(v);
            },
          ),
        row(
          l.pageTurn,
          choice(
            [
              (PageTurn.both, l.pageTurnBoth),
              (PageTurn.tap, l.pageTurnTap),
              (PageTurn.swipe, l.pageTurnSwipe),
            ],
            p.pageTurn,
            (v) => set(p.copyWith(pageTurn: v)),
          ),
        ),
        if (fixed) ...[
          row(
            l.zoomLabel,
            choice(
              [
                (FixedZoom.fitPage, l.zoomFitPage),
                (FixedZoom.fitWidth, l.zoomFitWidth),
                (FixedZoom.fitHeight, l.zoomFitHeight),
                (FixedZoom.z50, '50 %'),
                (FixedZoom.z75, '75 %'),
                (FixedZoom.z100, '100 %'),
                (FixedZoom.z150, '150 %'),
                (FixedZoom.z200, '200 %'),
              ],
              p.zoom,
              (v) => set(p.copyWith(zoom: v)),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.spreadLabel),
            subtitle: Text(l.spreadHint),
            value: p.spread,
            onChanged: (v) => set(p.copyWith(spread: v)),
          ),
          if (p.spread)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.spreadCover),
              subtitle: Text(l.spreadCoverHint),
              value: p.spreadCover,
              onChanged: (v) => set(p.copyWith(spreadCover: v)),
            ),
        ],
        if (kinds.contains(ReaderKind.pdf))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.pdfStripLabel),
            subtitle: Text(l.pdfStripHint),
            value: p.pdfStrip,
            onChanged: (v) => set(p.copyWith(pdfStrip: v)),
          ),
        if (kinds.contains(ReaderKind.comic)) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.stripLabel),
            subtitle: Text(l.stripHint),
            value: p.strip,
            onChanged: (v) => set(p.copyWith(strip: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.rtlLabel),
            subtitle: Text(l.rtlHint),
            value: p.rtl,
            onChanged: (v) => set(p.copyWith(rtl: v)),
          ),
          row(
            l.slideshowInterval,
            choice(
              [for (final s in ReaderPrefs.slideshowChoices) (s, '$s s')],
              p.slideshowSeconds,
              (v) => set(p.copyWith(slideshowSeconds: v)),
            ),
          ),
        ],
        if (text) ...[
          row(
            l.readerTheme,
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in ReaderTheme.values)
                  _ThemeSwatch(
                    theme: t,
                    label: _themeLabel(l, t),
                    selected: p.theme == t,
                    onTap: () => set(p.copyWith(theme: t)),
                  ),
              ],
            ),
          ),
          row(
            l.layout,
            choice(
              [(false, l.layoutPages), (true, l.layoutScroll)],
              p.scrolled,
              (v) => set(p.copyWith(scrolled: v)),
            ),
          ),
          row(
            '${l.fontSizeLabel}: ${p.fontSize} %',
            Slider(
              value: p.fontSize.toDouble(),
              min: 70,
              max: 200,
              divisions: 13,
              onChanged: (v) => set(p.copyWith(fontSize: v.round())),
            ),
          ),
          row(
            l.fontLabel,
            // Eingebaute Schriften und eigene, hochgeladene in einer Auswahl
            choice<Object>(
              [
                (ReaderFont.book, l.fontBook),
                (ReaderFont.serif, l.fontSerif),
                (ReaderFont.sans, l.fontSans),
                for (final f in fonts) (f.id, f.name),
              ],
              p.customFont ?? p.font,
              (v) => set(
                v is ReaderFont
                    ? p.copyWith(font: v)
                    : p.copyWith(customFont: v as int),
              ),
            ),
          ),
          row(
            '${l.lineHeightLabel}: ${p.lineHeight.toStringAsFixed(1)}',
            Slider(
              value: p.lineHeight,
              min: 1.0,
              max: 2.2,
              divisions: 12,
              onChanged: (v) =>
                  set(p.copyWith(lineHeight: (v * 10).roundToDouble() / 10)),
            ),
          ),
          row(
            l.pageWidth,
            choice(
              [
                (ReaderWidth.narrow, l.widthNarrow),
                (ReaderWidth.medium, l.widthMedium),
                (ReaderWidth.wide, l.widthWide),
              ],
              p.width,
              (v) => set(p.copyWith(width: v)),
            ),
          ),
          row(
            l.columnsLabel,
            choice(
              [
                for (final n in const [1, 2, 3]) (n, '$n'),
              ],
              p.columns,
              (v) => set(p.copyWith(columns: v)),
            ),
          ),
          if (p.columns > 1)
            row(
              l.columnGap,
              choice(
                [
                  (ColumnGap.narrow, l.gapNarrow),
                  (ColumnGap.medium, l.gapMedium),
                  (ColumnGap.wide, l.gapWide),
                ],
                p.gap,
                (v) => set(p.copyWith(gap: v)),
              ),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.justify),
            value: p.justify,
            onChanged: (v) => set(p.copyWith(justify: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.hyphenate),
            value: p.hyphenate,
            onChanged: (v) => set(p.copyWith(hyphenate: v)),
          ),
        ],
      ],
    );
  }
}

String _themeLabel(L l, ReaderTheme t) => switch (t) {
  ReaderTheme.app => l.themeApp,
  ReaderTheme.light => l.themeLight,
  ReaderTheme.sepia => l.themeSepia,
  ReaderTheme.gray => l.themeGray,
  ReaderTheme.dark => l.themeDark,
  ReaderTheme.black => l.themeBlack,
};

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ReaderTheme theme;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final bg = theme.background ?? skin.background;
    final fg = theme.foreground ?? skin.body;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 72,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? skin.accent : skin.line,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text('Aa', style: TextStyle(color: fg, fontSize: 18)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: fg, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}
