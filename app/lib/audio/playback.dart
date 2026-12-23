import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import '../core/repository.dart';
import '../offline/offline_store.dart';
import 'audio_handler.dart';
import 'sections.dart';
import 'sleep_schedule.dart';

/// Laufende Hörbuch-Wiedergabe. Sie gehört nicht zur Player-Seite, damit sie beim
/// Stöbern in der App weiterläuft; die Seite und die Wiedergabeleiste zeigen sie nur an.
/// Mehrere Dateien gelten als Teile eines Hörbuchs; der Stand wird als
/// `Teil:Millisekunden` gespeichert.
class Playback extends ChangeNotifier implements PlayerControls {
  Playback._(
    this.book,
    this._repo,
    this._store,
    this._partName,
    this._notify,
    this._heardAt,
    this._schedule,
  );

  /// Die eine laufende Wiedergabe (oder keine)
  static final current = ValueNotifier<Playback?>(null);

  /// Startet ein Hörbuch; ein anderes, das gerade läuft, wird vorher gespeichert und beendet.
  static Playback start({
    required BookDetail book,
    required Repository repo,
    required OfflineStore? store,
    required String Function(int) partName,
    required void Function(PlaybackNotice) notify,
    required int heardAt,
    required SleepSchedule? Function() autoSleep,
  }) {
    final running = current.value;
    if (running != null && running.book.id == book.id) return running;
    unawaited(stop());
    final p = Playback._(
      book,
      repo,
      store,
      partName,
      notify,
      heardAt,
      autoSleep,
    );
    current.value = p;
    unawaited(p._init());
    return p;
  }

  /// Beendet die Wiedergabe (✕ in der Leiste, Abmelden)
  static Future<void> stop() async {
    final p = current.value;
    if (p == null) return;
    current.value = null;
    await p._close();
  }

  final BookDetail book;
  final Repository _repo;
  final OfflineStore? _store;
  final String Function(int) _partName;
  final void Function(PlaybackNotice) _notify;

  /// Ab diesem Fortschritt gilt das Hörbuch als gehört
  final int _heardAt;

  /// Automatischer Schlaftimer, wie er gerade eingestellt ist
  final SleepSchedule? Function() _schedule;

  final player = AudioPlayer();
  final _subs = <StreamSubscription<Object?>>[];
  late final Progress? _startProgress =
      _store?.progressOf(book) ?? book.progress;
  late final List<BookFile> files = book.files;

  /// Beginn jedes Teils im Gesamthörbuch; bei unbekannter Dauer zählt sie als 0
  late final List<Duration> _starts = [
    for (var i = 0; i < files.length; i++)
      Duration(
        milliseconds: files
            .take(i)
            .fold(0, (sum, f) => sum + (f.durationMs ?? 0)),
      ),
  ];
  late final Duration total =
      _starts.last + Duration(milliseconds: files.last.durationMs ?? 0);

  bool ready = false;
  bool failed = false;
  bool _closed = false;
  int index = 0;
  Duration pos = Duration.zero;
  bool playing = false;
  double speed = 1;
  Timer? _saveTimer;
  String? _saved;

  // Hörzeit zählt nur, solange etwas läuft
  final _listening = Stopwatch();
  final _openedAt = DateTime.now();
  late final double _startPercent = _startProgress?.percent ?? 0;

  Timer? _sleepTimer;
  int sleepLeft = 0;

  /// Schlaftimer „Ende des Kapitels“: Abschnitt, nach dem angehalten wird
  int? sleepSection;

  /// Der laufende Timer hat sich selbst eingeschaltet
  bool _sleepAuto = false;

  /// Von Hand abgeschaltet: bis zum Ende des Zeitfensters nicht wieder einschalten
  DateTime? _autoSleepOffUntil;

  /// Kapitel (M4B) bzw. Teile (eine Datei je Teil)
  late final List<Section> sections = sectionsOf(files, _partName);
  int get section => sectionAt(sections, index, pos);
  List<Annotation> bookmarks = const [];

  static const _speedKey = 'audiobook_speed';
  static const _batteryAskedKey = 'audiobook_battery_asked';
  // Siehe MainActivity.java
  static const _system = MethodChannel('cartarium/system');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Duration get totalPos => _starts[index] + pos;

  double get percent => total.inMilliseconds > 0
      ? (totalPos.inMilliseconds / total.inMilliseconds * 100).clamp(0, 100)
      : 0;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> _init() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      if (_android) unawaited(_ask('notifications'));
      final (i, position) = parseLocator(_startProgress?.locator);
      index = i;
      await _setSources(i, position);
      if (_closed) return;
      PlayerAudioHandler.instance?.attach(player, this);
      speed = (await SharedPreferences.getInstance()).getDouble(_speedKey) ?? 1;
      await player.setSpeed(speed);
      _subs
        // Abgelaufenes Ticket: neues holen und an derselben Stelle weiter
        ..add(
          player.playbackEventStream.listen(
            (_) {},
            onError: (Object _, StackTrace _) => _recover(),
          ),
        )
        ..add(
          player
              .createPositionStream(
                minPeriod: const Duration(milliseconds: 500),
                maxPeriod: const Duration(seconds: 1),
              )
              .listen((p) {
                pos = p;
                _changed();
                if (sleepSection != null && section != sleepSection)
                  _sleepNow();
              }),
        )
        ..add(
          player.currentIndexStream.listen((i) {
            if (i == null) return;
            index = i;
            _changed();
          }),
        )
        ..add(player.playerStateStream.listen(_onState));
      _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!player.playing) return;
        _save();
        _autoSleep(); // das Zeitfenster kann beim Hören beginnen
      });
      ready = true;
      _changed();
      unawaited(_loadBookmarks());
    } catch (_) {
      failed = true;
      _changed();
    }
  }

  Future<void> _close() async {
    _save();
    _recordSession();
    _closed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    PlayerAudioHandler.instance?.detach();
    await player.dispose();
    dispose();
  }

  (int, Duration) parseLocator(String? locator) {
    final parts = locator?.split(':');
    final i = int.tryParse(parts?.first ?? '') ?? 0;
    final ms = int.tryParse(parts?.elementAtOrNull(1) ?? '') ?? 0;
    return (i.clamp(0, files.length - 1), Duration(milliseconds: ms));
  }

  void _onState(PlayerState s) {
    playing = s.playing;
    _changed();
    if (s.playing) {
      _listening.start();
      _autoSleep();
      if (_android) unawaited(_askBatteryOnce());
    } else {
      _listening.stop();
      // Nach einer Pause läuft er von vorn, statt im Stillen abzulaufen
      if (_sleepAuto) _startSleep(0);
      _save();
    }
  }

  /// Offline gespeicherte Teile kommen von der Datei, alle anderen per Ticket vom Server.
  Future<void> _setSources(int i, Duration position) async {
    final local = [for (final f in files) _store?.file(book.id, f)];
    final online = local.any((f) => f == null);
    final (ticket, token) = online
        ? await (_repo.streamTicket(book.id), _repo.freshToken()).wait
        : (null, null);
    final artUri = await _artUri(token);
    AudioSource source(int n, BookFile f) {
      final item = MediaItem(
        id: 'book-${book.id}-${f.position}',
        title: files.length > 1
            ? '${book.title} · ${_partName(n)}'
            : book.title,
        album: book.title,
        artist: book.authorLine,
        artUri: artUri,
        artHeaders: kIsWeb && token != null
            ? {'Authorization': 'Bearer $token'}
            : null,
      );
      final file = local[n];
      return file != null
          ? AudioSource.file(file.path, tag: item)
          : AudioSource.uri(
              Uri.parse(_repo.streamUrl(book.id, f.position, ticket!)),
              tag: item,
            );
    }

    await player.setAudioSources(
      [for (final (n, f) in files.indexed) source(n, f)],
      initialIndex: i,
      initialPosition: position,
    );
  }

  /// Cover für Sperrbildschirm und Kontrollzentrum. In der App als Datei: Android und
  /// iOS laden eine Adresse mit Anmeldung nicht zuverlässig nach, eine Datei immer.
  Future<Uri?> _artUri(String? token) async {
    if (_store?.cover(book.id) case final file?) return file.uri;
    if (!book.hasCover) return null;
    if (kIsWeb)
      return token == null ? null : Uri.parse(_repo.coverUrl(book.id));
    try {
      final dir = await getTemporaryDirectory();
      // Mit Änderungszeit im Namen: ein neues Cover bekommt eine neue Datei
      final file = File('${dir.path}/cover-${book.id}-${book.updatedAt}.img');
      if (!await file.exists()) {
        await file.writeAsBytes(await _repo.cover(book.id), flush: true);
      }
      return file.uri;
    } catch (_) {
      return null; // ohne Cover spielt es trotzdem
    }
  }

  bool _recovering = false;
  Future<void> _recover() async {
    if (_recovering || _closed || !ready) return;
    _recovering = true;
    final wasPlaying = player.playing;
    try {
      await _setSources(index, pos);
      if (wasPlaying) await player.play();
    } catch (_) {
      if (!_closed) _notify(PlaybackNotice.failed);
    } finally {
      _recovering = false;
    }
  }

  void _save() {
    if (!ready) return;
    final locator = '$index:${pos.inMilliseconds}';
    // Pausiert und dann geschlossen: dieselbe Stelle nicht zweimal schicken
    if (locator == _saved) return;
    _saved = locator;
    unawaited(
      storeProgress(
        _store,
        _repo,
        book.id,
        percent,
        locator,
        readAt: _heardAt,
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
        book.id,
        _openedAt,
        _listening.elapsed,
        _startPercent,
        percent,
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

  // ---- Steuerung ----

  Future<void> toggle() => player.playing ? player.pause() : player.play();

  Future<void> seekTotal(Duration target) async {
    for (var i = files.length - 1; i >= 0; i--) {
      if (_starts[i] <= target) {
        await player.seek(target - _starts[i], index: i);
        return;
      }
    }
  }

  Future<void> seekLocator(String locator) {
    final (i, position) = parseLocator(locator);
    return player.seek(position, index: i);
  }

  @override
  Future<void> skipBy(Duration offset) async {
    final target = totalPos + offset;
    if (files.length == 1 || total == Duration.zero) {
      await player.seek(target < Duration.zero ? Duration.zero : target);
    } else {
      await seekTotal(
        target < Duration.zero
            ? Duration.zero
            : (target > total ? total : target),
      );
    }
  }

  Future<void> seekSection(int i) =>
      player.seek(sections[i].start, index: sections[i].file);

  @override
  Future<void> previousSection() async {
    // Wie bei Musik: kurz nach Beginn zum vorigen Abschnitt, sonst an seinen Anfang
    final i = section;
    final into = pos - sections[i].start;
    await seekSection(into.inSeconds < 3 && i > 0 ? i - 1 : i);
  }

  @override
  Future<void> nextSection() async {
    final i = section;
    if (i + 1 < sections.length) await seekSection(i + 1);
  }

  Future<void> setSpeed(double v) async {
    speed = v;
    _changed();
    await player.setSpeed(v);
    await (await SharedPreferences.getInstance()).setDouble(_speedKey, v);
  }

  // ---- Lesezeichen ----

  Future<void> _loadBookmarks() async {
    try {
      final all = await _repo.annotations(book.id);
      bookmarks = [
        for (final a in all)
          if (a.kind == AnnotationKind.bookmark) a,
      ];
      _changed();
    } catch (_) {
      // Offline: ohne Lesezeichen weiterhören
    }
  }

  Future<void> addBookmark() async {
    final a = await _repo.addAnnotation(
      book.id,
      AnnotationKind.bookmark,
      '$index:${pos.inMilliseconds}',
      text: '${sections[section].title} · ${clock(pos)}',
    );
    bookmarks = [...bookmarks, a];
    _changed();
  }

  Future<void> deleteBookmark(Annotation a) async {
    await _repo.deleteAnnotation(a.id);
    bookmarks = [...bookmarks]..remove(a);
    _changed();
  }

  // ---- Schlaf-Timer ----

  /// 0 schaltet ab, -1 hält am Ende des aktuellen Kapitels an
  void setSleep(int minutes) {
    if (minutes == 0) _autoSleepOffUntil = _schedule()?.endsAt(DateTime.now());
    _startSleep(minutes);
  }

  void _autoSleep() {
    if (sleepLeft > 0 || sleepSection != null) return;
    final now = DateTime.now();
    final schedule = _schedule();
    if (schedule?.endsAt(now) == null) return;
    if (_autoSleepOffUntil?.isAfter(now) ?? false) return;
    _startSleep(schedule!.minutes, auto: true);
  }

  void _startSleep(int minutes, {bool auto = false}) {
    _sleepTimer?.cancel();
    _sleepAuto = auto;
    sleepSection = minutes == -1 ? section : null;
    sleepLeft = minutes > 0 ? minutes * 60 : 0;
    _changed();
    if (minutes <= 0) return;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      sleepLeft--;
      _changed();
      if (sleepLeft <= 0) _sleepNow();
    });
  }

  void _sleepNow() {
    _startSleep(0);
    unawaited(player.pause());
    _notify(PlaybackNotice.slept);
  }
}

enum PlaybackNotice { failed, slept }

/// 1:02:03 bzw. 2:03
String clock(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  final m = d.inMinutes.remainder(60);
  return d.inHours > 0
      ? '${d.inHours}:${m.toString().padLeft(2, '0')}:$s'
      : '$m:$s';
}
