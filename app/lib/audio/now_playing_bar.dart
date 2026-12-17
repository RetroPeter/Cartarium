import 'package:flutter/material.dart';

import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/cover.dart';
import 'audio_handler.dart';
import 'audiobook_page.dart';
import 'playback.dart';

/// Schmale Leiste der laufenden Wiedergabe unter dem Inhalt. Ein Tipp öffnet den
/// Player, ✕ beendet die Wiedergabe.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Playback.current,
    builder: (context, p, _) => p == null
        ? const SizedBox.shrink()
        : ListenableBuilder(
            listenable: p,
            builder: (context, _) => _Bar(playback: p),
          ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.playback});

  final Playback playback;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final p = playback;
    final subtitle = p.ready && p.sections.length > 1
        ? p.sections[p.section].title
        : p.book.authorLine;
    return Material(
      color: skin.panel,
      child: InkWell(
        onTap: () => showPlayer(context, p),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: p.ready ? p.percent / 100 : null,
              minHeight: 2,
              backgroundColor: skin.line,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: BookCover(
                      bookId: p.book.id,
                      title: p.book.title,
                      author: p.book.authorLine,
                      hasCover: p.book.hasCover,
                      width: 44,
                      square: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          p.book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: skin.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (p.ready) ...[
                    IconButton(
                      tooltip: l.back30,
                      icon: const Icon(Icons.replay_30),
                      onPressed: () => p.skipBy(-PlayerAudioHandler.step),
                    ),
                    IconButton(
                      tooltip: p.playing ? l.pause : l.play,
                      color: skin.accent,
                      iconSize: 32,
                      icon: Icon(
                        p.playing
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                      ),
                      onPressed: p.toggle,
                    ),
                    IconButton(
                      tooltip: l.forward30,
                      icon: const Icon(Icons.forward_30),
                      onPressed: () => p.skipBy(PlayerAudioHandler.step),
                    ),
                  ],
                  IconButton(
                    tooltip: l.stopPlayback,
                    icon: const Icon(Icons.close),
                    onPressed: Playback.stop,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
