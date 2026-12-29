import 'dart:async';

import 'package:flutter/material.dart' hide Page;

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../l10n/app_localizations.dart';
import '../../metadata/auto_match_review.dart';
import '../../metadata/match_panel.dart' show providerName;
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../../widgets/pager.dart';

/// Aufgaben (Einlesen, Metadatenabgleich) und Protokoll der Änderungen.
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
            const _RunningTasks(),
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

/// Was gerade läuft; fragt alle paar Sekunden neu, solange die Seite offen ist
class _RunningTasks extends StatefulWidget {
  const _RunningTasks();

  @override
  State<_RunningTasks> createState() => _RunningTasksState();
}

typedef _Running = ({
  List<String> scanning,
  int reread,
  AutoMatchSummary match,
});

class _RunningTasksState extends State<_RunningTasks> {
  _Running? _now;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = context.repo;
    try {
      final (jobs, libraries, match) = await (
        repo.jobs(),
        repo.libraries(),
        repo.autoMatchSummary(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _now = (
          scanning: [
            for (final lib in libraries)
              if (jobs.scanning.contains(lib.id)) lib.name,
          ],
          reread: jobs.reread,
          match: match,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final now = _now;
    if (now == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : ErrorView(_error!, onRetry: _load);
    }
    final match = now.match;
    Widget tile(
      IconData icon,
      String title, {
      String? sub,
      VoidCallback? tap,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: skin.accent),
      title: Text(title),
      subtitle: sub == null
          ? null
          : Text(sub, style: TextStyle(color: skin.muted)),
      trailing: tap == null
          ? null
          : Icon(Icons.chevron_right, color: skin.muted),
      onTap: tap,
    );
    final time = MaterialLocalizations.of(context);
    return Column(
      children: [
        if (now.scanning.isNotEmpty)
          tile(Icons.sync, l.scanningLibraries(now.scanning.join(', '))),
        if (match.pending > 0)
          tile(
            Icons.manage_search,
            match.currentLibrary == null
                ? l.taskAutoMatch(match.pending)
                : l.taskAutoMatchIn(match.currentLibrary!, match.pending),
            sub: match.paused.isEmpty
                ? null
                : [
                    for (final p in match.paused)
                      l.taskAutoMatchPaused(
                        providerName(p.provider),
                        time.formatTimeOfDay(TimeOfDay.fromDateTime(p.until)),
                      ),
                  ].join(' · '),
            tap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AutoMatchReviewPage(),
              ),
            ),
          ),
        if (now.reread > 0)
          tile(
            Icons.auto_stories_outlined,
            l.taskReread(now.reread),
            sub: l.taskRereadHint,
          ),
        if (now.scanning.isEmpty && match.pending == 0 && now.reread == 0)
          tile(Icons.check_circle_outline, l.noRunningTasks),
      ],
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
  'auto_match_run' => l.auditAutoMatchRun,
  'auto_match_cleared' => l.auditAutoMatchCleared,
  'auto_match_setting' => l.auditAutoMatchSetting,
  'auto_match_accept' => l.auditAutoMatchAccept,
  'auto_match_accept_all' => l.auditAutoMatchAcceptAll,
  'auto_match_undo' => l.auditAutoMatchUndo,
  'metadata_bulk_edit' => l.auditMetadataBulkEdit,
  'metadata_written_to_file' => l.auditWrittenToFile,
  'missing_books_deleted' => l.auditMissingDeleted,
  'name_removed' => l.auditNameRemoved,
  'library_reread' => l.auditLibraryReread,
  'comics_converted' => l.auditComicsConverted,
  'comics_not_converted' => l.auditComicsNotConverted,
  'book_sent' => l.auditBookSent,
  'email_test' => l.auditEmailTest,
  _ => action,
};
