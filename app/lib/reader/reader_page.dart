import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../offline/offline_store.dart';
import '../pages/book_page.dart' show formatBytes;
import '../pages/shell.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'local_reader.dart';
import 'reader_frame.dart';
import 'reader_prefs.dart';
import 'reader_sheets.dart';

/// Formate, die der Leser (foliate-js mit pdf.js) öffnet
const readableFormats = {
  'epub',
  'pdf',
  'cbz',
  'fb2',
  'fbz',
  'mobi',
  'azw3',
  'azw',
};

BookFile? readableFile(BookDetail book) =>
    book.files.where((f) => readableFormats.contains(f.format)).firstOrNull;

/// Öffnet den Leser im Vollbild. [peek] = Reinschauen ohne Fortschritt.
Future<void> openReader(
  BuildContext context,
  BookDetail book, {
  bool peek = false,
}) {
  final file = readableFile(book);
  if (file == null) {
    showMessage(context, context.l.readerNoFile);
    return Future.value();
  }
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => ReaderPage(book: book, file: file, peek: peek),
    ),
  );
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.book,
    required this.file,
    this.peek = false,
  });

  final BookDetail book;
  final BookFile file;
  final bool peek;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  ReaderChannel? _channel;
  final _started = DateTime.now();
  // Für dispose(): dort ist der Kontext nicht mehr nutzbar
  late final _repo = context.repo;
  late final _store = context.offline;
  late final _cache = context.app.session.cache;
  late final _settings = context.app.settings;
  late final Progress? _startProgress =
      _store?.progressOf(widget.book) ?? widget.book.progress;
  late final double _startPercent = _startProgress?.percent ?? 0;
  late ReaderPrefs _prefs = _settings.readerPrefsFor(widget.book.id);
  late bool _ownPrefs = _settings.bookPrefs(widget.book.id) != null;
  List<ReaderFontFile> _fonts = const [];
  final _sentFonts = <int>{};
  // In der App kommt der Leser vom Gerät selbst, damit er auch offline läuft
  LocalReader? _local;
  bool _frameReady = kIsWeb;
  bool _loaded = false;
  // Ladefortschritt der Datei, solange sie noch nicht ganz da ist
  ({int received, int total})? _download;
  // PDF und Comics haben feste Seiten: keine Schrift- und Layout-Einstellungen
  bool _fixed = false;
  bool _chrome = true;
  String? _error;
  List<TocItem> _toc = const [];
  double _percent = 0;
  double? _drag;
  String? _locator;
  String? _chapter;
  Timer? _save;
  List<Annotation> _annotations = const [];
  ({String cfi, String text})? _selection;
  final _search = ReaderSearch();

  /// Diashow (Comics): blättert nach den eingestellten Sekunden weiter
  Timer? _slideshow;

  // Das Inhaltsverzeichnis eines Comics besteht nur aus Bilddateinamen
  bool get _isComic => widget.file.format == 'cbz';
  // Lesezeichen und Markierungen gehören zum Konto; beim Reinschauen bleibt nichts zurück
  bool get _notes => !widget.peek;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    _systemBars(show: false);
    if (!kIsWeb) unawaited(_startLocal());
    unawaited(
      _repo.fonts().then((f) {
        if (mounted) setState(() => _fonts = f);
      }, onError: (_) {}),
    );
  }

  Future<void> _startLocal() async {
    final local = (await LocalReader.start())!
      ..source = (id, position) async {
        final format = widget.file.format;
        final f =
            _store?.file(id, widget.file) ??
            await _cache?.get(id, position, format);
        if (f != null && await f.exists())
          return BookData(f.openRead(), await f.length());
        final (data, length) = await _repo.fileStream(id, position);
        final cache = _cache;
        final limit = _settings.cacheMb * 1024 * 1024;
        return BookData(
          cache == null || limit == 0
              ? data
              : cache.keep(
                  id,
                  position,
                  format,
                  data,
                  length,
                  limitBytes: limit,
                ),
          length,
        );
      };
    local.pageSource = (id, number) async {
      final cached = await _cache?.page(id, number);
      if (cached != null) return cached;
      final bytes = await _repo.comicPage(id, number);
      final limit = _settings.cacheMb * 1024 * 1024;
      if (limit > 0)
        unawaited(
          _cache
              ?.keepPage(id, number, bytes, limitBytes: limit)
              .catchError((_) {}),
        );
      return bytes;
    };
    if (mounted)
      setState(() {
        _local = local;
        _frameReady = true;
      });
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable().catchError((_) {}));
    _slideshow?.cancel();
    _systemBars(show: true);
    _local
      ?..source = null
      ..pageSource = null;
    _search.dispose();
    if (!widget.peek) {
      if (_save?.isActive ?? false) {
        _save!.cancel();
        _saveNow();
      }
      final length = DateTime.now().difference(_started);
      // Kurzes Aufschlagen ist keine Lesesitzung
      if (_loaded && length.inSeconds >= 60)
        unawaited(
          storeSession(
            _store,
            _repo,
            widget.book.id,
            _started,
            length,
            _startPercent,
            _percent,
          ).catchError((_) {}),
        );
    }
    super.dispose();
  }

  // ---- Nachrichten vom Leser ----

  Future<void> _onMessage(Map<String, Object?> m) async {
    switch (m['type']) {
      case 'ready':
        await _open();
      case 'download':
        setState(
          () => _download = (
            received: (m['received'] as num).toInt(),
            total: (m['total'] as num).toInt(),
          ),
        );
      case 'loaded':
        unawaited(_sendFont(_prefs.customFont));
        setState(() {
          _loaded = true;
          _fixed = m['fixedLayout'] == true;
          _chrome = _wide;
          _systemBars(show: _chrome);
          _toc = [
            for (final t in m['toc'] as List? ?? const [])
              TocItem((t as Map).cast()),
          ];
        });
      case 'relocate':
        setState(() {
          _percent = ((m['fraction'] as num?) ?? 0).toDouble() * 100;
          _locator = m['locator'] as String?;
          _chapter = _isComic ? null : m['chapter'] as String?;
        });
        if (!widget.peek) {
          _save?.cancel();
          _save = Timer(const Duration(seconds: 2), _saveNow);
        }
      case 'tap':
        if (!_wide) {
          setState(() => _chrome = !_chrome);
          _systemBars(show: _chrome);
        }
      case 'end':
        _stopSlideshow();
      case 'selection':
        final cfi = m['cfi'] as String?;
        setState(
          () => _selection = cfi == null
              ? null
              : (cfi: cfi, text: m['text'] as String? ?? ''),
        );
      case 'annotation':
        final a = _annotations.where((a) => a.id == m['id']).firstOrNull;
        if (a != null) await _editAnnotation(a);
      case 'search-results':
        _search.add(m);
      case 'search-progress':
        _search.progress((m['progress'] as num).toDouble());
      case 'search-done':
        _search.done();
      case 'error':
        setState(() => _error = context.l.readerFailed);
    }
  }

  Future<void> _open() async {
    try {
      final local = _local;
      // Offline gibt es keine Markierungen: dann liest man ohne
      if (_notes)
        _annotations = await _repo
            .annotations(widget.book.id)
            .catchError((_) => <Annotation>[]);
      // Der lokale Server holt die Datei selbst; im Browser braucht der Abruf das Token
      final token = local == null ? await _repo.freshToken() : null;
      final pages = await _comicPages(local);
      if (!mounted) return;
      _channel?.send('open', {
        'url':
            local?.bookUrl(widget.book.id, widget.file.position) ??
            _repo.fileUrl(widget.book.id, widget.file.position),
        'token': token,
        'name': 'book.${widget.file.format}',
        'pages': pages,
        'locator': widget.peek ? null : _startProgress?.locator,
        'style': _prefs.toStyle(context.skin),
        'annotations': _highlights,
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    }
  }

  /// Comics, die noch nicht auf dem Gerät liegen, kommen Seite für Seite: die erste
  /// ist sofort da. Gespeicherte oder schon ganz geladene Comics öffnen als Datei.
  Future<Map<String, Object?>?> _comicPages(LocalReader? local) async {
    final count = widget.book.pageCount ?? 0;
    final file = widget.file;
    if (!_isComic || file.position != 0 || count == 0) return null;
    if (local != null &&
        (_store?.file(widget.book.id, file) != null ||
            await _cache?.get(widget.book.id, 0, file.format) != null))
      return null;
    return {
      'count': count,
      'url':
          local?.comicPagesUrl(widget.book.id) ??
          _repo.comicPagesUrl(widget.book.id),
    };
  }

  List<Map<String, Object?>> get _highlights => [
    for (final a in _annotations)
      if (a.kind != AnnotationKind.bookmark)
        {
          'id': a.id,
          'cfi': a.locator,
          'color': a.color ?? highlightColors.first,
        },
  ];

  void _saveNow() => unawaited(
    storeProgress(
      _store,
      _repo,
      widget.book.id,
      _percent,
      _locator,
      readAt: _settings.readAt,
    ).catchError((_) {}),
  );

  // ---- Einstellungen ----

  /// Eigene Schrift einmal an den Leser geben; ohne Netz bleibt die Standardschrift
  Future<void> _sendFont(int? id) async {
    if (id == null || !_sentFonts.add(id)) return;
    try {
      final bytes = await _repo.fontBytes(id);
      _channel?.send('font', {'id': id, 'data': base64Encode(bytes)});
    } catch (_) {
      _sentFonts.remove(id);
    }
  }

  /// Statusleiste und Navigationsleiste des Systems nur mit den eigenen Leisten zeigen
  void _systemBars({required bool show}) {
    if (kIsWeb) return;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        show ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ).catchError((_) {}),
    );
  }

  void _toggleSlideshow() =>
      _slideshow == null ? _nextSlide() : _stopSlideshow();

  /// Jede Seite neu stellen: eine geänderte Dauer gilt ab der nächsten Seite
  void _nextSlide() {
    setState(
      () => _slideshow = Timer(Duration(seconds: _prefs.slideshowSeconds), () {
        _channel?.send('forward');
        if (mounted && _slideshow != null) _nextSlide();
      }),
    );
  }

  void _stopSlideshow() {
    _slideshow?.cancel();
    if (mounted) setState(() => _slideshow = null);
  }

  void _copySelection() {
    final text = _selection?.text ?? '';
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    _clearSelection();
    showMessage(context, context.l.copied);
  }

  void _searchSelection() {
    final query = _selection?.text.trim() ?? '';
    _clearSelection();
    if (query.isEmpty) return;
    _search.start(query);
    _channel?.send('search', {'query': query});
    _openSearch();
  }

  void _clearSelection() {
    _channel?.send('deselect');
    setState(() => _selection = null);
  }

  Future<void> _openSearch() => showSearchSheet(
    context,
    _search,
    onSearch: (q) {
      _search.start(q);
      _channel?.send('search', {'query': q});
    },
    onOpen: (cfi) => _channel?.send('goTo', {'target': cfi}),
  );

  void _setPrefs(ReaderPrefs prefs) {
    unawaited(_sendFont(prefs.customFont));
    setState(() => _prefs = prefs);
    unawaited(
      _settings.setReaderPrefs(prefs, book: _ownPrefs ? widget.book.id : null),
    );
    _channel?.send('style', prefs.toStyle(context.skin));
  }

  /// Eigene Einstellungen für dieses Buch an oder aus; aus heißt: wieder die allgemeinen
  void _setOwnPrefs(bool own) {
    _ownPrefs = own;
    if (own) {
      unawaited(_settings.setReaderPrefs(_prefs, book: widget.book.id));
    } else {
      unawaited(_settings.clearBookPrefs(widget.book.id));
      setState(() => _prefs = _settings.readerPrefs);
      _channel?.send('style', _prefs.toStyle(context.skin));
    }
  }

  Set<ReaderKind> get _kinds => switch (widget.file.format) {
    'pdf' => {ReaderKind.pdf},
    'cbz' || 'cbr' || 'cb7' || 'cbt' => {ReaderKind.comic},
    _ when _fixed => {ReaderKind.pdf},
    _ => {ReaderKind.text},
  };

  // ---- Lesezeichen, Markierungen, Notizen ----

  Annotation? get _bookmarkHere => _annotations
      .where((a) => a.kind == AnnotationKind.bookmark && a.locator == _locator)
      .firstOrNull;

  Future<void> _toggleBookmark() async {
    final here = _bookmarkHere;
    final locator = _locator;
    if (locator == null) return;
    await run(context, () async {
      if (here != null) {
        await _repo.deleteAnnotation(here.id);
        _annotations = [..._annotations]..remove(here);
      } else {
        final label = [?_chapter, '${_percent.round()} %'].join(' · ');
        _annotations = [
          ..._annotations,
          await _repo.addAnnotation(
            widget.book.id,
            AnnotationKind.bookmark,
            locator,
            text: label,
          ),
        ];
      }
    });
    if (mounted) setState(() {});
  }

  Future<void> _highlight({bool withNote = false}) async {
    final sel = _selection;
    if (sel == null) return;
    final note = withNote ? await promptNote(context, '') : null;
    if (withNote && note == null) return;
    if (!mounted) return;
    await run(context, () async {
      final a = await _repo.addAnnotation(
        widget.book.id,
        note == null ? AnnotationKind.highlight : AnnotationKind.note,
        sel.cfi,
        text: sel.text,
        note: note,
        color: highlightColors.first,
      );
      _annotations = [..._annotations, a];
    });
    _channel?.send('deselect');
    _syncHighlights();
  }

  void _syncHighlights() {
    if (!mounted) return;
    setState(() => _selection = null);
    _channel?.send('annotations', {'list': _highlights});
  }

  Future<void> _editAnnotation(Annotation a) async {
    final result = await editAnnotationSheet(context, a);
    if (!mounted || result == null) return;
    await run(context, () async {
      switch (result) {
        case AnnotationDeleted():
          await _repo.deleteAnnotation(a.id);
          _annotations = [..._annotations]..remove(a);
        case AnnotationChanged(:final note, :final color):
          final updated = await _repo.updateAnnotation(
            a.id,
            note: note,
            color: color,
          );
          _annotations = [
            for (final x in _annotations) x.id == a.id ? updated : x,
          ];
      }
    });
    _syncHighlights();
  }

  // ---- Aufbau ----

  bool get _wide => MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final background = _prefs.background(skin);
    final frame = _frameReady
        ? readerFrame(
            url: _local?.pageUrl ?? _repo.readerUrl,
            onCreated: (c) => _channel = c,
            onMessage: _onMessage,
          )
        : const SizedBox.shrink();
    final page = Stack(
      children: [
        Positioned.fill(child: frame),
        if (_error != null)
          Positioned.fill(
            child: ColoredBox(
              color: background,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: skin.body),
                  ),
                ),
              ),
            ),
          )
        else if (!_loaded) ...[
          const Positioned.fill(
            child: IgnorePointer(
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          if (_download case final d?)
            Positioned(
              left: 0,
              right: 0,
              bottom: 48,
              child: _DownloadBar(received: d.received, total: d.total),
            ),
        ],
        // Am großen Bildschirm sichtbare Pfeile zum Blättern
        if (_wide && _loaded) ...[
          _EdgeArrow(left: true, onTap: () => _channel?.send('prev')),
          _EdgeArrow(left: false, onTap: () => _channel?.send('next')),
        ],
        if (_selection != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: _wide || _chrome ? 12 : 24,
            child: Center(
              child: _SelectionBar(
                onHighlight: _notes ? _highlight : null,
                onNote: _notes ? () => _highlight(withNote: true) : null,
                onCopy: _copySelection,
                onSearch: _fixed ? null : _searchSelection,
                onClose: _clearSelection,
              ),
            ),
          ),
      ],
    );
    final showChrome = _chrome || _error != null || _wide;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _channel?.send('prev'),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _channel?.send('next'),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: background,
          body: _wide
              // Großer Bildschirm: Leisten fest über und unter der Seite
              ? Column(
                  children: [
                    _topBar(),
                    Expanded(child: page),
                    if (_loaded) _bottomBar(),
                  ],
                )
              // Handy: Seite ganz, Leisten auf Tippen in die Mitte
              : Stack(
                  children: [
                    Positioned.fill(child: SafeArea(child: page)),
                    if (showChrome) ...[
                      Positioned(top: 0, left: 0, right: 0, child: _topBar()),
                      if (_loaded)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _bottomBar(),
                        ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final l = context.l;
    final skin = context.skin;
    final bookmark = _bookmarkHere;
    return Material(
      color: skin.panel,
      elevation: _wide ? 0 : 2,
      child: SafeArea(
        bottom: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: skin.line)),
          ),
          child: Row(
            children: [
              const BackButton(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      widget.peek ? l.peekHint : (_chapter ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: skin.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (_loaded) ...[
                if (_toc.isNotEmpty && !_isComic)
                  IconButton(
                    tooltip: l.contents,
                    icon: const Icon(Icons.toc),
                    onPressed: () => showTocSheet(
                      context,
                      _toc,
                      _chapter,
                      (href) => _channel?.send('goTo', {'target': href}),
                    ),
                  ),
                if (!_fixed)
                  IconButton(
                    tooltip: l.searchInBook,
                    icon: const Icon(Icons.search),
                    onPressed: _openSearch,
                  ),
                if (_notes) ...[
                  IconButton(
                    tooltip: bookmark == null
                        ? l.addBookmark
                        : l.removeBookmark,
                    icon: Icon(
                      bookmark == null ? Icons.bookmark_border : Icons.bookmark,
                      color: bookmark == null ? null : skin.accent,
                    ),
                    onPressed: _toggleBookmark,
                  ),
                  IconButton(
                    tooltip: l.notesAndBookmarks,
                    icon: const Icon(Icons.sticky_note_2_outlined),
                    onPressed: () => showNotesSheet(
                      context,
                      _annotations,
                      onOpen: (a) =>
                          _channel?.send('goTo', {'target': a.locator}),
                      onEdit: _editAnnotation,
                    ),
                  ),
                ],
                if (_isComic)
                  IconButton(
                    tooltip: _slideshow == null
                        ? l.slideshowStart
                        : l.slideshowStop,
                    icon: Icon(
                      _slideshow == null
                          ? Icons.play_circle_outline
                          : Icons.pause_circle,
                      color: _slideshow == null ? null : skin.accent,
                    ),
                    onPressed: _toggleSlideshow,
                  ),
                IconButton(
                  tooltip: l.bookInfo,
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showBookInfoSheet(context, widget.book),
                ),
                IconButton(
                  tooltip: l.readerSettings,
                  icon: const Icon(Icons.text_fields),
                  onPressed: () => showReaderSettings(
                    context,
                    prefs: _prefs,
                    kinds: _kinds,
                    fonts: _fonts,
                    onChanged: _setPrefs,
                    perBook: _ownPrefs,
                    onPerBook: _setOwnPrefs,
                  ),
                ),
              ],
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final skin = context.skin;
    final value = (_drag ?? _percent / 100).clamp(0.0, 1.0);
    return Material(
      color: skin.panel,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: skin.line)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Slider(
                  value: value,
                  onChanged: (v) => setState(() => _drag = v),
                  onChangeEnd: (v) {
                    _channel?.send('goToFraction', {'fraction': v});
                    setState(() => _drag = null);
                  },
                ),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  '${(value * 100).round()} %',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: skin.muted,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EdgeArrow extends StatelessWidget {
  const _EdgeArrow({required this.left, required this.onTap});

  final bool left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Positioned(
      top: 0,
      bottom: 0,
      left: left ? 4 : null,
      right: left ? null : 4,
      child: Center(
        child: IconButton(
          tooltip: left ? l.previousPage : l.nextPage,
          iconSize: 32,
          color: context.skin.muted,
          icon: Icon(left ? Icons.chevron_left : Icons.chevron_right),
          onPressed: onTap,
        ),
      ),
    );
  }
}

/// Kleine Ladeleiste unten, wie beim ersten Öffnen eines großen Buches
class _DownloadBar extends StatelessWidget {
  const _DownloadBar({required this.received, required this.total});

  final int received;
  final int total;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Column(
      children: [
        SizedBox(
          width: 200,
          child: LinearProgressIndicator(
            value: total > 0 ? received / total : null,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          total > 0
              ? '${formatBytes(received)} / ${formatBytes(total)}'
              : formatBytes(received),
          style: TextStyle(color: context.skin.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.onHighlight,
    required this.onNote,
    required this.onCopy,
    required this.onSearch,
    required this.onClose,
  });

  /// Ohne Konto (Reinschauen) gibt es keine Markierungen
  final VoidCallback? onHighlight;
  final VoidCallback? onNote;
  final VoidCallback onCopy;

  /// Nur bei Büchern mit Textsuche
  final VoidCallback? onSearch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Material(
      color: skin.panel,
      elevation: 6,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onHighlight != null)
              IconButton(
                tooltip: l.highlight,
                icon: const Icon(Icons.border_color_outlined, size: 20),
                onPressed: onHighlight,
              ),
            if (onNote != null)
              IconButton(
                tooltip: l.addNote,
                icon: const Icon(Icons.edit_note),
                onPressed: onNote,
              ),
            IconButton(
              tooltip: l.copyText,
              icon: const Icon(Icons.copy, size: 20),
              onPressed: onCopy,
            ),
            if (onSearch != null)
              IconButton(
                tooltip: l.searchInBook,
                icon: const Icon(Icons.search),
                onPressed: onSearch,
              ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: const Icon(Icons.close, size: 18),
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}
