import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/cover.dart';
import 'match_fields.dart';
import 'match_panel.dart' show providerName;

/// Farbpunkt je Quelle, damit man sie in Listen schnell auseinanderhält
Color sourceColor(String id) => switch (id) {
  'open_library' => const Color(0xFF7C9A6E),
  'google' => const Color(0xFF6E8BB0),
  'hardcover' => const Color(0xFFB07AA8),
  'dnb' => const Color(0xFF4F7C8A),
  'audible' => const Color(0xFFD08A2E),
  _ => const Color(0xFFC0634B),
};

class SourceDot extends StatelessWidget {
  const SourceDot(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: sourceColor(id), shape: BoxShape.circle),
  );
}

class SourceBadge extends StatelessWidget {
  const SourceBadge(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final c = sourceColor(id);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SourceDot(id),
          const SizedBox(width: 5),
          Text(
            providerName(id),
            style: TextStyle(
              color: c,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class ScoreBar extends StatelessWidget {
  const ScoreBar(this.score, {super.key});
  final int score;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final c = score >= 80
        ? const Color(0xFF7C9A6E)
        : score >= 50
        ? skin.accent
        : skin.muted;
    return Semantics(
      label: context.l.matchScore(score),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 44,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: score / 100,
                minHeight: 5,
                color: c,
                backgroundColor: skin.line,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$score %',
            style: TextStyle(
              color: c,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class HitCover extends StatelessWidget {
  const HitCover(
    this.url, {
    super.key,
    this.width = 40,
    this.fit = BoxFit.cover,
    this.square = false,
    this.best = const [],
  });
  final String? url;
  final double width;
  final BoxFit fit;

  /// Statt des Vorschaubilds die größte Fassung dieser Cover (siehe [HitImage.best])
  final List<String> best;

  /// Hörbücher haben quadratische Cover.
  final bool square;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final empty = Icon(Icons.image_not_supported_outlined, color: skin.muted);
    return SizedBox(
      width: width,
      height: square ? width : width * 1.5,
      child: url == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: skin.line),
                borderRadius: BorderRadius.circular(4),
              ),
              child: empty,
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: HitImage(
                url!,
                best: best,
                // Hochkant-Cover eines Hörbuchs ganz zeigen
                fit: square ? BoxFit.contain : fit,
                alignment: Alignment.bottomCenter,
                fallback: empty,
              ),
            ),
    );
  }
}

class CoverCompare extends StatelessWidget {
  const CoverCompare({
    super.key,
    required this.current,
    required this.title,
    required this.covers,
    required this.square,
    required this.take,
    required this.locked,
    required this.onTake,
    this.width,
  });

  final MatchCurrent current;
  final String title;

  /// Das Cover des Treffers bei allen seinen Quellen ([MetadataResult.covers]).
  /// Gezeigt und beim Übernehmen gespeichert wird die größte Fassung.
  final List<String> covers;

  /// Hörbuch oder Hörspiel: quadratische Rahmen
  final bool square;
  final bool take;
  final bool locked;
  final ValueChanged<bool> onTake;

  /// Breite der Cover; ohne Angabe die kleine Größe des Abgleich-Dialogs
  final double? width;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final small = square ? 120.0 : 90.0;
      // Platz je Cover: Pfeil in der Mitte (56) und Rahmen samt Abstand (12) abgezogen
      final room = (box.maxWidth - 56) / 2 - 12;
      final wanted = width ?? small;
      // Handy oder zu schmal: die kleine Größe; groß zeigt sie das Antippen
      final shown = box.maxWidth >= 600 && wanted <= room
          ? wanted
          : math.min(small, room);
      // Beschriftungen können breiter sein als ein kleines Cover: dann eher verkleinern als abschneiden
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: _compare(context, math.max(shown, 40)),
      );
    },
  );

  Widget _compare(BuildContext context, double width) {
    final l = context.l;
    final skin = context.skin;
    final label = TextStyle(color: skin.muted, fontSize: 12);
    final height = square ? width : width * 1.5;
    const gap = EdgeInsets.all(4);
    // Beide Cover gleich groß, mittig, Beschriftung in gleich hoher Zeile darunter
    Widget column(Widget cover, Widget caption, Future<Size?> size) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        cover,
        SizedBox(height: 40, child: Center(child: caption)),
        FutureBuilder<Size?>(
          future: size,
          builder: (context, snap) => Text(switch (snap.data) {
            final s? => '${s.width.round()} × ${s.height.round()} px',
            null => '',
          }, style: label),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          column(
            _Zoomable(
              label: l.matchNow,
              big: BookCover(
                bookId: current.bookId,
                title: title,
                author: '',
                hasCover: current.hasCover,
                width: 360,
                square: square,
                full: true,
              ),
              child: Padding(
                padding: gap,
                child: BookCover(
                  bookId: current.bookId,
                  title: title,
                  author: '',
                  hasCover: current.hasCover,
                  width: width,
                  square: square,
                ),
              ),
            ),
            Text(l.matchNow, style: label),
            current.hasCover
                ? BookCover.sizeOf(context, current.bookId)
                : Future.value(),
          ),
          Padding(
            // Pfeil (24 hoch) auf halber Höhe der Cover
            padding: EdgeInsets.fromLTRB(16, gap.top + height / 2 - 12, 16, 0),
            child: Icon(Icons.arrow_forward, color: skin.muted),
          ),
          column(
            _Zoomable(
              label: l.matchNewCover,
              big: _NetworkCover(covers),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: take ? skin.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: gap,
                  child: HitCover(
                    covers.first,
                    best: covers,
                    width: width,
                    fit: BoxFit.contain,
                    square: square,
                  ),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                locked
                    ? Icon(Icons.lock, size: 16, color: skin.accent)
                    : Checkbox(
                        value: take,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) => onTake(v ?? false),
                      ),
                Text(locked ? l.matchLocked : l.matchNewCover, style: label),
              ],
            ),
            HitImage.sizeOf(context, covers),
          ),
        ],
      ),
    );
  }
}

/// Cover antippen: groß im Dialog, schließen per Klick daneben oder Esc
class _Zoomable extends StatelessWidget {
  const _Zoomable({
    required this.child,
    required this.big,
    required this.label,
  });

  final Widget child;
  final Widget big;
  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l.coverEnlarge,
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          // Ohne den Rahmen der übrigen Dialoge: Er liefe um den Kasten, nicht ums Cover
          shape: const RoundedRectangleBorder(),
          child: GestureDetector(
            onTap: () => Navigator.pop(dialog),
            child: Semantics(
              label: label,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 420,
                  maxHeight: MediaQuery.sizeOf(dialog).height * 0.8,
                ),
                child: big,
              ),
            ),
          ),
        ),
      ),
      child: child,
    ),
  );
}

class _NetworkCover extends StatelessWidget {
  const _NetworkCover(this.covers);
  final List<String> covers;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: HitImage(
      covers.first,
      best: covers,
      fit: BoxFit.contain,
      fallback: const SizedBox(
        width: 120,
        height: 180,
        child: Icon(Icons.image_not_supported_outlined),
      ),
    ),
  );
}

/// Genres im Vorschlag des Abgleichs (Einzahl im Konstruktor: Liste der vorhandenen)
class CurrentTags {
  CurrentTags.of(String? text)
    : names = [
        for (final t in (text ?? '').split(','))
          if (t.trim().isNotEmpty) t.trim().toLowerCase(),
      ];
  final List<String> names;
  bool has(String t) => names.contains(t.toLowerCase());
}

/// Angebotene Genres als Chips: neue grün mit ×, herausgenommene gestrichelt mit ↺,
/// schon vorhandene gestrichelt mit ✓. Vorhandene Genres bleiben beim Übernehmen.
class TagChips extends StatelessWidget {
  const TagChips({
    super.key,
    required this.current,
    required this.offered,
    required this.dropped,
    required this.onToggle,
  });

  final CurrentTags current;
  final List<String> offered;
  final Set<String> dropped;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    const ok = Color(0xFF4E7A3E);
    Widget outline(
      String t,
      Widget icon, {
      VoidCallback? onTap,
      bool strike = false,
    }) => InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: skin.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!strike) ...[icon, const SizedBox(width: 4)],
            Text(
              t,
              style: TextStyle(
                color: skin.muted,
                fontSize: 13,
                decoration: strike ? TextDecoration.lineThrough : null,
              ),
            ),
            if (strike) ...[const SizedBox(width: 4), icon],
          ],
        ),
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final t in offered)
          if (current.has(t))
            Tooltip(
              message: l.tagPresent,
              child: outline(t, const Icon(Icons.check, size: 14, color: ok)),
            )
          else if (dropped.contains(t))
            Tooltip(
              message: l.tagRestore(t),
              child: outline(
                t,
                Icon(Icons.undo, size: 14, color: skin.accent),
                onTap: () => onToggle(t),
                strike: true,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                color: ok.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: ok.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t,
                    style: const TextStyle(
                      color: ok,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  IconButton(
                    tooltip: l.tagRemove(t),
                    visualDensity: VisualDensity.compact,
                    iconSize: 14,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    onPressed: () => onToggle(t),
                    icon: const Icon(Icons.close, color: ok),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// Cover eines Treffers, über den Server geladen: Browser blockieren manche fremden
/// Bildserver, und so spricht nur der Server die Quellen an. Kürzlich geladene bleiben
/// im Speicher, damit Blättern und Vergleichen nicht neu laden.
class HitImage extends StatelessWidget {
  const HitImage(
    this.url, {
    super.key,
    required this.fit,
    required this.fallback,
    this.alignment = Alignment.center,
    this.best = const [],
  });

  /// Vorschaubild der Quelle, so wie sie es liefert (Trefferlisten)
  final String url;

  /// Nicht leer: statt des Vorschaubilds die größte Fassung dieser Cover, also das
  /// Bild, das der Server beim Übernehmen speichert (Vergleich, Vergrößern)
  final List<String> best;
  final BoxFit fit;
  final Alignment alignment;
  final Widget fallback;

  static final _cache = <String, Future<Uint8List?>>{};

  static Future<Uint8List?> _load(
    BuildContext context,
    List<String> urls, {
    required bool best,
  }) {
    // shortcut: einfacher Zwischenspeicher; älteste fliegen raus, sobald mehr als 120 da sind
    if (_cache.length > 120) _cache.remove(_cache.keys.first);
    return _cache['$best ${urls.join(' ')}'] ??= context.repo
        .metadataCover(urls, best: best)
        .then<Uint8List?>(Uint8List.fromList, onError: (_) => null);
  }

  /// Größe des Covers in Pixeln, das beim Übernehmen gespeichert würde
  /// (aus demselben Zwischenspeicher)
  static Future<Size?> sizeOf(BuildContext context, List<String> covers) async {
    final bytes = await _load(context, covers, best: true);
    return bytes == null ? null : imageSize(bytes);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: best.isEmpty
        ? _load(context, [url], best: false)
        : _load(context, best, best: true),
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      final bytes = snap.data;
      if (bytes == null) return fallback;
      return Image.memory(
        bytes,
        fit: fit,
        alignment: alignment,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    },
  );
}
