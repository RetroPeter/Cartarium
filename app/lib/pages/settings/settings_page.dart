import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../l10n/app_localizations.dart';
import '../../metadata/auto_match_review.dart';
import '../../metadata/editor_page.dart';
import '../../theme/skin.dart';
import '../admin_users.dart';
import '../inbox_page.dart';
import '../notebook_page.dart';
import '../stats_page.dart';
import '../shell.dart';
import 'about_page.dart';
import 'backups_page.dart';
import 'library_admin.dart';
import 'names_page.dart';
import 'personal.dart';
import 'server_forms.dart';
import 'tasks_page.dart';

enum SettingsGroup { personal, library, server, about }

/// Alle Einstellungen an einem Ort. Wer was sieht, hängt an den Rechten.
enum SettingsSection {
  account(SettingsGroup.personal, Icons.person_outline),
  view(SettingsGroup.personal, Icons.palette_outlined),
  reading(SettingsGroup.personal, Icons.menu_book_outlined),
  notebook(SettingsGroup.personal, Icons.sticky_note_2_outlined),
  stats(SettingsGroup.personal, Icons.insights_outlined),
  device(SettingsGroup.personal, Icons.smartphone_outlined),
  libraries(SettingsGroup.library, Icons.local_library_outlined),
  editor(SettingsGroup.library, Icons.edit_note),
  review(SettingsGroup.library, Icons.fact_check_outlined),
  inbox(SettingsGroup.library, Icons.move_to_inbox_outlined),
  duplicates(SettingsGroup.library, Icons.content_copy_outlined),
  names(SettingsGroup.library, Icons.label_outline),
  users(SettingsGroup.server, Icons.group_outlined),
  general(SettingsGroup.server, Icons.public),
  metadata(SettingsGroup.server, Icons.sell_outlined),
  connections(SettingsGroup.server, Icons.hub_outlined),
  tasks(SettingsGroup.server, Icons.receipt_long_outlined),
  backups(SettingsGroup.server, Icons.settings_backup_restore),
  about(SettingsGroup.about, Icons.info_outline);

  const SettingsSection(this.group, this.icon);
  final SettingsGroup group;
  final IconData icon;

  bool visibleTo(User user) => switch (this) {
    inbox => user.isAdmin || user.canUpload,
    editor || review => user.isAdmin || user.canEdit,
    _ when group == SettingsGroup.library || group == SettingsGroup.server =>
      user.isAdmin,
    _ => true,
  };

  String title(L l) => switch (this) {
    account => l.sectionAccount,
    view => l.sectionView,
    reading => l.readingSection,
    notebook => l.notebook,
    stats => l.statistics,
    device => l.sectionDevice,
    libraries => l.libraries,
    editor => l.navMetadata,
    review => l.reviewMatches,
    inbox => l.inbox,
    duplicates => l.sectionDuplicates,
    names => l.sectionNames,
    users => l.users,
    general => l.settingsGeneral,
    metadata => l.sectionMetadata,
    connections => l.sectionConnections,
    tasks => l.sectionTasks,
    backups => l.sectionBackups,
    about => l.sectionAbout,
  };

  String hint(L l) => switch (this) {
    account => l.sectionAccountHint,
    view => l.sectionViewHint,
    reading => l.readerSettingsHint,
    notebook => l.notebookHint,
    stats => l.statisticsHint,
    device => l.sectionDeviceHint,
    libraries => l.sectionLibrariesHint,
    editor => l.metadataEditorHint,
    review => l.reviewMatchesHint,
    inbox => l.inboxHint,
    duplicates => l.sectionDuplicatesHint,
    names => l.sectionNamesHint,
    users => l.usersHint,
    general => l.settingsGeneralHint,
    metadata => l.settingsInboxHint,
    connections => l.sectionConnectionsHint,
    tasks => l.sectionTasksHint,
    backups => l.sectionBackupsHint,
    about => l.sectionAboutHint,
  };

  /// Die Seite des Bereichs; jede bringt ihre eigene Titelleiste mit.
  Widget page() => switch (this) {
    account => const AccountPage(),
    view => const ViewPage(),
    reading => const ReadingPage(),
    notebook => const NotebookPage(),
    stats => const StatsPage(),
    device => const DevicePage(),
    libraries => const LibrariesPage(),
    editor => const MetadataEditorPage(),
    review => const AutoMatchReviewPage(),
    inbox => const InboxPage(),
    duplicates => const DuplicatesPage(),
    names => const NamesPage(),
    users => const UsersPage(),
    general => const ServerFormPage(ServerForm.general),
    metadata => const ServerFormPage(ServerForm.metadata),
    connections => const ServerFormPage(ServerForm.connections),
    tasks => const TasksPage(),
    backups => const BackupsPage(),
    about => const AboutPage(),
  };
}

String _groupTitle(L l, SettingsGroup g) => switch (g) {
  SettingsGroup.personal => l.groupPersonal,
  SettingsGroup.library => l.groupLibrary,
  SettingsGroup.server => l.groupServer,
  SettingsGroup.about => '',
};

/// Seiten mit Formularen melden hier, ob man sie verlassen darf (ungespeicherte Änderungen).
class LeaveGuard extends InheritedWidget {
  const LeaveGuard({super.key, required this.slot, required super.child});

  final ValueNotifier<Future<bool> Function()?> slot;

  static ValueNotifier<Future<bool> Function()?>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LeaveGuard>()?.slot;

  @override
  bool updateShouldNotify(LeaveGuard old) => slot != old.slot;
}

/// Einstellungen: am Handy eine Liste mit Gruppen (Tippen öffnet den Bereich),
/// auf großen Bildschirmen links die Bereiche, rechts der geöffnete.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  static const wideWidth = 760.0;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

/// Kurzer Stand neben einem Bereich, z. B. „3 neu“; `alert` hebt ihn hervor
typedef SectionStatus = ({String text, bool alert});

class _SettingsPageState extends State<SettingsPage> {
  var _current = SettingsSection.account;
  final _guard = ValueNotifier<Future<bool> Function()?>(null);
  late Future<Map<SettingsSection, SectionStatus>> _status = _loadStatus();

  /// Stand für die Leiste; jeder Teil darf einzeln fehlschlagen
  Future<Map<SettingsSection, SectionStatus>> _loadStatus() async {
    final l = context.l;
    final user = context.app.session.user!;
    final repo = context.repo;
    final api = context.app.session.api;
    final out = <SettingsSection, SectionStatus>{};
    Future<void> part(Future<void> Function() load) =>
        load().catchError((Object _) {});
    await Future.wait([
      if (SettingsSection.review.visibleTo(user))
        part(() async {
          final n = (await repo.autoMatchSummary()).review;
          if (n > 0)
            out[SettingsSection.review] = (
              text: l.statusReview(n),
              alert: true,
            );
        }),
      if (SettingsSection.inbox.visibleTo(user))
        part(() async {
          final n = (await repo.inbox()).length;
          if (n > 0)
            out[SettingsSection.inbox] = (text: l.statusNew(n), alert: true);
        }),
      if (user.isAdmin) ...[
        part(() async {
          final n = (await repo.missingBooks()).items.length;
          if (n > 0)
            out[SettingsSection.duplicates] = (
              text: l.statusMissing(n),
              alert: true,
            );
        }),
        part(() async {
          final settings = await api.get<Map<String, dynamic>>('/settings');
          bool set(String k) => '${settings[k] ?? ''}'.isNotEmpty;
          out[SettingsSection.connections] =
              set('smtp_host') || set('oidc_issuer')
              ? (text: l.statusConfigured, alert: false)
              : (text: l.statusOff, alert: false);
        }),
        part(() async {
          final (items, pending) = await repo.backups();
          if (pending) {
            out[SettingsSection.backups] = (
              text: l.statusRestorePending,
              alert: true,
            );
          } else if (items.isNotEmpty) {
            out[SettingsSection.backups] = (
              text: MaterialLocalizations.of(
                context,
              ).formatShortMonthDay(items.first.at),
              alert: false,
            );
          }
        }),
      ],
    ]);
    return out;
  }

  @override
  void dispose() {
    _guard.dispose();
    super.dispose();
  }

  Future<void> _select(SettingsSection s) async {
    if (s == _current) return;
    if (!(await _guard.value?.call() ?? true) || !mounted) return;
    setState(() {
      _current = s;
      // Was im Bereich erledigt wurde, soll sich in der Leiste zeigen
      _status = _loadStatus();
    });
  }

  Future<void> _open(SettingsSection s) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LeaveGuard(slot: ValueNotifier(null), child: s.page()),
      ),
    );
    if (mounted) setState(() => _status = _loadStatus());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final user = context.app.session.user!;
    final sections = [
      for (final s in SettingsSection.values)
        if (s.visibleTo(user)) s,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= SettingsPage.wideWidth;
        final list = [
          for (final (i, s) in sections.indexed) ...[
            if (i == 0 || sections[i - 1].group != s.group)
              _GroupHeading(_groupTitle(l, s.group), first: i == 0),
            FutureBuilder(
              future: _status,
              builder: (context, snap) => _SectionTile(
                section: s,
                status: snap.data?[s],
                selected: wide && s == _current,
                wide: wide,
                onTap: () => s == SettingsSection.editor
                    ? openMetadataEditor(context)
                    : wide
                    ? _select(s)
                    : _open(s),
              ),
            ),
          ],
        ];
        if (!wide) {
          return Scaffold(
            appBar: AppBar(
              title: Text(l.navSettings),
              // Am Handy gibt es unten keinen Eintrag: zurück zur Startseite
              leading: MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint
                  ? null
                  : BackButton(
                      onPressed: () => Shell.of(context)?.select(Area.home),
                    ),
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: list,
            ),
          );
        }
        final current = sections.contains(_current) ? _current : sections.first;
        return Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 290,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 8, 24),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                      child: Text(
                        l.navSettings,
                        style: TextStyle(
                          fontFamily: 'Cinzel',
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          color: context.skin.text,
                        ),
                      ),
                    ),
                    ...list,
                  ],
                ),
              ),
              VerticalDivider(width: 1, color: context.skin.line),
              Expanded(
                child: LeaveGuard(
                  slot: _guard,
                  // Eigener Navigator: Unterseiten (z. B. ein Benutzer) öffnen rechts
                  child: Navigator(
                    key: ValueKey(current),
                    onGenerateRoute: (_) =>
                        MaterialPageRoute(builder: (_) => current.page()),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.title, {required this.first});

  final String title;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(12, first ? 12 : 24, 0, 8),
    child: title.isEmpty
        ? const SizedBox(height: 1)
        : Text(
            title.toUpperCase(),
            style: TextStyle(
              fontFamily: 'Cinzel',
              fontSize: 11,
              letterSpacing: 1.6,
              color: context.skin.muted,
            ),
          ),
  );
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.status,
    required this.selected,
    required this.wide,
    required this.onTap,
  });

  final SettingsSection section;
  final SectionStatus? status;
  final bool selected;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final tile = ListTile(
      selected: selected,
      selectedTileColor: skin.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? skin.line : Colors.transparent),
      ),
      leading: Icon(section.icon, color: skin.accent),
      title: Text(
        section.title(l),
        style: TextStyle(
          color: skin.text,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      // Am Handy mit kurzer Beschreibung, wie die bisherigen Kacheln
      subtitle: wide
          ? null
          : Text(
              section.hint(l),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: skin.muted, fontSize: 13),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status case final st?)
            Text(
              st.text,
              style: TextStyle(
                fontSize: 12,
                color: st.alert ? skin.accent : skin.muted,
                fontWeight: st.alert ? FontWeight.w600 : null,
              ),
            ),
          if (!wide) const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
    return wide
        ? Padding(padding: const EdgeInsets.only(bottom: 2), child: tile)
        : Card(
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: tile,
            ),
          );
  }
}
