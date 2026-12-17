import 'package:flutter/material.dart';

import '../core/scope.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

/// Regal wählen oder neu anlegen; intelligente Regale füllen sich selbst und fehlen hier.
Future<void> addToShelfSheet(BuildContext context, int bookId) async {
  final l = context.l;
  final repo = context.repo;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Loader(
        load: repo.shelves,
        builder: (context, shelves, reload) => ListView(
          shrinkWrap: true,
          children: [
            for (final s in shelves.where((s) => !s.smart))
              ListTile(
                leading: const Icon(Icons.collections_bookmark_outlined),
                title: Text(s.name),
                onTap: () async {
                  Navigator.pop(sheet);
                  await run(
                    context,
                    () => repo.addToShelf(s.id, bookId),
                    success: l.saved,
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(l.newShelf),
              onTap: () async {
                final name = await promptText(context, l.newShelf, l.shelfName);
                if (name == null || !context.mounted) return;
                Navigator.pop(sheet);
                await run(context, () async {
                  final shelf = await repo.createShelf(name);
                  await repo.addToShelf(shelf.id, bookId);
                }, success: l.saved);
              },
            ),
          ],
        ),
      ),
    ),
  );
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
