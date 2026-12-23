import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/scope.dart';
import '../../core/texts.dart';
import '../../theme/skin.dart';

const _repo = 'https://github.com/RetroPeter/Cartarium';

/// Über: Herkunft, Unterstützung, Lizenz, Zweckbestimmung und Datenschutz
/// (gleicher Aufbau wie bei den anderen Programmen von RetroPeter)
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final session = context.app.session;
    final notes = [
      (l.aboutNote1Title, l.aboutNote1Text),
      (l.aboutNote2Title, l.aboutNote2Text),
      (l.aboutNote3Title, l.aboutNote3Text),
      (l.aboutNote4Title, l.aboutNote4Text),
      (l.aboutNote5Title, l.aboutNote5Text),
      (l.aboutNote6Title, l.aboutNote6Text),
      (l.aboutNote7Title, l.aboutNote7Text),
      (l.aboutNote8Title, l.aboutNote8Text),
    ];
    final body = TextStyle(color: skin.body, height: 1.45);
    return Scaffold(
      appBar: AppBar(title: Text(l.sectionAbout)),
      // Ganze Seite mittig; Text ohne eigene Ausrichtung erbt sie
      body: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text('Cartarium', style: Theme.of(context).textTheme.titleLarge),
            Text(
              [
                l.appVersion(appVersion),
                if (session.system != null)
                  l.serverVersion(session.system!.version),
              ].join(' · '),
              style: TextStyle(color: skin.muted),
            ),
            const SizedBox(height: 8),
            const Text('© 2026 Peter Schäfer (RetroPeter)'),
            _Links([
              ('www.Cartarium.de', () => _open('https://www.cartarium.de')),
              ('www.RetroPeter.de', () => _open('https://www.retropeter.de')),
            ]),
            const Divider(height: 32),
            Text(l.aboutCoffee, style: body),
            const SizedBox(height: 12),
            const Center(child: _CoffeeButton()),
            const Divider(height: 32),
            Text(l.aboutLicence, style: body),
            _Links([
              (l.aboutSource, () => _open(_repo)),
              (l.aboutReport, () => _open('$_repo/issues')),
              (
                l.licenses,
                () => showLicensePage(
                  context: context,
                  applicationName: 'Cartarium',
                  applicationVersion: appVersion,
                ),
              ),
            ]),
            const Divider(height: 32),
            _Heading(l.aboutNotesTitle),
            for (final (title, text) in notes) _Note(title, text, style: body),
            const Divider(height: 32),
            _Heading(l.imprintTitle),
            Text(l.imprintBasis, style: TextStyle(color: skin.muted)),
            const SizedBox(height: 10),
            _Legal(l.imprintBody, style: body),
            const Divider(height: 32),
            _Heading(l.privacyTitle),
            Text(l.privacyScope, style: TextStyle(color: skin.muted)),
            const SizedBox(height: 10),
            for (final (title, text) in [
              (l.privacyShortTitle, l.privacyShortBody),
              (l.privacyControllerTitle, l.privacyControllerBody),
              (l.privacyAppsTitle, l.privacyAppsBody),
              (l.privacyServerTitle, l.privacyServerBody),
              (l.privacyStoresTitle, l.privacyStoresBody),
              (l.privacyRightsTitle, l.privacyRightsBody),
            ]) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              _Legal(text, style: body),
            ],
            _Links([
              (
                l.privacyWebsite,
                () => _open(
                  Localizations.localeOf(context).languageCode == 'de'
                      ? 'https://www.cartarium.de/datenschutz.html'
                      : 'https://www.cartarium.de/en/privacy.html',
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.title, this.text, {required this.style});

  final String title;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(
            text: '$title ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(text: text),
        ],
      ),
    ),
  );
}

/// Rechtstext: Absätze durch Leerzeile getrennt, ein Vorspann steht in **…**
class _Legal extends StatelessWidget {
  const _Legal(this.text, {required this.style});

  final String text;
  final TextStyle style;

  static final _lead = RegExp(r'^\*\*(.+?)\*\* ?');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final paragraph in text.split('\n\n'))
        if (_lead.firstMatch(paragraph) case final lead?)
          _Note(lead[1]!, paragraph.substring(lead.end), style: style)
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(paragraph, style: style),
          ),
    ],
  );
}

/// Verweise nebeneinander
class _Links extends StatelessWidget {
  const _Links(this.links);

  final List<(String, VoidCallback)> links;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    children: [
      for (final (label, onTap) in links)
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onTap,
          child: Text(label),
        ),
    ],
  );
}

/// Öffnet im Browser bzw. in einem neuen Tab
Future<void> _open(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Gelber Knopf im Stil von „Buy me a coffee“
class _CoffeeButton extends StatelessWidget {
  const _CoffeeButton();

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFFFFDD00),
      foregroundColor: Colors.black,
    ),
    onPressed: () => _open('https://www.buymeacoffee.com/RetroPeter'),
    icon: const Icon(Icons.coffee_outlined),
    label: const Text('Buy me a coffee'),
  );
}
