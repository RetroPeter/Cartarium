import 'dart:async';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';
import 'admin_users.dart';
import 'shell.dart';

/// Verwaltung (nur Admins): fehlende Bücher, Bibliotheken, Benutzer, Doppelte, Server.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    final pad = wide ? 40.0 : 16.0;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.navSettings),
        toolbarHeight: wide ? 84 : null,
        titleSpacing: wide ? 40 : null,
        titleTextStyle: wide
            ? TextStyle(
                fontFamily: 'Cinzel',
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: context.skin.text,
              )
            : null,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(pad, 8, pad, 40),
        children: [
          const _MissingBooks(),
          const SizedBox(height: 28),
          SectionHeading(l.libraries),
          const SizedBox(height: 14),
          const _Libraries(),
          const SizedBox(height: 28),
          SectionHeading(l.server),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _Tile(
                Icons.group_outlined,
                l.users,
                l.usersHint,
                () => _push(context, const UsersPage()),
              ),
              _Tile(
                Icons.content_copy_outlined,
                l.duplicates,
                l.duplicatesHint,
                () => _push(context, const DuplicatesPage()),
              ),
              _Tile(
                Icons.tune,
                l.serverSettings,
                l.serverSettingsHint,
                () => _push(context, const ServerSettingsPage()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.title, this.subtitle, this.onTap);

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return SizedBox(
      width: 340,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Icon(icon, color: skin.accent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(color: skin.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: skin.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hinweis „N Bücher nicht mehr vorhanden“ mit Ignorieren, Alle löschen und Liste.
class _MissingBooks extends StatefulWidget {
  const _MissingBooks();

  @override
  State<_MissingBooks> createState() => _MissingBooksState();
}

class _MissingBooksState extends State<_MissingBooks> {
  late Future<MissingBooks> _future = context.repo.missingBooks();
  bool _expanded = false;

  void _reload() => setState(() => _future = context.repo.missingBooks());

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return FutureBuilder<MissingBooks>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        // Nur zeigen, wenn seit dem letzten „Ignorieren“ etwas dazugekommen ist
        if (data == null || data.unacknowledged == 0)
          return const SizedBox.shrink();
        final count = data.items.length;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          decoration: BoxDecoration(
            color: skin.warnBackground,
            border: Border.all(color: skin.warnLine),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: skin.accent,
                    size: 26,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.missingTitle(count),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.missingBody,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (await run(context, context.repo.ignoreMissing))
                        _reload();
                    },
                    icon: const Icon(Icons.visibility_off_outlined),
                    label: Text(l.ignore),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Skin.danger,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      if (!await confirm(
                        context,
                        l.deleteMissingConfirm(count),
                        action: l.deleteAll,
                        danger: true,
                      ))
                        return;
                      if (context.mounted &&
                          await run(
                            context,
                            () => context.repo.deleteMissing(),
                          ))
                        _reload();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l.deleteAll),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(_expanded ? l.hideList : l.showList),
                ),
              ),
              if (_expanded)
                for (final b in data.items)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.path ?? b.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ),
                      IconButton(
                        tooltip: l.delete,
                        icon: Icon(
                          Icons.delete_outline,
                          color: skin.muted,
                          size: 20,
                        ),
                        onPressed: () async {
                          if (!await confirm(
                            context,
                            l.deleteMissingConfirm(1),
                            action: l.delete,
                            danger: true,
                          ))
                            return;
                          if (context.mounted &&
                              await run(
                                context,
                                () => context.repo.deleteMissing(id: b.id),
                              ))
                            _reload();
                        },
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

/// Bibliotheken mit Scan-Status. Läuft ein Scan, wird alle paar Sekunden nachgesehen –
/// nicht öfter, damit eine offene Seite den Server bei großen Scans nicht beschäftigt.
class _Libraries extends StatefulWidget {
  const _Libraries();

  @override
  State<_Libraries> createState() => _LibrariesState();
}

class _LibrariesState extends State<_Libraries> {
  List<Library>? _libraries;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final libs = await context.repo.libraries();
      if (!mounted) return;
      setState(() {
        _libraries = libs;
        _error = null;
      });
      _poll?.cancel();
      if (libs.any((l) => l.scanning))
        _poll = Timer(const Duration(seconds: 4), _load);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _add() async {
    final l = context.l;
    final name = TextEditingController();
    final paths = TextEditingController(text: '/books');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.addLibrary),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: l.libraryName),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: paths,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: l.libraryPaths,
                  helperText: l.libraryPathsHint,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.add),
          ),
        ],
      ),
    );
    final n = name.text.trim();
    final p = paths.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    name.dispose();
    paths.dispose();
    if (ok != true || !mounted) return;
    if (await run(context, () => context.repo.createLibrary(n, p))) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    if (_error != null) return ErrorView(_error!, onRetry: _load);
    final libs = _libraries;
    if (libs == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final lib in libs)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lib.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lib.paths.join(', ')} · ${l.bookCount(lib.bookCount)}',
                          style: TextStyle(color: skin.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: lib.scanning ? skin.accent : Skin.ok,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          lib.scanning ? l.scanning : l.ready,
                          style: TextStyle(fontSize: 13, color: skin.body),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l.scanNow,
                    icon: Icon(Icons.refresh, color: skin.accent),
                    onPressed: lib.scanning
                        ? null
                        : () async {
                            if (await run(
                              context,
                              () => context.repo.scanLibrary(lib.id),
                            ))
                              _load();
                          },
                  ),
                  IconButton(
                    tooltip: l.delete,
                    icon: Icon(Icons.delete_outline, color: skin.muted),
                    onPressed: () async {
                      if (!await confirm(
                        context,
                        l.deleteLibraryConfirm(lib.name),
                        action: l.delete,
                        danger: true,
                      ))
                        return;
                      if (context.mounted &&
                          await run(
                            context,
                            () => context.repo.deleteLibrary(lib.id),
                          ))
                        _load();
                    },
                  ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: Text(l.addLibrary),
        ),
      ],
    );
  }
}

/// Mögliche Doppelte (gleiche ISBN oder gleicher Titel und Autor).
class DuplicatesPage extends StatelessWidget {
  const DuplicatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(title: Text(l.duplicates)),
      body: Loader<List<(DuplicateGroup, List<BookDetail>)>>(
        load: () async {
          final repo = context.repo;
          final groups = await repo.duplicates();
          return [
            for (final g in groups.take(100))
              (g, await Future.wait(g.bookIds.map(repo.book))),
          ];
        },
        builder: (context, groups, reload) => groups.isEmpty
            ? EmptyView(l.noDuplicates)
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final (g, books) in groups)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              g.reason == 'isbn'
                                  ? l.duplicateIsbn
                                  : l.duplicateTitle,
                              style: TextStyle(color: skin.muted, fontSize: 12),
                            ),
                            for (final b in books)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(b.title),
                                subtitle: Text(
                                  [b.authorLine, ?b.format].join(' · '),
                                  style: TextStyle(color: skin.muted),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    openBook(context, b.id, onChanged: reload),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Server-Einstellungen: Eingang, Benennung, E-Mail, OIDC. Geheime Werte kommen nur als ******** zurück.
class ServerSettingsPage extends StatefulWidget {
  const ServerSettingsPage({super.key});

  @override
  State<ServerSettingsPage> createState() => _ServerSettingsPageState();
}

class _ServerSettingsPageState extends State<ServerSettingsPage> {
  static const _secret = '********';
  final _controllers = <String, TextEditingController>{};
  late final Future<Map<String, dynamic>> _future = context.app.session.api
      .get<Map<String, dynamic>>('/settings');

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(Map<String, dynamic> original) async {
    final changes = <String, String>{
      for (final e in _controllers.entries)
        if (e.value.text != (original[e.key] ?? '') && e.value.text != _secret)
          e.key: e.value.text.trim(),
    };
    if (changes.isEmpty) return;
    await run(
      context,
      () => context.app.session.api.patch<void>('/settings', changes),
      success: context.l.saved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final labels = {
      'public_url': l.settingPublicUrl,
      'inbox_path': l.settingInbox,
      'naming_pattern': l.settingNaming,
      'smtp_host': 'SMTP-Server',
      'smtp_port': 'SMTP-Port',
      'smtp_username': l.settingSmtpUser,
      'smtp_password': l.settingSmtpPassword,
      'smtp_from': l.settingSmtpFrom,
      'oidc_issuer': 'OIDC Issuer',
      'oidc_client_id': 'OIDC Client-ID',
      'oidc_client_secret': 'OIDC Client-Secret',
      'oidc_button_label': l.settingOidcLabel,
      'offline_max_days': l.settingOfflineDays,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.serverSettings)),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(snap.error!);
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final data = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final e in labels.entries) ...[
                TextField(
                  controller: _controllers.putIfAbsent(
                    e.key,
                    () => TextEditingController(
                      text: data[e.key] as String? ?? '',
                    ),
                  ),
                  obscureText:
                      e.key.contains('password') || e.key.contains('secret'),
                  decoration: InputDecoration(labelText: e.value),
                ),
                const SizedBox(height: 14),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: () => _save(data),
                  child: Text(l.save),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
