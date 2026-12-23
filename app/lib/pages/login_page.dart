import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_info.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../core/session.dart';
import '../core/texts.dart';
import '../core/web_url.dart';
import '../theme/skin.dart';
import '../widgets/preference_toggles.dart';

/// Anmeldung, Ersteinrichtung und (nur App) Eingabe der Server-Adresse.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  final _displayName = TextEditingController();
  bool _busy = false;
  String? _error;

  Session get _session => context.app.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    for (final c in [_server, _username, _password, _password2, _displayName]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Im Browser und bei bekannter Adresse gleich verbinden; im Browser auch eine OIDC-Rückkehr annehmen.
  Future<void> _start() async {
    _server.text = _session.serverUrl ?? '';
    final url = Session.fixedServer ? Uri.base.origin : _session.serverUrl;
    if (url == null) return;
    await _guard(() async {
      await _session.connect(url);
      final code = Session.fixedServer ? takeOidcCodeFromUrl() : null;
      if (code != null) await _session.exchangeOidcCode(code);
    });
  }

  Future<void> _guard(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(SystemInfo? system) async {
    if (!_form.currentState!.validate()) return;
    if (system == null) return _guard(() => _session.connect(_server.text));
    if (system.setupRequired) {
      return _guard(
        () => _session.setup(
          _username.text.trim(),
          _password.text,
          _displayName.text.trim(),
        ),
      );
    }
    return _guard(() => _session.login(_username.text.trim(), _password.text));
  }

  Future<void> _oidc() => _guard(() async {
    final base = _session.api.baseUrl;
    if (kIsWeb) {
      // Zurück kommt der Browser auf die Startseite mit ?code=…
      final back = Uri.encodeComponent('${Uri.base.origin}/');
      await launchUrl(
        Uri.parse('$base/auth/oidc/start?app_redirect=$back'),
        webOnlyWindowName: '_self',
      );
      return;
    }
    final result = await FlutterWebAuth2.authenticate(
      url:
          '$base/auth/oidc/start?app_redirect=${Uri.encodeComponent('cartarium://oidc')}',
      callbackUrlScheme: 'cartarium',
    );
    final code = Uri.parse(result).queryParameters['code'];
    if (code == null) throw StateError('oidc');
    await _session.exchangeOidcCode(code);
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final system = _session.hasServer ? _session.system : null;
    final setup = system?.setupRequired ?? false;
    String? required(String? v) =>
        (v == null || v.trim().isEmpty) ? l.fieldRequired : null;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.4),
            radius: 1.1,
            colors: [skin.panel, skin.background],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 36, 32, 28),
                        child: Form(
                          key: _form,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Das App-Icon als „Licht“ über dem Schriftzug
                                Center(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(24),
                                    child: Image.asset(
                                      'assets/logo/app_icon.png',
                                      width: 104,
                                      height: 104,
                                      semanticLabel: 'Cartarium',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                ExcludeSemantics(
                                  child: Text(
                                    'CARTARIUM',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Cinzel',
                                      fontSize: 30,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2.5,
                                      color: skin.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  setup ? l.setupTitle : l.loginWelcome,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'EB Garamond',
                                    fontSize: 21,
                                    color: skin.body,
                                  ),
                                ),
                                if (setup) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    l.setupIntro,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: skin.muted),
                                  ),
                                ],
                                const SizedBox(height: 22),
                                if (!Session.fixedServer && system == null) ...[
                                  _CenteredField(
                                    controller: _server,
                                    label: l.serverAddress,
                                    hint: l.serverAddressHint,
                                    keyboardType: TextInputType.url,
                                    validator: required,
                                    onSubmitted: (_) => _submit(system),
                                  ),
                                ],
                                if (system != null) ...[
                                  if (setup) ...[
                                    _CenteredField(
                                      controller: _displayName,
                                      label: l.displayName,
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  _CenteredField(
                                    controller: _username,
                                    label: l.username,
                                    autofillHints: const [
                                      AutofillHints.username,
                                    ],
                                    validator: required,
                                  ),
                                  const SizedBox(height: 14),
                                  _CenteredField(
                                    controller: _password,
                                    label: l.password,
                                    obscure: true,
                                    autofillHints: [
                                      setup
                                          ? AutofillHints.newPassword
                                          : AutofillHints.password,
                                    ],
                                    validator: required,
                                    onSubmitted: setup
                                        ? null
                                        : (_) => _submit(system),
                                  ),
                                  if (setup) ...[
                                    const SizedBox(height: 14),
                                    _CenteredField(
                                      controller: _password2,
                                      label: l.passwordRepeat,
                                      obscure: true,
                                      validator: (v) => v != _password.text
                                          ? l.passwordsDiffer
                                          : null,
                                    ),
                                  ],
                                ],
                                if (_error != null) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    _error!,
                                    style: const TextStyle(color: Skin.danger),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                                const SizedBox(height: 20),
                                FilledButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _submit(system),
                                  child: _busy
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          system == null
                                              ? l.connect
                                              : (setup
                                                    ? l.setupCreate
                                                    : l.login),
                                        ),
                                ),
                                if (system != null &&
                                    system.oidcEnabled &&
                                    !setup) ...[
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      const Expanded(child: Divider()),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text(
                                          l.or,
                                          style: TextStyle(
                                            color: skin.muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      const Expanded(child: Divider()),
                                    ],
                                  ),
                                  const SizedBox(height: 18),
                                  OutlinedButton.icon(
                                    onPressed: _busy ? null : _oidc,
                                    icon: Icon(
                                      Icons.person_outline,
                                      color: skin.accent,
                                    ),
                                    label: Text(
                                      l.loginWith(system.oidcLabel ?? 'OIDC'),
                                    ),
                                  ),
                                ],
                                if (_session.canGoOffline) ...[
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : _session.showOffline,
                                    child: Text(l.offlineBooks),
                                  ),
                                ],
                                if (!Session.fixedServer && system != null) ...[
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _session.changeServer(),
                                    child: Text(
                                      '${l.changeServer} · ${_session.serverUrl}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Darstellung und darunter die Sprache, beide mittig
                  const Center(child: AppearanceToggle()),
                  const SizedBox(height: 12),
                  const Center(child: LanguageToggle()),
                  const SizedBox(height: 14),
                  Text(
                    [
                      l.appVersion(appVersion),
                      if (system != null) l.serverVersion(system.version),
                    ].join(' · '),
                    style: TextStyle(color: skin.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Eingabefeld wie die ganze Anmeldeseite mittig: Bezeichnung, Eingabe und Fehler.
/// Die eingebaute Fehlerzeile steht immer links, daher zeichnet das Feld sie selbst.
class _CenteredField extends StatelessWidget {
  const _CenteredField({
    required this.controller,
    required this.label,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.autofillHints,
    this.validator,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => FormField<String>(
    validator: (_) => validator?.call(controller.text),
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          obscureText: obscure,
          autocorrect: false,
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          textAlign: TextAlign.center,
          onChanged: (_) {
            if (field.hasError) field.validate();
          },
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            // Immer oben mittig: ein breiter Label-Widget würde die Lücke im Rahmen
            // über die ganze Breite ziehen, dann verschwindet der Kasten oben.
            labelText: label,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            floatingLabelAlignment: FloatingLabelAlignment.center,
            hintText: hint,
            // Nur roter Rahmen; der Text steht mittig darunter
            error: field.hasError ? const SizedBox.shrink() : null,
          ),
        ),
        if (field.hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              field.errorText!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Skin.danger, fontSize: 12),
            ),
          ),
      ],
    ),
  );
}
