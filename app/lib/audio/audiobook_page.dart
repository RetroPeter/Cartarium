import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import '../offline/offline_store.dart';
import 'audio_handler.dart';
import 'sections.dart';

Future<void> openAudiobook(BuildContext context, BookDetail book) =>
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => AudiobookPage(book: book)));

/// Hörbuch-Player. Mehrere Dateien gelten als Teile eines Hörbuchs; der Stand
/// wird als `Teil:Millisekunden` gespeichert.
class AudiobookPage extends StatefulWidget {
  const AudiobookPage({super.key, required this.book});

  final BookDetail book;

  @override
  State<AudiobookPage> createState() => _AudiobookPageState();
}

class _AudiobookPageState extends State<AudiobookPage>
    implements PlayerControls {
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<Object?>>[];
  late final Repository _repo = context.repo;
  late final _store = context.offline;
  late final Progress? _startProgress =
      _store?.progressOf(widget.book) ?? widget.book.progress;
  late final List<BookFile> _files = widget.book.files;

  /// Beginn jedes Teils im Gesamthörbuch; bei unbekannter Dauer zählt sie als 0
  late final List<Duration> _starts = [
    for (var i = 0; i < _files.length; i++)
      Duration(
        milliseconds: _files
            .take(i)
            .fold(0, (sum, f) => sum + (f.durationMs ?? 0)),
      ),
  ];
  late final Duration _total =
      _starts.last + Duration(milliseconds: _files.last.durationMs ?? 0);

  bool _ready = false;
  String? _error;
  int _index = 0;
  Duration _pos = Duration.zero;
  bool _playing = false;
  double _speed = 1;
  double? _drag;
  Timer? _saveTimer;
  String? _saved;

  // Hörzeit zählt nur, solange etwas läuft
  final _listening = Stopwatch();
  final _openedAt = DateTime.now();
  late final double _startPercent = _startProgress?.percent ?? 0;

  Timer? _sleepTimer;
  int _sleepLeft = 0;
  // Schlaftimer „Ende des Kapitels“: Abschnitt, nach dem angehalten wird
  int? _sleepSection;

  /// Kapitel (M4B) bzw. Teile (eine Datei je Teil)
  late final List<Section> _sections = sectionsOf(_files, _trackName);
  int get _section => sectionAt(_sections, _index, _pos);
  List<Annotation> _bookmarks = const [];

  static const _speedKey = 'audiobook_speed';
  static const _batteryAskedKey = 'audiobook_battery_asked';
  // Siehe MainActivity.java
  static const _system = MethodChannel('cartarium/system');
  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Duration get _totalPos => _starts[_index] + _pos;

  double get _percent => _total.inMilliseconds > 0
      ? (_totalPos.inMilliseconds / _total.inMilliseconds * 100).clamp(0, 100)
      : 0;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  @override
  void dispose() {
    _save();
    _recordSession();
    for (final s in _subs) {
      s.cancel();
    }
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    PlayerAudioHandler.instance?.detach();
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      if (_android) unawaited(_ask('notifications'));
      final (index, position) = _parseLocator(_startProgress?.locator);
      _index = index;
      await _setSources(index, position);
      PlayerAudioHandler.instance?.attach(_player, this);
      _speed =
          (await SharedPreferences.getInstance()).getDouble(_speedKey) ?? 1;
      await _player.setSpeed(_speed);
      _subs
        // Abgelaufenes Ticket: neues holen und an derselben Stelle weiter
        ..add(
          _player.playbackEventStream.listen(
            (_) {},
            onError: (Object _, StackTrace _) => _recover(),
          ),
        )
        ..add(
          _player
              .createPositionStream(
                minPeriod: const Duration(milliseconds: 500),
                maxPeriod: const Duration(seconds: 1),
              )
              .listen((p) {
                if (!mounted) return;
                setState(() => _pos = p);
                if (_sleepSection != null && _section != _sleepSection)
                  _sleepNow();
              }),
        )
        ..add(
          _player.currentIndexStream.listen((i) {
            if (!mounted || i == null) return;
            setState(() => _index = i);
          }),
        )
        ..add(_player.playerStateStream.listen(_onState));
      _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (_player.playing) _save();
      });
      if (mounted) setState(() => _ready = true);
      unawaited(_loadBookmarks());
    } catch (_) {
      if (mounted) setState(() => _error = context.l.playerFailed);
    }
  }

  (int, Duration) _parseLocator(String? locator) {
    final parts = locator?.split(':');
    final index = int.tryParse(parts?.first ?? '') ?? 0;
    final ms = int.tryParse(parts?.elementAtOrNull(1) ?? '') ?? 0;
    return (index.clamp(0, _files.length - 1), Duration(milliseconds: ms));
  }

  void _onState(PlayerState s) {
    if (!mounted) return;
    setState(() => _playing = s.playing);
    if (s.playing) {
      _listening.start();
      if (_android) unawaited(_askBatteryOnce());
    } else {
      _listening.stop();
      _save();
    }
  }

  /// Offline gespeicherte Teile kommen von der Datei, alle anderen per Ticket vom Server.
  Future<void> _setSources(int index, Duration position) async {
    final book = widget.book;
    final local = [for (final f in _files) _store?.file(book.id, f)];
    final online = local.any((f) => f == null);
    final (ticket, token) = online
        ? await (_repo.streamTicket(book.id), _repo.freshToken()).wait
        : (null, null);
    final cover = _store?.cover(book.id);
    final artUri =
        cover?.uri ??
        (book.hasCover && token != null
            ? Uri.parse(_repo.coverUrl(book.id))
            : null);
    AudioSource source(int i, BookFile f) {
      final item = MediaItem(
        id: 'book-${book.id}-${f.position}',
        title: _files.length > 1
            ? '${book.title} · ${_trackName(i)}'
            : book.title,
        album: book.title,
        artist: book.authorLine,
        artUri: artUri,
        artHeaders: token == null ? null : {'Authorization': 'Bearer $token'},
      );
      final file = local[i];
      return file != null
          ? AudioSource.file(file.path, tag: item)
          : AudioSource.uri(
              Uri.parse(_repo.streamUrl(book.id, f.position, ticket!)),
              tag: item,
            );
    }

    await _player.setAudioSources(
      [for (final (i, f) in _files.indexed) source(i, f)],
      initialIndex: index,
      initialPosition: position,
    );
  }

  String _trackName(int i) => context.l.track(i + 1);

  bool _recovering = false;
  Future<void> _recover() async {
    if (_recovering || !mounted || !_ready) return;
    _recovering = true;
    final wasPlaying = _player.playing;
    try {
      await _setSources(_index, _pos);
      if (wasPlaying) await _player.play();
    } catch (_) {
      if (mounted) showMessage(context, context.l.playerFailed);
    } finally {
      _recovering = false;
    }
  }

  void _save() {
    if (!_ready) return;
    final locator = '$_index:${_pos.inMilliseconds}';
    // Pausiert und dann geschlossen: dieselbe Stelle nicht zweimal schicken
    if (locator == _saved) return;
    _saved = locator;
    unawaited(
      storeProgress(
        _store,
        _repo,
        widget.book.id,
        _percent,
        locator,
      ).catchError((_) => _saved = null),
    );
  }

  void _recordSession() {
    _listening.stop();
    // Kurzes Reinhören ist keine Sitzung
    if (_listening.elapsed.inSeconds < 60) return;
    unawaited(
      storeSession(
        _store,
        _repo,
        widget.book.id,
        _openedAt,
        _listening.elapsed,
        _startPercent,
        _percent,
      ).catchError((_) {}),
    );
  }

  Future<void> _ask(String what) async {
    try {
      await _system.invokeMethod<void>(what);
    } on PlatformException {
      // Ohne Erlaubnis läuft die Wiedergabe trotzdem, nur ohne Steuerung außerhalb der App
    }
  }

  /// Einmal beim ersten Abspielen: Akku-Ausnahme, damit das System das Hörbuch nicht beendet
  Future<void> _askBatteryOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_batteryAskedKey) ?? false) return;
    await prefs.setBool(_batteryAskedKey, true);
    await _ask('battery');
  }

  Future<void> _seekTotal(Duration target) async {
    for (var i = _files.length - 1; i >= 0; i--) {
      if (_starts[i] <= target) {
        await _player.seek(target - _starts[i], index: i);
        return;
      }
    }
  }

  @override
  Future<void> skipBy(Duration offset) async {
    final target = _totalPos + offset;
    if (_files.length == 1 || _total == Duration.zero) {
      await _player.seek(target < Duration.zero ? Duration.zero : target);
    } else {
      await _seekTotal(
        target < Duration.zero
            ? Duration.zero
            : (target > _total ? _total : target),
      );
    }
  }

  Future<void> _seekSection(int i) =>
      _player.seek(_sections[i].start, index: _sections[i].file);

  @override
  Future<void> previousSection() async {
    // Wie bei Musik: kurz nach Beginn zum vorigen Abschnitt, sonst an seinen Anfang
    final i = _section;
    final into = _pos - _sections[i].start;
    await _seekSection(into.inSeconds < 3 && i > 0 ? i - 1 : i);
  }

  @override
  Future<void> nextSection() async {
    final i = _section;
    if (i + 1 < _sections.length) await _seekSection(i + 1);
  }

  // ---- Lesezeichen ----

  Future<void> _loadBookmarks() async {
    try {
      final all = await _repo.annotations(widget.book.id);
      if (mounted)
        setState(
          () => _bookmarks = [
            for (final a in all)
              if (a.kind == AnnotationKind.bookmark) a,
          ],
        );
    } catch (_) {
      // Offline: ohne Lesezeichen weiterhören
    }
  }

  Future<void> _addBookmark() async {
    final label = '${_sections[_section].title} · ${_clock(_pos)}';
    await run(context, () async {
      final a = await _repo.addAnnotation(
        widget.book.id,
        AnnotationKind.bookmark,
        '$_index:${_pos.inMilliseconds}',
        text: label,
      );
      if (mounted) setState(() => _bookmarks = [..._bookmarks, a]);
    }, success: context.l.bookmarkAdded);
  }

  void _showBookmarks() => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          if (_bookmarks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.l.noBookmarksYet,
                textAlign: TextAlign.center,
              ),
            ),
          for (final a in _bookmarks)
            ListTile(
              leading: Icon(Icons.bookmark, color: context.skin.accent),
              title: Text(a.text ?? ''),
              trailing: IconButton(
                tooltip: context.l.delete,
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await run(context, () => _repo.deleteAnnotation(a.id));
                  setState(() => _bookmarks = [..._bookmarks]..remove(a));
                  setSheet(() {});
                },
              ),
              onTap: () {
                Navigator.pop(sheet);
                final (index, position) = _parseLocator(a.locator);
                unawaited(_player.seek(position, index: index));
              },
            ),
        ],
      ),
    ),
  );

  void _setSleep(int minutes) {
    _sleepTimer?.cancel();
    setState(() {
      _sleepSection = null;
      _sleepLeft = minutes * 60;
    });
    if (minutes == 0) return;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _sleepLeft--);
      if (_sleepLeft <= 0) _sleepNow();
    });
  }

  void _sleepNow() {
    _sleepTimer?.cancel();
    unawaited(_player.pause());
    setState(() {
      _sleepLeft = 0;
      _sleepSection = null;
    });
    showMessage(context, context.l.sleepStopped);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final book = widget.book;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.keyboard_arrow_down),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_ready) ...[
            IconButton(
              tooltip: l.addBookmark,
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: _addBookmark,
            ),
            IconButton(
              tooltip: l.bookmarks,
              icon: const Icon(Icons.bookmarks_outlined),
              onPressed: _showBookmarks,
            ),
          ],
          if (_sections.length > 1)
            IconButton(
              tooltip: l.chapters,
              icon: const Icon(Icons.list),
              onPressed: _showTracks,
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Text(_error!, style: TextStyle(color: skin.body)),
            )
          : !_ready
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = (box.maxWidth - 64).clamp(160.0, 340.0);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        BookCover(
                          bookId: book.id,
                          title: book.title,
                          author: book.authorLine,
                          hasCover: book.hasCover,
                          width: size,
                          square: true,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          book.title,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          book.authorLine,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: skin.muted),
                        ),
                        if (_sections.length > 1) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${_sections[_section].title} · ${_section + 1} / ${_sections.length}',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: skin.accent),
                          ),
                        ],
                        const SizedBox(height: 16),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: _progress(skin),
                        ),
                        const SizedBox(height: 12),
                        _transport(l, skin),
                        const SizedBox(height: 16),
                        _extras(l),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _progress(Skin skin) {
    // Ohne bekannte Gesamtdauer zeigt der Regler den aktuellen Teil
    final whole = _total > Duration.zero && _files.length > 1;
    final length = whole ? _total : (_player.duration ?? Duration.zero);
    final pos = whole ? _totalPos : _pos;
    final fraction = length.inMilliseconds > 0
        ? (pos.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final small = TextStyle(
      fontSize: 12,
      color: skin.muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      children: [
        Slider(
          value: _drag ?? fraction,
          onChanged: length > Duration.zero
              ? (v) => setState(() => _drag = v)
              : null,
          onChangeEnd: (v) async {
            final target = length * v;
            await (whole ? _seekTotal(target) : _player.seek(target));
            if (mounted) setState(() => _drag = null);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Text(_clock(pos), style: small),
              const Spacer(),
              Text('${_percent.toStringAsFixed(1)} %', style: small),
              const Spacer(),
              Text('-${_clock(length - pos)}', style: small),
            ],
          ),
        ),
      ],
    );
  }

  Widget _transport(L l, Skin skin) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        tooltip: l.previousTrack,
        iconSize: 28,
        icon: const Icon(Icons.skip_previous),
        onPressed: _sections.length > 1 ? previousSection : null,
      ),
      IconButton(
        tooltip: l.back30,
        iconSize: 34,
        icon: const Icon(Icons.replay_30),
        onPressed: () => skipBy(-PlayerAudioHandler.step),
      ),
      const SizedBox(width: 8),
      IconButton.filled(
        tooltip: _playing ? l.pause : l.play,
        iconSize: 40,
        style: IconButton.styleFrom(
          backgroundColor: skin.accent,
          foregroundColor: skin.onAccent,
          fixedSize: const Size(72, 72),
        ),
        icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
        onPressed: () => _playing ? _player.pause() : _player.play(),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: l.forward30,
        iconSize: 34,
        icon: const Icon(Icons.forward_30),
        onPressed: () => skipBy(PlayerAudioHandler.step),
      ),
      IconButton(
        tooltip: l.nextTrack,
        iconSize: 28,
        icon: const Icon(Icons.skip_next),
        onPressed: _sections.length > 1 ? nextSection : null,
      ),
    ],
  );

  Widget _extras(L l) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 10,
    children: [
      PopupMenuButton<double>(
        tooltip: l.speed,
        initialValue: _speed,
        onSelected: (v) {
          unawaited(_player.setSpeed(v));
          setState(() => _speed = v);
          unawaited(
            SharedPreferences.getInstance().then(
              (p) => p.setDouble(_speedKey, v),
            ),
          );
        },
        itemBuilder: (_) => [
          for (final r in const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
            PopupMenuItem(value: r, child: Text('$r×')),
        ],
        child: Chip(
          avatar: const Icon(Icons.speed, size: 18),
          label: Text('$_speed×'),
        ),
      ),
      PopupMenuButton<int>(
        tooltip: l.sleepTimer,
        onSelected: (v) {
          if (v == -1) {
            _sleepTimer?.cancel();
            setState(() {
              _sleepLeft = 0;
              _sleepSection = _section;
            });
          } else {
            _setSleep(v);
          }
        },
        itemBuilder: (_) => [
          for (final m in const [15, 30, 45, 60])
            PopupMenuItem(value: m, child: Text(l.sleepMinutes(m))),
          if (_sections.length > 1)
            PopupMenuItem(value: -1, child: Text(l.sleepEndOfTrack)),
          if (_sleepLeft > 0 || _sleepSection != null)
            PopupMenuItem(value: 0, child: Text(l.sleepOff)),
        ],
        child: Chip(
          avatar: const Icon(Icons.bedtime_outlined, size: 18),
          label: Text(
            _sleepLeft > 0
                ? _clock(Duration(seconds: _sleepLeft))
                : _sleepSection != null
                ? l.sleepEndOfTrack
                : l.sleepTimer,
          ),
        ),
      ),
    ],
  );

  void _showTracks() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => ListView.builder(
        controller: scroll,
        itemCount: _sections.length,
        itemBuilder: (_, i) {
          final length = _sections[i].length;
          return ListTile(
            selected: i == _section,
            title: Text(_sections[i].title),
            trailing: length == null ? null : Text(_clock(length)),
            onTap: () {
              Navigator.pop(sheet);
              unawaited(_seekSection(i));
            },
          );
        },
      ),
    ),
  );
}

/// 1:02:03 bzw. 2:03
String _clock(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final m = d.inMinutes.remainder(60);
  return d.inHours > 0
      ? '${d.inHours}:${m.toString().padLeft(2, '0')}:$s'
      : '$m:$s';
}
