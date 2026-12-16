import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../offline/offline_store.dart';
import 'local_reader.dart';
import 'reader_frame.dart';

/// Formate, die der Leser (foliate-js mit pdf.js) öffnet
const readableFormats = {'epub', 'pdf', 'cbz'};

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

class _TocItem {
  _TocItem(Map<String, Object?> j)
    : label = j['label'] as String? ?? '',
      href = j['href'] as String?,
      children = [
        for (final c in j['subitems'] as List? ?? const [])
          _TocItem((c as Map).cast()),
      ];

  final String label;
  final String? href;
  final List<_TocItem> children;
}

class _ReaderPageState extends State<ReaderPage> {
  ReaderChannel? _channel;
  final _started = DateTime.now();
  // Für dispose(): dort ist der Kontext nicht mehr nutzbar
  late final _repo = context.repo;
  late final _store = context.offline;
  late final Progress? _startProgress =
      _store?.progressOf(widget.book) ?? widget.book.progress;
  late final double _startPercent = _startProgress?.percent ?? 0;
  // In der App kommt der Leser vom Gerät selbst, damit er auch offline läuft
  LocalReader? _local;
  bool _frameReady = kIsWeb;
  bool _loaded = false;
  // PDF und Comics haben feste Seiten: keine Schriftgröße
  bool _fixed = false;
  bool _chrome = true;
  String? _error;
  List<_TocItem> _toc = const [];
  double _percent = 0;
  String? _locator;
  String? _chapter;
  late int _fontSize = context.app.settings.readerFontSize;
  Timer? _save;

  // Das Inhaltsverzeichnis eines Comics besteht nur aus Bilddateinamen
  bool get _isComic => widget.file.format == 'cbz';
  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    if (!kIsWeb) unawaited(_startLocal());
  }

  Future<void> _startLocal() async {
    final local = (await LocalReader.start())!
      ..source = (id, position) async {
        final f = _store?.file(id, widget.file);
        if (f != null && await f.exists())
          return BookData(f.openRead(), await f.length());
        final (data, length) = await _repo.fileStream(id, position);
        return BookData(data, length);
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
    _local?.source = null;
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

  Map<String, Object?> _style() {
    final skin = context.skin;
    return {
      'background': _hex(skin.background),
      'foreground': _hex(skin.body),
      'link': _hex(skin.accent),
      'fontSize': _fontSize,
    };
  }

  Future<void> _onMessage(Map<String, Object?> m) async {
    switch (m['type']) {
      case 'ready':
        try {
          final local = _local;
          _channel?.send('open', {
            'url':
                local?.bookUrl(widget.book.id, widget.file.position) ??
                _repo.fileUrl(widget.book.id, widget.file.position),
            // Der lokale Server holt die Datei selbst; im Browser braucht der Abruf das Token
            'token': local == null ? await _repo.freshToken() : null,
            'name': 'book.${widget.file.format}',
            'locator': widget.peek ? null : _startProgress?.locator,
            'style': _style(),
          });
        } catch (e) {
          if (mounted) setState(() => _error = errorText(context, e));
        }
      case 'loaded':
        setState(() {
          _loaded = true;
          _fixed = m['fixedLayout'] == true;
          _chrome = false;
          _toc = [
            for (final t in m['toc'] as List? ?? const [])
              _TocItem((t as Map).cast()),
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
        setState(() => _chrome = !_chrome);
      case 'error':
        setState(() => _error = context.l.readerFailed);
    }
  }

  void _saveNow() => unawaited(
    storeProgress(
      _store,
      _repo,
      widget.book.id,
      _percent,
      _locator,
    ).catchError((_) {}),
  );

  void _changeFont(int delta) {
    setState(() => _fontSize = (_fontSize + delta).clamp(70, 200));
    unawaited(context.app.settings.setReaderFontSize(_fontSize));
    _channel?.send('style', _style());
  }

  void _showToc() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => ListView(
        controller: scroll,
        children: [
          for (final (item, depth) in _flatten(_toc, 0))
            ListTile(
              contentPadding: EdgeInsets.only(
                left: 16.0 + depth * 18,
                right: 16,
              ),
              title: Text(item.label),
              selected: item.label == _chapter,
              onTap: item.href == null
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      _channel?.send('goTo', {'target': item.href});
                    },
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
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
          backgroundColor: skin.background,
          body: Stack(
            children: [
              Positioned.fill(
                child: SafeArea(
                  child: _frameReady
                      ? readerFrame(
                          url: _local?.pageUrl ?? _repo.readerUrl,
                          onCreated: (c) => _channel = c,
                          onMessage: _onMessage,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              if (_error != null)
                Positioned.fill(
                  child: ColoredBox(
                    color: skin.background,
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
              else if (!_loaded)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              if (_chrome || _error != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Material(
                    color: skin.panel,
                    elevation: 2,
                    child: SafeArea(
                      bottom: false,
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
                                  widget.peek
                                      ? l.peekHint
                                      : [
                                          ?_chapter,
                                          '${_percent.round()} %',
                                        ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: skin.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_toc.isNotEmpty && !_isComic)
                            IconButton(
                              tooltip: l.contents,
                              icon: const Icon(Icons.toc),
                              onPressed: _showToc,
                            ),
                          if (!_fixed) ...[
                            IconButton(
                              tooltip: l.textSmaller,
                              icon: const Icon(Icons.text_decrease),
                              onPressed: _loaded
                                  ? () => _changeFont(-10)
                                  : null,
                            ),
                            IconButton(
                              tooltip: l.textLarger,
                              icon: const Icon(Icons.text_increase),
                              onPressed: _loaded ? () => _changeFont(10) : null,
                            ),
                          ],
                        ],
                      ),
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

Iterable<(_TocItem, int)> _flatten(List<_TocItem> items, int depth) sync* {
  for (final i in items) {
    yield (i, depth);
    yield* _flatten(i.children, depth + 1);
  }
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
