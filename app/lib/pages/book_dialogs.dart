import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

/// Regale des Buchs: ein Tipp legt es hinein oder nimmt es heraus; neue Regale
/// lassen sich anlegen. Intelligente Regale füllen sich selbst und fehlen hier.
Future<void> shelvesSheet(BuildContext context, int bookId) async {
  final repo = context.repo;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Loader(
        load: () => repo.shelves(bookId: bookId),
        builder: (context, shelves, reload) =>
            _ShelfChecks(shelves: shelves, bookId: bookId, reload: reload),
      ),
    ),
  );
}

class _ShelfChecks extends StatefulWidget {
  const _ShelfChecks({
    required this.shelves,
    required this.bookId,
    required this.reload,
  });

  final List<Shelf> shelves;
  final int bookId;
  final VoidCallback reload;

  @override
  State<_ShelfChecks> createState() => _ShelfChecksState();
}

class _ShelfChecksState extends State<_ShelfChecks> {
  /// Regale mit dem Buch; ein Tipp ändert sofort das Häkchen, misslingt es, kommt es zurück
  late Set<int> _inside = _seed();

  Set<int> _seed() => {
    for (final s in widget.shelves)
      if (s.hasBook) s.id,
  };

  @override
  void didUpdateWidget(_ShelfChecks old) {
    super.didUpdateWidget(old);
    if (old.shelves != widget.shelves) _inside = _seed();
  }

  Future<void> _toggle(Shelf s, bool on) async {
    final repo = context.repo;
    setState(() => on ? _inside.add(s.id) : _inside.remove(s.id));
    final ok = await run(
      context,
      () => on
          ? repo.addToShelf(s.id, widget.bookId)
          : repo.removeFromShelf(s.id, widget.bookId),
    );
    if (!ok && mounted) {
      setState(() => on ? _inside.remove(s.id) : _inside.add(s.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final repo = context.repo;
    return ListView(
      shrinkWrap: true,
      children: [
        for (final s in widget.shelves.where((s) => !s.smart))
          CheckboxListTile(
            value: _inside.contains(s.id),
            secondary: const Icon(Icons.collections_bookmark_outlined),
            title: Text(s.name),
            onChanged: (on) => _toggle(s, on!),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: Text(l.newShelf),
          onTap: () async {
            final name = await promptText(context, l.newShelf, l.shelfName);
            if (name == null || !context.mounted) return;
            final ok = await run(context, () async {
              final shelf = await repo.createShelf(name);
              await repo.addToShelf(shelf.id, widget.bookId);
            });
            if (ok) widget.reload();
          },
        ),
      ],
    );
  }
}

/// Einfache Texteingabe; `null` bei Abbruch oder leerem Text.
Future<String?> promptText(
  BuildContext context,
  String title,
  String label, {
  String initial = '',
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(context.l.ok),
        ),
      ],
    ),
  );
  controller.dispose();
  final text = result?.trim();
  return (text == null || text.isEmpty) ? null : text;
}

Future<void> sendToReaderDialog(BuildContext context, int bookId) async {
  final l = context.l;
  final to = await promptText(
    context,
    l.sendToReader,
    l.recipient,
    initial: context.app.session.user?.email ?? '',
  );
  if (to == null || !context.mounted) return;
  await run(
    context,
    () => context.repo.sendToReader(bookId, to),
    success: l.sent,
  );
}

/// Lese- oder Hörsitzung nachtragen: Tag und Dauer in Minuten. `true`, wenn gespeichert.
Future<bool> addSessionDialog(
  BuildContext context,
  int bookId,
  String title,
) async {
  final l = context.l;
  final repo = context.repo;
  var day = DateTime.now();
  final minutes = TextEditingController(text: '30');
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Text(
                MaterialLocalizations.of(context).formatMediumDate(day),
              ),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: day,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => day = picked);
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: minutes,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l.sessionMinutes),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.save),
          ),
        ],
      ),
    ),
  );
  final length = int.tryParse(minutes.text.trim());
  minutes.dispose();
  if (ok != true || length == null || length <= 0 || !context.mounted)
    return false;
  // Sitzung beginnt mittags des gewählten Tags, damit Zeitzonen den Tag nicht verschieben
  final start = DateTime(day.year, day.month, day.day, 12);
  return run(
    context,
    () => repo.addSession(bookId, start, Duration(minutes: length)),
    success: l.saved,
  );
}
