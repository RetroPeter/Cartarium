import 'dart:async';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'audio_handler.dart';
import 'playback.dart';
import 'sleep_schedule.dart';

/// Startet das Hörbuch (oder holt die laufende Wiedergabe) und öffnet den Player.
Future<void> openAudiobook(BuildContext context, BookDetail book) {
  final l = context.l;
  final messenger = ScaffoldMessenger.of(context);
  final settings = context.app.settings;
  final playback = Playback.start(
    book: book,
    repo: context.repo,
    store: context.offline,
    partName: (i) => l.track(i + 1),
    heardAt: settings.heardAt,
    autoSleep: () => settings.autoSleep,
    notify: (n) => messenger.showSnackBar(
      SnackBar(
        content: Text(
          n == PlaybackNotice.slept ? l.sleepStopped : l.playerFailed,
        ),
      ),
    ),
  );
  return showPlayer(context, playback);
}

/// Öffnet den Player für die laufende Wiedergabe, z. B. aus der Wiedergabeleiste.
Future<void> showPlayer(BuildContext context, Playback playback) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => AudiobookPage(playback: playback),
      ),
    );

/// Hörbuch-Player. Hochkant eine Spalte; quer Cover und Steuerung nebeneinander,
/// auf großen Bildschirmen zusätzlich Kapitel und Lesezeichen als Liste daneben.
class AudiobookPage extends StatefulWidget {
  const AudiobookPage({super.key, required this.playback});

  final Playback playback;

  /// Ab dieser Breite steht die Kapitelliste neben dem Player
  static const listWidth = 1100.0;

  @override
  State<AudiobookPage> createState() => _AudiobookPageState();
}

class _AudiobookPageState extends State<AudiobookPage> {
  Playback get _p => widget.playback;
  double? _drag;

  @override
  void initState() {
    super.initState();
    // Wiedergabe über die Leiste beendet: der Player hat nichts mehr zu zeigen
    Playback.current.addListener(_onCurrent);
  }

  @override
  void dispose() {
    Playback.current.removeListener(_onCurrent);
    super.dispose();
  }

  void _onCurrent() {
    if (Playback.current.value != _p && mounted) Navigator.pop(context);
  }

  Future<void> _addBookmark() =>
      run(context, _p.addBookmark, success: context.l.bookmarkAdded);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _p,
    builder: (context, _) {
      final l = context.l;
      final skin = context.skin;
      final size = MediaQuery.sizeOf(context);
      final landscape = size.width > size.height && size.width >= 700;
      final withList = landscape && size.width >= AudiobookPage.listWidth;
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            if (_p.ready) ...[
              IconButton(
                tooltip: l.addBookmark,
                icon: const Icon(Icons.bookmark_add_outlined),
                onPressed: _addBookmark,
              ),
              if (!withList)
                IconButton(
                  tooltip: l.bookmarks,
                  icon: const Icon(Icons.bookmarks_outlined),
                  onPressed: _showBookmarks,
                ),
            ],
            if (_p.sections.length > 1 && !withList)
              IconButton(
                tooltip: l.chapters,
                icon: const Icon(Icons.list),
                onPressed: _showTracks,
              ),
          ],
        ),
        body: _p.failed
            ? Center(
                child: Text(l.playerFailed, style: TextStyle(color: skin.body)),
              )
            : !_p.ready
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: landscape
                    ? _landscape(l, skin, withList)
                    : _portrait(l, skin),
              ),
      );
    },
  );

  Widget _cover(double size) => BookCover(
    bookId: _p.book.id,
    title: _p.book.title,
    author: _p.book.authorLine,
    hasCover: _p.book.hasCover,
    width: size,
    square: true,
    full: true,
  );

  Widget _portrait(L l, Skin skin) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        children: [
          _cover((box.maxWidth - 64).clamp(160.0, 340.0)),
          const SizedBox(height: 24),
          ..._info(skin, TextAlign.center),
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
    ),
  );

  Widget _landscape(L l, Skin skin, bool withList) => LayoutBuilder(
    builder: (context, box) {
      final player = Padding(
        padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
        child: Row(
          children: [
            _cover((box.maxHeight - 32).clamp(200.0, withList ? 380.0 : 500.0)),
            const SizedBox(width: 48),
            Expanded(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ..._info(skin, TextAlign.start),
                      const SizedBox(height: 24),
                      _progress(skin),
                      const SizedBox(height: 16),
                      _transport(l, skin),
                      const SizedBox(height: 20),
                      Center(child: _extras(l)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
      if (!withList) return player;
      return Row(
        children: [
          Expanded(child: player),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 24, 24),
            child: SizedBox(
              width: 340,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: skin.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: skin.line),
                ),
                child: _SidePanel(playback: _p),
              ),
            ),
          ),
        ],
      );
    },
  );

  List<Widget> _info(Skin skin, TextAlign align) => [
    Text(
      _p.book.title,
      textAlign: align,
      style: Theme.of(context).textTheme.headlineSmall,
    ),
    const SizedBox(height: 4),
    Text(
      _p.book.authorLine,
      textAlign: align,
      style: TextStyle(color: skin.muted),
    ),
    if (_p.sections.length > 1) ...[
      const SizedBox(height: 8),
      Text(
        '${_p.sections[_p.section].title} · ${_p.section + 1} / ${_p.sections.length}',
        textAlign: align,
        style: TextStyle(color: skin.accent),
      ),
    ],
  ];

  Widget _progress(Skin skin) {
    // Ohne bekannte Gesamtdauer zeigt der Regler den aktuellen Teil
    final whole = _p.total > Duration.zero && _p.files.length > 1;
    final length = whole ? _p.total : (_p.player.duration ?? Duration.zero);
    final pos = whole ? _p.totalPos : _p.pos;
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
            await (whole ? _p.seekTotal(target) : _p.player.seek(target));
            if (mounted) setState(() => _drag = null);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Text(clock(pos), style: small),
              const Spacer(),
              Text('${_p.percent.toStringAsFixed(1)} %', style: small),
              const Spacer(),
              Text('-${clock(length - pos)}', style: small),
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
        onPressed: _p.sections.length > 1 ? _p.previousSection : null,
      ),
      IconButton(
        tooltip: l.back30,
        iconSize: 34,
        icon: const Icon(Icons.replay_30),
        onPressed: () => _p.skipBy(-PlayerAudioHandler.step),
      ),
      const SizedBox(width: 8),
      IconButton.filled(
        tooltip: _p.playing ? l.pause : l.play,
        iconSize: 40,
        style: IconButton.styleFrom(
          backgroundColor: skin.fill,
          foregroundColor: skin.onFill,
          fixedSize: const Size(72, 72),
        ),
        icon: Icon(_p.playing ? Icons.pause : Icons.play_arrow),
        onPressed: _p.toggle,
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: l.forward30,
        iconSize: 34,
        icon: const Icon(Icons.forward_30),
        onPressed: () => _p.skipBy(PlayerAudioHandler.step),
      ),
      IconButton(
        tooltip: l.nextTrack,
        iconSize: 28,
        icon: const Icon(Icons.skip_next),
        onPressed: _p.sections.length > 1 ? _p.nextSection : null,
      ),
    ],
  );

  Widget _extras(L l) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 10,
    children: [
      PopupMenuButton<double>(
        tooltip: l.speed,
        initialValue: _p.speed,
        onSelected: (v) => unawaited(_p.setSpeed(v)),
        itemBuilder: (_) => [
          for (final r in const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
            PopupMenuItem(value: r, child: Text('$r×')),
        ],
        child: Chip(
          avatar: const Icon(Icons.speed, size: 18),
          label: Text('${_p.speed}×'),
        ),
      ),
      PopupMenuButton<int>(
        tooltip: l.sleepTimer,
        onSelected: _p.setSleep,
        itemBuilder: (_) => [
          for (final m in SleepSchedule.durations)
            PopupMenuItem(value: m, child: Text(l.sleepMinutes(m))),
          if (_p.sections.length > 1)
            PopupMenuItem(value: -1, child: Text(l.sleepEndOfTrack)),
          if (_p.sleepLeft > 0 || _p.sleepSection != null)
            PopupMenuItem(value: 0, child: Text(l.sleepOff)),
        ],
        child: Chip(
          avatar: const Icon(Icons.bedtime_outlined, size: 18),
          label: Text(
            _p.sleepLeft > 0
                ? clock(Duration(seconds: _p.sleepLeft))
                : _p.sleepSection != null
                ? l.sleepEndOfTrack
                : l.sleepTimer,
          ),
        ),
      ),
    ],
  );

  void _showBookmarks() => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => ListenableBuilder(
      listenable: _p,
      builder: (sheet, _) => _BookmarkList(
        playback: _p,
        shrinkWrap: true,
        onJump: () => Navigator.pop(sheet),
      ),
    ),
  );

  void _showTracks() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (_, scroll) => _ChapterList(
        playback: _p,
        controller: scroll,
        onJump: () => Navigator.pop(sheet),
      ),
    ),
  );
}

/// Kapitel und Lesezeichen neben dem Player (großer Bildschirm quer)
class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.playback});

  final Playback playback;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final chapters = playback.sections.length > 1;
    return DefaultTabController(
      length: chapters ? 2 : 1,
      child: Column(
        children: [
          TabBar(
            dividerColor: Colors.transparent,
            tabs: [
              if (chapters)
                Tab(text: '${l.chapters} (${playback.sections.length})'),
              Tab(text: '${l.bookmarks} (${playback.bookmarks.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                if (chapters) _ChapterList(playback: playback),
                _BookmarkList(playback: playback),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterList extends StatelessWidget {
  const _ChapterList({required this.playback, this.controller, this.onJump});

  final Playback playback;
  final ScrollController? controller;
  final VoidCallback? onJump;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final current = playback.section;
    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: playback.sections.length,
      itemBuilder: (_, i) {
        final length = playback.sections[i].length;
        return ListTile(
          selected: i == current,
          leading: Icon(
            i == current
                ? Icons.play_arrow
                : i < current
                ? Icons.check
                : null,
            size: 18,
            color: i == current ? skin.accent : skin.muted,
          ),
          title: Text(
            playback.sections[i].title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: i < current ? TextStyle(color: skin.muted) : null,
          ),
          trailing: length == null
              ? null
              : Text(clock(length), style: TextStyle(color: skin.muted)),
          onTap: () {
            onJump?.call();
            unawaited(playback.seekSection(i));
          },
        );
      },
    );
  }
}

class _BookmarkList extends StatelessWidget {
  const _BookmarkList({
    required this.playback,
    this.shrinkWrap = false,
    this.onJump,
  });

  final Playback playback;
  final bool shrinkWrap;
  final VoidCallback? onJump;

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: shrinkWrap,
    padding: const EdgeInsets.symmetric(vertical: 12),
    children: [
      if (playback.bookmarks.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(context.l.noBookmarksYet, textAlign: TextAlign.center),
        ),
      for (final a in playback.bookmarks)
        ListTile(
          leading: Icon(Icons.bookmark, color: context.skin.accent),
          title: Text(a.text ?? ''),
          trailing: IconButton(
            tooltip: context.l.delete,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => run(context, () => playback.deleteBookmark(a)),
          ),
          onTap: () {
            onJump?.call();
            unawaited(playback.seekLocator(a.locator));
          },
        ),
    ],
  );
}
