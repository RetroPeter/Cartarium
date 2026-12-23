import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'book_page.dart' show formatBytes, formatDuration;

/// Eigene Lesezeit (letzte 30 Tage als Balken) und Zahlen der Bibliothek.
class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(title: Text(l.statistics)),
      body: Loader<(Json, Json)>(
        load: context.repo.stats,
        builder: (context, data, _) {
          final (me, lib) = data;
          Duration secs(Object? v) =>
              Duration(seconds: (v as num?)?.toInt() ?? 0);
          final kinds = {
            for (final k in me['by_kind'] as List)
              (k as Json)['kind'] as String: secs(k['seconds']),
          };
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionHeading(l.statsYou),
              const SizedBox(height: 12),
              _Tiles([
                (l.statsTime, formatDuration(secs(me['total_seconds']))),
                (l.statsSessions, '${me['sessions']}'),
                (l.statsFinished, '${me['books_finished']}'),
                (l.statsInProgress, '${me['books_in_progress']}'),
              ]),
              const SizedBox(height: 20),
              Text(l.statsLast30, style: TextStyle(color: context.skin.muted)),
              const SizedBox(height: 8),
              _Days(me['by_day'] as List),
              if (kinds.isNotEmpty) ...[
                const SizedBox(height: 16),
                _Tiles([
                  for (final MapEntry(:key, :value) in kinds.entries)
                    (
                      switch (key) {
                        'audiobook' => l.kindAudiobook,
                        'audiodrama' => l.navAudiodramas,
                        'comic' => l.kindComic,
                        _ => l.kindEbook,
                      },
                      formatDuration(value),
                    ),
                ]),
              ],
              const SizedBox(height: 32),
              SectionHeading(l.statsLibrary),
              const SizedBox(height: 12),
              _Tiles([
                (l.statsBooks, '${lib['books']}'),
                (l.kindEbook, '${lib['ebooks']}'),
                (l.kindComic, '${lib['comics']}'),
                (l.kindAudiobook, '${lib['audiobooks']}'),
                if ((lib['audiodramas'] ?? 0) != 0)
                  (l.navAudiodramas, '${lib['audiodramas']}'),
                (l.navAuthors, '${lib['authors']}'),
                (l.navSeries, '${lib['series']}'),
                (l.statsSize, formatBytes((lib['total_bytes'] as num).toInt())),
                (
                  l.statsListening,
                  formatDuration(
                    Duration(
                      milliseconds: (lib['total_duration_ms'] as num).toInt(),
                    ),
                  ),
                ),
              ]),
            ],
          );
        },
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.items);

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final (label, value) in items)
          Container(
            width: 160,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: skin.panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: skin.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(color: skin.muted, fontSize: 12)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Lesezeit je Tag der letzten 30 Tage als schlichte Balken
class _Days extends StatelessWidget {
  const _Days(this.days);

  final List<dynamic> days;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final byDay = {
      for (final d in days)
        (d as Json)['day'] as String: (d['seconds'] as num).toInt(),
    };
    final today = DateTime.now().toUtc();
    final series = [
      for (var i = 29; i >= 0; i--)
        byDay[today
                .subtract(Duration(days: i))
                .toIso8601String()
                .substring(0, 10)] ??
            0,
    ];
    final max = series.fold(1, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, s) in series.indexed)
            Expanded(
              child: Tooltip(
                message: formatDuration(Duration(seconds: s)),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  height: 4 + 116 * s / max,
                  decoration: BoxDecoration(
                    color: s == 0
                        ? skin.line
                        : skin.accent.withValues(alpha: i == 29 ? 1 : 0.75),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
