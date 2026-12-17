import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../book_page.dart' show formatBytes;

/// Sicherungen der Server-Datenbank: automatisch nachts und nach Änderungen, dazu von Hand.
class BackupsPage extends StatelessWidget {
  const BackupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final repo = context.repo;
    return Scaffold(
      appBar: AppBar(title: Text(l.sectionBackups)),
      body: Loader<(List<BackupFile>, bool)>(
        load: repo.backups,
        builder: (context, data, reload) {
          final (items, pending) = data;
          Future<void> act(Future<void> Function() action, String done) async {
            if (await run(context, action, success: done)) reload();
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l.backupsIntro, style: TextStyle(color: skin.muted)),
              const SizedBox(height: 12),
              if (pending)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.restart_alt, color: skin.accent),
                    title: Text(l.backupRestorePending),
                    trailing: TextButton(
                      onPressed: () =>
                          act(repo.cancelRestore, l.backupRestoreCancelled),
                      child: Text(l.cancel),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => act(repo.createBackup, l.backupCreated),
                  icon: const Icon(Icons.save_outlined),
                  label: Text(l.backupNow),
                ),
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                Text(l.backupsEmpty, style: TextStyle(color: skin.muted)),
              for (final b in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(
                    '${MaterialLocalizations.of(context).formatShortDate(b.at)} '
                    '${TimeOfDay.fromDateTime(b.at).format(context)}',
                  ),
                  subtitle: Text(
                    '${_kind(l, b.kind)} · ${formatBytes(b.size)}',
                    style: TextStyle(color: skin.muted),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      if (await confirm(
                            context,
                            l.backupRestoreConfirm,
                            action: l.backupRestore,
                            danger: true,
                          ) &&
                          context.mounted) {
                        await act(
                          () => repo.restoreBackup(b.name),
                          l.backupRestoreStaged,
                        );
                      }
                    },
                    child: Text(l.backupRestore),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

String _kind(L l, String kind) => switch (kind) {
  'nightly' => l.backupNightly,
  'change' => l.backupChange,
  'manual' => l.backupManual,
  'before-restore' => l.backupBeforeRestore,
  _ => kind,
};
