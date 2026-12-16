import 'package:flutter/material.dart';

import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';

/// Bereiche der Server-Einstellungen mit ihren Schlüsseln beim Server.
enum _Section {
  general(Icons.public, ['public_url', 'offline_max_days']),
  inbox(Icons.move_to_inbox_outlined, ['inbox_path', 'naming_pattern']),
  email(Icons.send_outlined, [
    'smtp_host',
    'smtp_port',
    'smtp_username',
    'smtp_password',
    'smtp_from',
  ]),
  login(Icons.key_outlined, [
    'oidc_issuer',
    'oidc_client_id',
    'oidc_client_secret',
    'oidc_button_label',
  ]);

  const _Section(this.icon, this.keys);
  final IconData icon;
  final List<String> keys;

  String title(L l) => switch (this) {
    general => l.settingsGeneral,
    inbox => l.settingsInboxNaming,
    email => l.settingsEmail,
    login => l.settingsLogin,
  };

  String hint(L l) => switch (this) {
    general => l.settingsGeneralHint,
    inbox => l.settingsInboxHint,
    email => l.settingsEmailHint,
    login => l.settingsLoginHint,
  };

  /// Eingerichtet, sobald das tragende Feld gefüllt ist
  bool configured(Map<String, String> data) =>
      (data[keys.first] ?? '').isNotEmpty;
}

String _label(L l, String key) => switch (key) {
  'public_url' => l.settingPublicUrl,
  'offline_max_days' => l.settingOfflineDays,
  'inbox_path' => l.settingInbox,
  'naming_pattern' => l.settingNaming,
  'smtp_host' => 'SMTP-Server',
  'smtp_port' => 'SMTP-Port',
  'smtp_username' => l.settingSmtpUser,
  'smtp_password' => l.settingSmtpPassword,
  'smtp_from' => l.settingSmtpFrom,
  'oidc_issuer' => 'OIDC Issuer',
  'oidc_client_id' => 'OIDC Client-ID',
  'oidc_client_secret' => 'OIDC Client-Secret',
  'oidc_button_label' => l.settingOidcLabel,
  _ => key,
};

bool _isSecret(String key) =>
    key.contains('password') || key.contains('secret');

/// Server-Einstellungen: breit eine Registerleiste mit Formular daneben,
/// schmal eine Liste, aus der jeder Bereich als eigene Seite aufgeht.
/// Geheime Werte kommen vom Server nur als ******** zurück.
class ServerSettingsPage extends StatefulWidget {
  const ServerSettingsPage({super.key});

  static const wideWidth = 760.0;

  @override
  State<ServerSettingsPage> createState() => _ServerSettingsPageState();
}

class _ServerSettingsPageState extends State<ServerSettingsPage> {
  // Gespeicherter Stand beim Server
  Map<String, String>? _saved;
  Object? _error;
  final _controllers = {
    for (final s in _Section.values)
      for (final k in s.keys) k: TextEditingController(),
  };
  var _current = _Section.general;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.app.session.api.get<Map<String, dynamic>>(
        '/settings',
      );
      if (!mounted) return;
      final saved = {for (final k in _controllers.keys) k: '${data[k] ?? ''}'};
      setState(() {
        _saved = saved;
        _error = null;
        _reset(_Section.values);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _reset(Iterable<_Section> sections) {
    for (final s in sections) {
      for (final k in s.keys) {
        _controllers[k]!.text = _saved![k]!;
      }
    }
  }

  bool _dirty(_Section s) =>
      s.keys.any((k) => _controllers[k]!.text != _saved![k]);

  Future<bool> _save(_Section s) async {
    final changes = {
      for (final k in s.keys)
        if (_controllers[k]!.text != _saved![k])
          k: _controllers[k]!.text.trim(),
    };
    if (changes.isEmpty) return true;
    final api = context.app.session.api;
    final ok = await run(
      context,
      () => api.patch<void>('/settings', changes),
      success: context.l.saved,
    );
    if (ok) await _load();
    return ok;
  }

  /// Fragt bei ungespeicherten Änderungen nach; `true` = weitermachen.
  Future<bool> _leave(_Section s) async {
    if (!_dirty(s)) return true;
    final l = context.l;
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.unsavedTitle),
        content: Text(l.unsavedText(s.title(l))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.discard),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.saveAndContinue),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return false;
    if (choice) return _save(s);
    setState(() => _reset([s]));
    return true;
  }

  Future<void> _select(_Section s) async {
    if (s == _current || !await _leave(_current)) return;
    setState(() => _current = s);
  }

  Future<void> _open(_Section s) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _SectionPage(
        section: s,
        form: () => _form(s, showTitle: false),
        leave: () => _leave(s),
      ),
    ),
  );

  Widget _form(_Section s, {bool showTitle = true}) => _SectionForm(
    section: s,
    showTitle: showTitle,
    controllers: _controllers,
    dirty: () => _dirty(s),
    onSave: () => _save(s),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final saved = _saved;
    return Scaffold(
      appBar: AppBar(title: Text(l.serverSettings)),
      body: saved == null
          ? (_error != null
                ? ErrorView(_error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= ServerSettingsPage.wideWidth;
                final tabs = [
                  for (final s in _Section.values)
                    _SectionTile(
                      section: s,
                      configured: s.configured(saved),
                      selected: wide && s == _current,
                      showArrow: !wide,
                      onTap: () => wide ? _select(s) : _open(s),
                    ),
                ];
                if (!wide) {
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: tabs,
                  );
                }
                return PopScope(
                  canPop: false,
                  onPopInvokedWithResult: (didPop, _) async {
                    if (didPop) return;
                    final navigator = Navigator.of(context);
                    if (await _leave(_current)) navigator.pop();
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 280,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(24, 16, 8, 24),
                          children: tabs,
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 32, 32),
                          children: [_form(_current)],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Eintrag der Registerleiste bzw. der Liste auf dem Handy, mit Stand
class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.configured,
    required this.selected,
    required this.showArrow,
    required this.onTap,
  });

  final _Section section;
  final bool configured;
  final bool selected;
  final bool showArrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final status = switch (section) {
      _ when configured => l.statusConfigured,
      _Section.general => l.statusOpen,
      _ => l.statusOff,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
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
        subtitle: Text(
          status,
          style: TextStyle(
            fontSize: 12,
            color: configured ? skin.accent : skin.muted,
          ),
        ),
        trailing: showArrow ? const Icon(Icons.chevron_right) : null,
        onTap: onTap,
      ),
    );
  }
}

/// Formular eines Bereichs; zeigt an, ob es ungespeicherte Änderungen gibt.
class _SectionForm extends StatelessWidget {
  const _SectionForm({
    required this.section,
    required this.showTitle,
    required this.controllers,
    required this.dirty,
    required this.onSave,
  });

  final _Section section;
  // Auf der eigenen Seite (Handy) steht der Titel schon oben in der Leiste
  final bool showTitle;
  final Map<String, TextEditingController> controllers;
  final bool Function() dirty;
  final Future<bool> Function() onSave;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            for (final k in section.keys) controllers[k],
          ]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                section.title(l),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(section.hint(l), style: TextStyle(color: skin.muted)),
              const SizedBox(height: 20),
              for (final k in section.keys) ...[
                TextField(
                  controller: controllers[k],
                  obscureText: _isSecret(k),
                  decoration: InputDecoration(labelText: _label(l, k)),
                ),
                const SizedBox(height: 14),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 14,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: dirty() ? onSave : null,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(l.save),
                  ),
                  if (dirty())
                    Text(
                      l.unsavedChanges,
                      style: TextStyle(color: skin.accent, fontSize: 13),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ein Bereich als eigene Seite (Handy); fragt beim Zurückgehen nach.
class _SectionPage extends StatelessWidget {
  const _SectionPage({
    required this.section,
    required this.form,
    required this.leave,
  });

  final _Section section;
  final Widget Function() form;
  final Future<bool> Function() leave;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final navigator = Navigator.of(context);
      if (await leave()) navigator.pop();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(section.title(context.l))),
      body: ListView(padding: const EdgeInsets.all(16), children: [form()]),
    ),
  );
}
