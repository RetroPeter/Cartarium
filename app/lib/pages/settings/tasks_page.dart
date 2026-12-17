import 'package:flutter/material.dart' hide Page;

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../../widgets/pager.dart';

/// Aufgaben (welche Bibliothek wird gerade eingelesen) und Protokoll der Änderungen.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late final _log = Pager<AuditEntry>(context.repo.auditLog)..more();

  @override
  void dispose() {
    _log.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(title: Text(l.sectionTasks)),
      body: ListenableBuilder(
        listenable: _log,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionHeading(l.runningTasks),
            Loader<(List<int>, List<Library>)>(
              load: () async {
                final repo = context.repo;
                return (await repo.scanningLibraries(), await repo.libraries());
              },
              builder: (context, data, _) {
                final (scanning, libraries) = data;
                final names = [
                  for (final lib in libraries)
                    if (scanning.contains(lib.id)) lib.name,
                ];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    names.isEmpty ? Icons.check_circle_outline : Icons.sync,
                    color: skin.accent,
                  ),
                  title: Text(
                    names.isEmpty
                        ? l.noRunningTasks
                        : l.scanningLibraries(names.join(', ')),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            SectionHeading(l.auditLog),
            const SizedBox(height: 4),
            for (final e in _log.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${_action(l, e.action)} · ${e.detail}'),
                subtitle: Text(
                  '${MaterialLocalizations.of(context).formatShortDate(e.at)} '
                  '${TimeOfDay.fromDateTime(e.at).format(context)} · ${e.username ?? '–'}',
                  style: TextStyle(color: skin.muted),
                ),
              ),
            if (_log.loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_log.error != null)
              ErrorView(_log.error!, onRetry: _log.more)
            else if (!_log.done)
              TextButton(onPressed: _log.more, child: Text(l.loadMore))
            else if (_log.items.isEmpty)
              Text(l.auditEmpty, style: TextStyle(color: skin.muted)),
          ],
        ),
      ),
    );
  }
}

String _action(L l, String action) => switch (action) {
  'book_delete' => l.auditBookDelete,
  'file_replaced' => l.auditFileReplaced,
  'inbox_delete' => l.auditInboxDelete,
  'inbox_import' => l.auditInboxImport,
  'metadata_edit' => l.auditMetadataEdit,
  'missing_books_ignored' => l.auditMissingIgnored,
  'oidc_user_created' => l.auditOidcUser,
  'settings_changed' => l.auditSettings,
  'upload' => l.auditUpload,
  'name_renamed' => l.auditNameRenamed,
  'backup_created' => l.auditBackupCreated,
  'backup_restore_staged' => l.auditBackupRestore,
  'backup_restore_cancelled' => l.auditBackupCancel,
  _ => action,
};
