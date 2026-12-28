import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/texts.dart';
import '../../theme/skin.dart';
import '../library_picker.dart';
import 'library_overlap.dart';

enum LibraryAction { mode, autoMatch, scan, reread, delete }

/// Wohin die Bibliothek gehört: zu ihrer Art. Ist die noch nicht festgelegt (vor 1.6.3), zu dem,
/// wovon sie am meisten enthält; eine leere richtet sich nach ihrem Ordnernamen.
BookKind libraryGroup(Library lib) {
  if (lib.kind case final kind?) return kind;
  final audio = lib.audioCount ?? 0;
  final listens = lib.bookCount > 0
      ? audio * 2 > lib.bookCount
      : lib.audioKind == BookKind.audiodrama ||
            lib.paths.any((p) => libraryDefaults(p).kind.isAudio);
  return listens ? lib.audioKind : BookKind.ebook;
}

/// Alle Bibliotheken nach Art, solche ohne festgelegte Art zuerst. Leere Gruppen fehlen.
class LibraryList extends StatelessWidget {
  const LibraryList({
    super.key,
    required this.libraries,
    required this.onAction,
  });

  final List<Library> libraries;
  final void Function(Library, LibraryAction) onAction;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    // Ein Server vor 1.6.0 sagt nicht, was in den Bibliotheken liegt
    if (libraries.any((b) => b.audioCount == null)) {
      return _Panel(libraries, all: libraries, onAction: onAction);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (BookKind? kind, icon, name) in [
          (null, Icons.help_outline, l.libraryKindMissing),
          (BookKind.ebook, Icons.menu_book_outlined, l.kindEbook),
          (BookKind.comic, Icons.photo_album_outlined, l.kindComic),
          (BookKind.audiobook, Icons.headphones_outlined, l.navAudiobooks),
          (
            BookKind.audiodrama,
            Icons.theater_comedy_outlined,
            l.navAudiodramas,
          ),
        ])
          if ([
                for (final b in libraries)
                  if (b.kind == kind) b,
              ]
              case final group when group.isNotEmpty)
            _Group(
              key: ValueKey(kind),
              icon: icon,
              name: name,
              libraries: group,
              hint: kind == null ? l.libraryKindMissingHint : null,
              child: _Panel(group, all: libraries, onAction: onAction),
            ),
      ],
    );
  }
}

class _Group extends StatefulWidget {
  const _Group({
    super.key,
    required this.icon,
    required this.name,
    required this.libraries,
    required this.child,
    this.hint,
  });

  final IconData icon;
  final String name;
  final List<Library> libraries;
  final Widget child;

  /// Hinweis über den Bibliotheken der Gruppe
  final String? hint;

  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final titles = widget.libraries.fold(0, (sum, b) => sum + b.bookCount);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, color: skin.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            widget.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${l.libraryGroupInfo(widget.libraries.length)} · ${l.titleCount(titles)}',
                            style: TextStyle(color: skin.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _open ? Icons.expand_more : Icons.chevron_right,
                      color: skin.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open && widget.hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(widget.hint!, style: TextStyle(color: skin.body)),
            ),
          if (_open) widget.child,
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel(this.libraries, {required this.all, required this.onAction});

  final List<Library> libraries;
  final List<Library> all;
  final void Function(Library, LibraryAction) onAction;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, lib) in libraries.indexed) ...[
          if (i > 0) Divider(height: 1, color: context.skin.line),
          _Row(lib, overlap: _overlap(lib), onAction: (a) => onAction(lib, a)),
        ],
      ],
    ),
  );

  /// Andere Bibliothek, deren Ordner sich mit einem Ordner von [lib] überschneidet
  String? _overlap(Library lib) {
    final others = [
      for (final o in all)
        if (o.id != lib.id) (o.name, o.paths),
    ];
    for (final path in lib.paths) {
      if (overlappingLibrary(path, others) case final name?) return name;
    }
    return null;
  }
}

class _Row extends StatelessWidget {
  const _Row(this.lib, {required this.overlap, required this.onAction});

  final Library lib;
  final String? overlap;
  final ValueChanged<LibraryAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    // Nur Hörbibliotheken haben etwas aufzuteilen
    final audio = libraryGroup(lib).isAudio;
    final unit = lib.audioUnit == AudioUnit.file ? l.perFile : l.perFolder;
    // Art (und Aufteilung) auf einen Blick; ohne festgelegte Art die Aufforderung dazu
    final mode = switch (lib.kind) {
      null => l.libraryKindSet,
      final kind when kind.isAudio => '${libraryKindName(l, kind)} · $unit',
      final kind => libraryKindName(l, kind),
    };
    final small = TextStyle(color: skin.muted, fontSize: 13);
    final (color, status) = lib.scanning
        ? (skin.accent, l.scanning)
        : lib.waiting
        ? (skin.accent, l.scanWaiting)
        : (Skin.ok, l.ready);
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
    final actions = [
      (LibraryAction.mode, Icons.tune, l.libraryKindSettings, !lib.busy),
      (LibraryAction.autoMatch, Icons.auto_fix_high, l.autoMatch, true),
      (LibraryAction.scan, Icons.refresh, l.scanNow, !lib.busy),
      (
        LibraryAction.reread,
        Icons.restore_page_outlined,
        l.rereadLibrary,
        !lib.busy,
      ),
      (LibraryAction.delete, Icons.delete_outline, l.delete, true),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 640;
        final titles = l.titleCount(lib.bookCount);
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (!wide) ...[dot, const SizedBox(width: 8)],
                        Flexible(
                          child: Text(
                            lib.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (wide)
                      Text('${lib.paths.join(', ')} · $titles', style: small)
                    else ...[
                      Text(lib.paths.join(', '), style: small),
                      Text(
                        [
                          titles,
                          if (lib.kind == null) l.libraryKindMissing,
                          if (lib.kind != null && audio) unit,
                          if (lib.busy) status,
                        ].join(' · '),
                        style: small,
                      ),
                    ],
                    if (overlap case final other?)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l.libraryOverlapCard(other),
                          style: const TextStyle(
                            color: Skin.danger,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (wide) ...[
                Tooltip(
                  message: l.libraryKindSettings,
                  child: TextButton(
                    onPressed: lib.busy
                        ? null
                        : () => onAction(LibraryAction.mode),
                    child: Text(mode, style: const TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 8),
                dot,
                const SizedBox(width: 6),
                Text(status, style: TextStyle(fontSize: 13, color: skin.body)),
                const SizedBox(width: 8),
                for (final (action, icon, label, on) in actions)
                  if (action != LibraryAction.mode)
                    IconButton(
                      tooltip: label,
                      icon: Icon(
                        icon,
                        color: action == LibraryAction.delete
                            ? skin.muted
                            : skin.accent,
                      ),
                      onPressed: on ? () => onAction(action) : null,
                    ),
              ] else
                PopupMenuButton<LibraryAction>(
                  tooltip: l.libraryActions,
                  icon: Icon(Icons.more_vert, color: skin.accent),
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    for (final (action, icon, label, on) in actions)
                      PopupMenuItem(
                        value: action,
                        enabled: on,
                        child: Row(
                          children: [
                            Icon(icon, size: 20),
                            const SizedBox(width: 12),
                            Flexible(child: Text(label)),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
