import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../core/app_settings.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../core/session.dart';
import '../core/texts.dart';
import '../offline/offline_page.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'admin_page.dart';
import 'book_page.dart' show formatBytes;
import 'home_page.dart';
import 'inbox_page.dart';
import 'shell.dart';

/// Profil: Darstellung, Sprache, Startseite, Passwörter, Abmelden.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final session = context.app.session;
    final settings = context.app.settings;
    final user = session.user!;
    final wide = MediaQuery.sizeOf(context).width >= Shell.wideBreakpoint;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.navProfile),
        leading: wide
            ? null
            : BackButton(onPressed: () => Shell.of(context)?.select(Area.home)),
      ),
      body: ListView(
        padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 16, vertical: 8),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.person_outline, color: skin.accent),
            title: Text(
              user.displayName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${user.username} · ${user.isAdmin ? l.admin : l.user}',
              style: TextStyle(color: skin.muted),
            ),
          ),
          if (!wide && user.isAdmin)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.settings_outlined),
              title: Text(l.navSettings),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const AdminPage())),
            ),
          // Admins finden den Eingang in den Einstellungen
          if (user.canUpload && !user.isAdmin)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.move_to_inbox_outlined),
              title: Text(l.inbox),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const InboxPage())),
            ),
          const SizedBox(height: 16),
          SectionHeading(l.appearance),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (a, label) in [
                (Appearance.system, l.themeSystem),
                (Appearance.light, l.themeLight),
                (Appearance.dark, l.themeDark),
                (Appearance.oled, l.themeOled),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: settings.appearance == a,
                  onSelected: (_) => settings.setAppearance(a),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.syncAppearance),
            value: settings.syncAppearance,
            onChanged: settings.setSyncAppearance,
          ),
          const SizedBox(height: 20),
          SectionHeading(l.languageSetting),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (code, label) in [
                (null, l.languageSystem),
                ('de', 'Deutsch'),
                ('en', 'English'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: settings.locale?.languageCode == code,
                  onSelected: (_) => settings.setLanguage(code),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.syncLanguage),
            value: settings.syncLanguage,
            onChanged: settings.setSyncLanguage,
          ),
          const SizedBox(height: 20),
          SectionHeading(l.contentSection),
          for (final (kind, label) in [
            (BookKind.comic, l.showComics),
            (BookKind.audiobook, l.showAudiobooks),
          ])
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              value: !settings.hiddenKinds.contains(kind),
              onChanged: (on) => settings.setKindShown(kind, on),
            ),
          const SizedBox(height: 20),
          SectionHeading(l.homeLibraries),
          const SizedBox(height: 4),
          const _HomeLibraries(),
          const SizedBox(height: 20),
          SectionHeading(l.security),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.password),
            title: Text(l.changePassword),
            onTap: () => _changePassword(context),
          ),
          const _DevicePassword(),
          if (context.offline != null) ...[
            const SizedBox(height: 20),
            SectionHeading(l.offlineBooks),
            const SizedBox(height: 4),
            const _OfflineTile(),
          ],
          const SizedBox(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.gavel_outlined),
            title: Text(l.licenses),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Cartarium',
              applicationVersion: appVersion,
            ),
          ),
          if (!Session.fixedServer)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.dns_outlined),
              title: Text(l.changeServer),
              subtitle: Text(
                session.serverUrl ?? '',
                style: TextStyle(color: skin.muted),
              ),
              onTap: session.changeServer,
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout, color: Skin.danger),
            title: Text(l.logout),
            onTap: () async {
              final count = context.offline?.books.length ?? 0;
              if (count == 0 ||
                  await confirm(
                    context,
                    l.logoutOffline(count),
                    action: l.logout,
                    danger: true,
                  ))
                await session.logout();
            },
          ),
          const SizedBox(height: 16),
          Text(
            [
              l.appVersion(appVersion),
              if (session.system != null)
                l.serverVersion(session.system!.version),
            ].join(' · '),
            style: TextStyle(color: skin.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final l = context.l;
    final current = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.changePassword),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: InputDecoration(labelText: l.currentPassword),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: next,
              obscureText: true,
              decoration: InputDecoration(labelText: l.newPassword),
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
    );
    final (c, n) = (current.text, next.text);
    current.dispose();
    next.dispose();
    if (ok == true && context.mounted)
      await run(
        context,
        () => context.repo.changePassword(c, n),
        success: l.saved,
      );
  }
}

/// Auswahl, welche Bibliotheken die Startseite zeigt (gespeichert am Server, gilt auf allen Geräten).
class _HomeLibraries extends StatelessWidget {
  const _HomeLibraries();

  @override
  Widget build(BuildContext context) => Loader<(List<Library>, Json)>(
    load: () async =>
        await (context.repo.libraries(), context.repo.preferences()).wait,
    builder: (context, data, reload) {
      final (libraries, prefs) = data;
      final hidden = {
        for (final id in prefs[hiddenLibrariesKey] as List? ?? const [])
          id as int,
      };
      return Column(
        children: [
          for (final lib in libraries)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(lib.name),
              value: !hidden.contains(lib.id),
              onChanged: (show) async {
                final next = {...hidden}..removeWhere((id) => id == lib.id);
                if (!show) next.add(lib.id);
                if (await run(
                  context,
                  () => context.repo.patchPreferences({
                    hiddenLibrariesKey: next.toList(),
                  }),
                )) {
                  reload();
                }
              },
            ),
        ],
      );
    },
  );
}

class _DevicePassword extends StatelessWidget {
  const _DevicePassword();

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Loader<bool>(
      load: context.repo.devicePasswordSet,
      builder: (context, configured, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tablet_android_outlined),
            title: Text(l.devicePassword),
            subtitle: Text(
              configured ? l.devicePasswordSet : l.devicePasswordNotSet,
              style: TextStyle(color: skin.muted),
            ),
            trailing: configured
                ? IconButton(
                    tooltip: l.removeDevicePassword,
                    icon: Icon(Icons.delete_outline, color: skin.muted),
                    onPressed: () async {
                      if (await run(context, context.repo.removeDevicePassword))
                        reload();
                    },
                  )
                : null,
            onTap: () async {
              final controller = TextEditingController();
              final ok = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(l.setDevicePassword),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l.devicePasswordHint,
                        style: TextStyle(color: skin.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: controller,
                        obscureText: true,
                        decoration: InputDecoration(labelText: l.password),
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
              );
              final pw = controller.text;
              controller.dispose();
              if (ok == true &&
                  context.mounted &&
                  await run(
                    context,
                    () => context.repo.setDevicePassword(pw),
                    success: l.saved,
                  )) {
                reload();
              }
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 56),
            child: Text(
              'OPDS: ${context.app.session.api.baseUrl.replaceFirst('/api/v1', '/opds')}  ·  KOReader: ${context.app.session.api.baseUrl.replaceFirst('/api/v1', '/koreader')}',
              style: TextStyle(color: skin.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineTile extends StatelessWidget {
  const _OfflineTile();

  @override
  Widget build(BuildContext context) {
    final store = context.offline!;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.offline_pin_outlined),
        title: Text(context.l.offlineBooks),
        subtitle: FutureBuilder<int>(
          future: store.sizeInBytes(),
          builder: (context, snap) => Text(
            context.l.offlineSize(
              store.books.length,
              formatBytes(snap.data ?? 0),
            ),
            style: TextStyle(color: context.skin.muted),
          ),
        ),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const OfflinePage())),
      ),
    );
  }
}
