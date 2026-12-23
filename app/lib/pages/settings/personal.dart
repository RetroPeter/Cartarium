import 'package:flutter/material.dart';

import '../../audio/sleep_schedule.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/scope.dart';
import '../../core/session.dart';
import '../../core/texts.dart';
import '../../offline/book_cache.dart';
import '../../offline/offline_page.dart';
import '../../reader/reader_sheets.dart';
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../book_page.dart' show formatBytes;
import '../fonts_page.dart';
import '../home_layout.dart';
import '../shell.dart' show Area, Shell, orderedAreas, areaIcon, areaLabel;
import '../home_page.dart' show hiddenLibrariesKey;

/// Einstellungsseite mit Titelleiste und Inhalt in einer Spalte
class _Page extends StatelessWidget {
  const _Page(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: children,
    ),
  );
}

/// Konto: wer bin ich, Passwort, Gerätepasswort (OPDS/KOReader), Server, Abmelden
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final session = context.app.session;
    final user = session.user!;
    return _Page(l.sectionAccount, [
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
        trailing: const Icon(Icons.edit_outlined),
        onTap: () => _editProfile(
          context,
          l.displayName,
          user.displayName,
          (v) => context.repo.updateProfile(displayName: v),
        ),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.alternate_email),
        title: Text(l.ownEmail),
        subtitle: Text(
          user.email ?? l.ownEmailHint,
          style: TextStyle(color: skin.muted),
        ),
        trailing: const Icon(Icons.edit_outlined),
        onTap: () => _editProfile(
          context,
          l.ownEmail,
          user.email ?? '',
          (v) => context.repo.updateProfile(email: v),
          allowEmpty: true,
        ),
      ),
      const SizedBox(height: 16),
      SectionHeading(l.security),
      const SizedBox(height: 4),
      if (user.isAdmin || user.canChangePassword)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.password),
          title: Text(l.changePassword),
          onTap: () => _changePassword(context),
        ),
      const _DevicePassword(),
      const SizedBox(height: 16),
      if (!Session.fixedServer)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dns_outlined),
          title: Text(l.changeServer),
          subtitle: Text(
            session.serverUrl ?? '',
            style: TextStyle(color: skin.muted),
          ),
          onTap: () => _leave(context, l.changeServer, session.changeServer),
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.logout, color: Skin.danger),
        title: Text(l.logout),
        onTap: () => _leave(context, l.logout, session.logout),
      ),
    ]);
  }

  /// Abmelden und Server wechseln löschen die offline gespeicherten Bücher: vorher fragen
  static Future<void> _leave(
    BuildContext context,
    String action,
    Future<void> Function() leave,
  ) async {
    final count = context.offline?.books.length ?? 0;
    if (count == 0 ||
        await confirm(
          context,
          context.l.logoutOffline(count),
          action: action,
          danger: true,
        ))
      await leave();
  }
}

/// Ansicht: Darstellung, Sprache, ausgeblendete Inhalte, Startseite
class ViewPage extends StatelessWidget {
  const ViewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    final kinds = [
      (BookKind.ebook, l.hideEbooks),
      (BookKind.comic, l.hideComics),
      (BookKind.audiobook, l.hideAudiobooks),
      // Nur wer Hörspiele hat, kann sie ausblenden
      if (Shell.of(context)?.hasAudio(BookKind.audiodrama) ?? false)
        (BookKind.audiodrama, l.hideAudiodramas),
    ];
    Widget chips<T>(
      List<(T, String)> options,
      T selected,
      ValueChanged<T> pick,
    ) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            onSelected: (_) => pick(value),
          ),
      ],
    );
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => _Page(l.sectionView, [
        SectionHeading(l.appearance),
        const SizedBox(height: 10),
        chips(
          [
            (Appearance.system, l.themeSystem),
            (Appearance.light, l.themeLight),
            (Appearance.dark, l.themeDark),
            (Appearance.oled, l.themeOled),
          ],
          settings.appearance,
          settings.setAppearance,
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
        chips<String?>(
          [(null, l.languageSystem), ('de', 'Deutsch'), ('en', 'English')],
          settings.locale?.languageCode,
          settings.setLanguage,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.syncLanguage),
          value: settings.syncLanguage,
          onChanged: settings.setSyncLanguage,
        ),
        const SizedBox(height: 20),
        SectionHeading(l.contentSection),
        for (final (kind, label) in kinds)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            value: settings.hiddenKinds.contains(kind),
            // Eine Art bleibt immer sichtbar, sonst wäre die Bibliothek leer
            onChanged:
                settings.hiddenKinds.contains(kind) ||
                    kinds
                            .where((k) => !settings.hiddenKinds.contains(k.$1))
                            .length >
                        1
                ? (hide) => settings.setKindShown(kind, !hide)
                : null,
          ),
        Text(l.hideKindsLast, style: TextStyle(color: context.skin.muted)),
        const SizedBox(height: 20),
        SectionHeading(l.autoReadSection),
        for (final audio in [false, true])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              audio
                  ? l.autoHeardAt(settings.heardAt)
                  : l.autoReadAt(settings.readAt),
            ),
            subtitle: Slider(
              min: 80,
              max: 100,
              divisions: 20,
              value: (audio ? settings.heardAt : settings.readAt).toDouble(),
              label: '${audio ? settings.heardAt : settings.readAt} %',
              onChanged: (v) => settings.setReadAt(v.round(), audio: audio),
            ),
          ),
        const SizedBox(height: 20),
        SectionHeading(l.sleepTimer),
        ..._autoSleep(context),
        const SizedBox(height: 20),
        SectionHeading(l.homeLibraries),
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.reorder),
          title: Text(l.orderNavigation),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => const _NavigationOrder(),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dashboard_customize_outlined),
          title: Text(l.customizeHome),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const HomeLayoutPage()),
          ),
        ),
        const _HomeLibraries(),
      ]),
    );
  }

  List<Widget> _autoSleep(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    final schedule = settings.autoSleep;
    Widget time(String label, int minutes, SleepSchedule Function(int) change) {
      final value = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        trailing: Text(
          value.format(context),
          style: const TextStyle(fontSize: 16),
        ),
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: value);
          if (t != null)
            await settings.setAutoSleep(change(t.hour * 60 + t.minute));
        },
      );
    }

    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.autoSleep),
        subtitle: Text(l.autoSleepHint),
        value: schedule != null,
        onChanged: (on) =>
            settings.setAutoSleep(on ? const SleepSchedule() : null),
      ),
      if (schedule != null) ...[
        time(l.autoSleepFrom, schedule.from, (v) => schedule.copyWith(from: v)),
        time(l.autoSleepTo, schedule.to, (v) => schedule.copyWith(to: v)),
        Wrap(
          spacing: 8,
          children: [
            for (final m in SleepSchedule.durations)
              ChoiceChip(
                label: Text(l.sleepMinutes(m)),
                selected: m == schedule.minutes,
                onSelected: (_) =>
                    settings.setAutoSleep(schedule.copyWith(minutes: m)),
              ),
          ],
        ),
      ],
    ];
  }
}

/// Lesen: die Lese-Einstellungen für alle Bücher und eigene Schriften
class ReadingPage extends StatelessWidget {
  const ReadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.readingSection),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const FontsPage())),
            icon: const Icon(Icons.font_download_outlined),
            label: Text(l.ownFonts),
          ),
        ],
      ),
      body: Loader<List<ReaderFontFile>>(
        load: () => context.repo.fonts().catchError((_) => <ReaderFontFile>[]),
        builder: (context, fonts, _) => ReaderSettingsPanel(
          prefs: settings.readerPrefs,
          kinds: ReaderKind.values.toSet(),
          fonts: fonts,
          onChanged: settings.setReaderPrefs,
        ),
      ),
    );
  }
}

/// Dieses Gerät: Zwischenspeicher und offline gespeicherte Bücher
class DevicePage extends StatelessWidget {
  const DevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final session = context.app.session;
    return _Page(l.sectionDevice, [
      if (session.cache != null) _CacheTile(session.cache!),
      if (context.offline != null) const _OfflineTile(),
      if (session.cache == null && context.offline == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            l.deviceWebHint,
            style: TextStyle(color: context.skin.muted),
          ),
        ),
    ]);
  }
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

/// Buch-Zwischenspeicher: Größe wählen, Belegung sehen, leeren
class _CacheTile extends StatefulWidget {
  const _CacheTile(this.cache);

  final BookCache cache;

  @override
  State<_CacheTile> createState() => _CacheTileState();
}

class _CacheTileState extends State<_CacheTile> {
  static const _sizes = [0, 250, 500, 1024, 2048, 5120];
  late Future<int> _used = widget.cache.sizeInBytes();

  String _label(int mb) =>
      mb == 0 ? context.l.cacheOff : formatBytes(mb * 1024 * 1024);

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.cached),
      title: Text(l.bookCache),
      subtitle: FutureBuilder<int>(
        future: _used,
        builder: (context, snap) => Text(
          l.bookCacheUsed(formatBytes(snap.data ?? 0)),
          style: TextStyle(color: context.skin.muted),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButton<int>(
            value: _sizes.contains(settings.cacheMb) ? settings.cacheMb : 1024,
            underline: const SizedBox.shrink(),
            items: [
              for (final mb in _sizes)
                DropdownMenuItem(value: mb, child: Text(_label(mb))),
            ],
            onChanged: (mb) async {
              if (mb == null) return;
              await settings.setCacheMb(mb);
              await (mb == 0
                  ? widget.cache.clear()
                  : widget.cache.trim(mb * 1024 * 1024));
              if (mounted) setState(() => _used = widget.cache.sizeInBytes());
            },
          ),
          IconButton(
            tooltip: l.clearCache,
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () async {
              await widget.cache.clear();
              if (mounted) setState(() => _used = widget.cache.sizeInBytes());
            },
          ),
        ],
      ),
    );
  }
}

Future<void> _editProfile(
  BuildContext context,
  String label,
  String initial,
  Future<void> Function(String) save, {
  bool allowEmpty = false,
}) async {
  final controller = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(label),
      content: TextField(
        controller: controller,
        autofocus: true,
        onSubmitted: (v) => Navigator.pop(dialog, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(context.l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, controller.text),
          child: Text(context.l.save),
        ),
      ],
    ),
  );
  controller.dispose();
  final text = value?.trim();
  if (text == null || (text.isEmpty && !allowEmpty) || !context.mounted) return;
  final session = context.app.session;
  if (await run(context, () => save(text), success: context.l.saved))
    await session.refreshAccount();
}

/// Reihenfolge der Bereiche in Seitenleiste und unterer Leiste
class _NavigationOrder extends StatelessWidget {
  const _NavigationOrder();

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    return AlertDialog(
      title: Text(l.orderNavigation),
      content: SizedBox(
        width: 360,
        height: 480,
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final areas = orderedAreas(settings.sidebarOrder);
            final hidden = settings.hiddenAreas;
            final list = ReorderableListView(
              buildDefaultDragHandles: false,
              onReorder: (from, to) {
                final next = [...areas];
                final a = next.removeAt(from);
                next.insert(to > from ? to - 1 : to, a);
                settings.setSidebarOrder([for (final x in next) x.name]);
              },
              children: [
                for (final (i, a) in areas.indexed)
                  ReorderableDelayedDragStartListener(
                    key: ValueKey(a),
                    index: i,
                    child: ListTile(
                      leading: Icon(areaIcon(a)),
                      title: Text(areaLabel(l, a)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Start und Bibliothek bleiben: Von dort erreicht man alles
                          if (a != Area.home && a != Area.library)
                            Semantics(
                              label: l.showInMenu(areaLabel(l, a)),
                              child: Switch(
                                value: !hidden.contains(a.name),
                                onChanged: (on) => settings.setHiddenAreas(
                                  on
                                      ? hidden.difference({a.name})
                                      : hidden.union({a.name}),
                                ),
                              ),
                            ),
                          DragHandle(i),
                        ],
                      ),
                    ),
                  ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.customizeMenuHint,
                  style: TextStyle(color: context.skin.muted),
                ),
                const SizedBox(height: 8),
                Expanded(child: list),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            settings.setSidebarOrder(const []);
            settings.setHiddenAreas(const {});
          },
          child: Text(l.resetFilters),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.ok),
        ),
      ],
    );
  }
}
