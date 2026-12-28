import 'package:flutter/material.dart';

import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/skin.dart';
import '../../widgets/common.dart';
import '../book_dialogs.dart' show promptText;
import '../../metadata/match_panel.dart' show providerName;
import 'settings_page.dart';

/// Ein Kasten im Formular: Überschrift, Erklärung, Felder (Schlüssel beim Server)
typedef FormBox = ({
  String Function(L) title,
  String Function(L) hint,
  List<String> keys,
});

/// Server-Einstellungen, aufgeteilt auf drei Bereiche der Einstellungen.
enum ServerForm {
  general([
    (
      title: _general,
      hint: _generalHint,
      keys: ['public_url', 'offline_max_days', 'max_upload_mb'],
    ),
    (title: _scan, hint: _scanHint, keys: ['fast_scan']),
  ]),
  metadata([
    (title: _inbox, hint: _inboxHint, keys: ['inbox_path', 'naming_pattern']),
    (
      title: _writing,
      hint: _writingHint,
      keys: ['write_on_save', 'write_sidecar'],
    ),
    (title: _convert, hint: _convertHint, keys: ['convert_comics']),
    (
      title: _sources,
      hint: _sourcesHint,
      keys: [
        'providers_disabled',
        'hardcover_token',
        'comicvine_api_key',
        'google_api_key',
      ],
    ),
  ]),
  connections([
    (
      title: _email,
      hint: _emailHint,
      keys: [
        'smtp_host',
        'smtp_port',
        'smtp_username',
        'smtp_password',
        'smtp_from',
      ],
    ),
    (
      title: _login,
      hint: _loginHint,
      keys: [
        'oidc_issuer',
        'oidc_client_id',
        'oidc_client_secret',
        'oidc_button_label',
      ],
    ),
  ]);

  const ServerForm(this.boxes);
  final List<FormBox> boxes;

  Iterable<String> get keys => boxes.expand((b) => b.keys);

  String title(L l) => switch (this) {
    general => l.settingsGeneral,
    metadata => l.sectionMetadata,
    connections => l.sectionConnections,
  };
}

String _general(L l) => l.settingsGeneral;
String _generalHint(L l) => l.settingsGeneralHint;
String _scan(L l) => l.settingsScan;
String _scanHint(L l) => l.settingsScanHint;
String _inbox(L l) => l.settingsInboxNaming;
String _inboxHint(L l) => l.settingsInboxHint;
String _email(L l) => l.settingsEmail;
String _emailHint(L l) => l.settingsEmailHint;
String _login(L l) => l.settingsLogin;
String _sources(L l) => l.settingsSources;
String _writing(L l) => l.settingsWriteFiles;
String _writingHint(L l) => l.settingsWriteFilesHint;
String _convert(L l) => l.settingsConvertComics;
String _convertHint(L l) => l.settingsConvertComicsHint;
String _sourcesHint(L l) => l.settingsSourcesHint;
String _loginHint(L l) => l.settingsLoginHint;

String _label(L l, String key) => switch (key) {
  'public_url' => l.settingPublicUrl,
  'offline_max_days' => l.settingOfflineDays,
  'max_upload_mb' => l.settingMaxUpload,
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
  'hardcover_token' => l.settingHardcover,
  'comicvine_api_key' => l.settingComicVine,
  'google_api_key' => l.settingGoogleKey,
  _ => key,
};

/// Ein Schalter im Formular: Beschriftung, Erklärung darunter, Warnung im Kasten und der
/// Schalter, ohne den dieser nichts bewirkt
typedef _Switch = ({
  String Function(L) title,
  String Function(L)? hint,
  String Function(L)? warning,
  String? needs,
});

final _switches = <String, _Switch>{
  'fast_scan': (
    title: (l) => l.settingFastScan,
    hint: (l) => l.settingFastScanHint,
    warning: (l) => l.settingFastScanWarning,
    needs: null,
  ),
  'write_on_save': (
    title: (l) => l.settingWriteOnSave,
    hint: null,
    warning: null,
    needs: null,
  ),
  'write_sidecar': (
    title: (l) => l.settingWriteSidecar,
    hint: (l) => l.settingWriteSidecarHint,
    warning: null,
    needs: 'write_on_save',
  ),
  'convert_comics': (
    title: (l) => l.settingConvertComics,
    hint: (l) => l.settingConvertComicsHint,
    warning: (l) => l.settingConvertComicsWarning,
    needs: null,
  ),
};

class _SwitchField extends StatelessWidget {
  const _SwitchField(this.field, this.controller, {required this.enabled});

  final _Switch field;
  final TextEditingController controller;

  /// `false`: Der Schalter, den dieser braucht, ist aus
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchBox(
          title: Text(field.title(l)),
          subtitle: field.hint == null ? null : Text(field.hint!(l)),
          value: controller.text == 'true',
          onChanged: enabled
              ? (on) => controller.text = on ? 'true' : ''
              : null,
        ),
        if (field.warning case final warning?) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: skin.warnBackground,
              border: Border.all(color: skin.warnLine),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: skin.accent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(warning(l), style: TextStyle(color: skin.body)),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

bool _isSecret(String key) =>
    key.contains('password') ||
    key.contains('secret') ||
    key.contains('token') ||
    key.endsWith('_key');

/// Quellen ein- und ausschalten; gespeichert als Liste der abgeschalteten
class _ProviderSwitches extends StatelessWidget {
  const _ProviderSwitches(this.controller);

  final TextEditingController controller;

  static const _ids = [
    'open_library',
    'google',
    'dnb',
    'audible',
    'hardcover',
    'comic_vine',
  ];

  @override
  Widget build(BuildContext context) {
    final off = controller.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final id in _ids)
          ChoiceChip(
            label: Text(providerName(id)),
            selected: !off.contains(id),
            onSelected: (on) {
              final next = {...off};
              on ? next.remove(id) : next.add(id);
              controller.text = (_ids.where(next.contains)).join(',');
            },
          ),
      ],
    );
  }
}

/// Formular eines Bereichs. Ungespeicherte Änderungen: Rückfrage in der Bildschirmmitte,
/// beim Zurückgehen und beim Wechsel in einen anderen Bereich (über [LeaveGuard]).
/// Geheime Werte kommen vom Server nur als ******** zurück.
class ServerFormPage extends StatefulWidget {
  const ServerFormPage(this.form, {super.key});

  final ServerForm form;

  @override
  State<ServerFormPage> createState() => _ServerFormPageState();
}

class _ServerFormPageState extends State<ServerFormPage> {
  Map<String, String>? _saved;
  Object? _error;
  late final _controllers = {
    for (final k in widget.form.keys) k: TextEditingController(),
  };
  ValueNotifier<Future<bool> Function()?>? _guard;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _guard = LeaveGuard.of(context)?..value = _leave;
  }

  @override
  void dispose() {
    if (_guard?.value == _leave) _guard!.value = null;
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
      setState(() {
        _saved = {for (final k in _controllers.keys) k: '${data[k] ?? ''}'};
        _error = null;
        _reset();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _reset() => _controllers.forEach((k, c) => c.text = _saved![k]!);

  bool get _dirty =>
      _saved != null &&
      _controllers.entries.any((e) => e.value.text != _saved![e.key]);

  Future<bool> _save() async {
    final changes = {
      for (final MapEntry(:key, :value) in _controllers.entries)
        if (value.text != _saved![key]) key: value.text.trim(),
    };
    if (changes.isEmpty) return true;
    final api = context.app.session.api;
    if (changes['convert_comics'] == 'true' && !await _confirmConversion()) {
      return false;
    }
    if (!mounted) return false;
    final ok = await run(
      context,
      () => api.patch<void>('/settings', changes),
      success: context.l.saved,
    );
    if (ok) await _load();
    return ok;
  }

  /// Nennt, wie viele Comics das Einschalten trifft, und fragt nach: Die Originale gehen weg.
  Future<bool> _confirmConversion() async {
    final api = context.app.session.api;
    var count = 0;
    final asked = await run(context, () async {
      final data = await api.get<Map<String, dynamic>>(
        '/settings/convertible-comics',
      );
      count = data['count'] as int;
    });
    if (!asked || !mounted) return false;
    final l = context.l;
    return confirm(
      context,
      l.convertComicsConfirm(count),
      action: l.convertComicsAction,
      danger: true,
    );
  }

  Future<void> _sendTestMail() async {
    final l = context.l;
    final to = await promptText(
      context,
      l.sendTestMail,
      l.recipient,
      initial: context.app.session.user?.email ?? '',
    );
    if (to == null || !mounted) return;
    final api = context.app.session.api;
    await run(
      context,
      () => api.post<void>('/email/test', {'to': to}),
      success: l.testMailSent,
    );
  }

  /// `true` = darf weg
  Future<bool> _leave() async {
    if (!_dirty) return true;
    final l = context.l;
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.unsavedTitle),
        content: Text(l.unsavedText(widget.form.title(l))),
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
    if (choice) return _save();
    setState(_reset);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final saved = _saved;
    return ListenableBuilder(
      listenable: Listenable.merge(_controllers.values.toList()),
      builder: (context, _) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await _leave()) navigator.pop();
        },
        child: Scaffold(
          appBar: AppBar(title: Text(widget.form.title(l))),
          body: saved == null
              ? (_error != null
                    ? ErrorView(_error!, onRetry: _load)
                    : const Center(child: CircularProgressIndicator()))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final box in widget.form.boxes)
                      Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      box.title(l),
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  // Schalter zeigen ihren Zustand selbst
                                  if (!box.keys.any(
                                    (k) =>
                                        k == 'providers_disabled' ||
                                        _switches.containsKey(k),
                                  ))
                                    _Status(
                                      on: (saved[box.keys.first] ?? '')
                                          .isNotEmpty,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                box.hint(l),
                                style: TextStyle(color: skin.muted),
                              ),
                              const SizedBox(height: 18),
                              for (final k in box.keys) ...[
                                if (k == 'providers_disabled')
                                  _ProviderSwitches(_controllers[k]!)
                                else if (_switches[k] case final field?)
                                  _SwitchField(
                                    field,
                                    _controllers[k]!,
                                    enabled:
                                        field.needs == null ||
                                        _controllers[field.needs]!.text ==
                                            'true',
                                  )
                                else
                                  TextField(
                                    controller: _controllers[k],
                                    obscureText: _isSecret(k),
                                    decoration: InputDecoration(
                                      labelText: _label(l, k),
                                    ),
                                  ),
                                const SizedBox(height: 14),
                              ],
                              if (box.keys.contains('smtp_host'))
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    icon: const Icon(
                                      Icons.outgoing_mail,
                                      size: 18,
                                    ),
                                    label: Text(l.sendTestMail),
                                    // Prüft die gespeicherten Werte, nicht die getippten
                                    onPressed:
                                        _dirty ||
                                            (saved['smtp_host'] ?? '').isEmpty
                                        ? null
                                        : _sendTestMail,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: _dirty ? _save : null,
                          icon: const Icon(Icons.save_outlined),
                          label: Text(l.save),
                        ),
                        if (_dirty)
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

/// „eingerichtet“ / „aus“ neben der Überschrift eines Kastens
class _Status extends StatelessWidget {
  const _Status({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Text(
      on ? context.l.statusConfigured : context.l.statusOff,
      style: TextStyle(fontSize: 12, color: on ? skin.accent : skin.muted),
    );
  }
}
