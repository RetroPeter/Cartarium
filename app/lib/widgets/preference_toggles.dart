import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';

/// Umschalter DE/EN (ohne Auswahl: Sprache des Geräts).
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.app.settings;
    return _Pills(
      label: context.l.languageSetting,
      options: () {
        final current =
            settings.locale?.languageCode ??
            Localizations.localeOf(context).languageCode;
        return [
          for (final code in AppSettings.supportedLanguages)
            (
              code.toUpperCase(),
              code == current,
              () => settings.setLanguage(code),
            ),
        ];
      },
    );
  }
}

/// Umschalter System / Hell / Dunkel / OLED (Reihenfolge wie im Profil).
class AppearanceToggle extends StatelessWidget {
  const AppearanceToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final settings = context.app.settings;
    return _Pills(
      label: l.appearance,
      options: () => [
        for (final (a, text) in [
          (Appearance.system, l.themeSystem),
          (Appearance.light, l.themeLight),
          (Appearance.dark, l.themeDark),
          (Appearance.oled, l.themeOled),
        ])
          (text, a == settings.appearance, () => settings.setAppearance(a)),
      ],
    );
  }
}

/// Hört selbst auf die Einstellungen: Die Umschalter stehen als feste Bausteine in der
/// Seite und würden sonst nach einem Klick die alte Wahl zeigen.
class _Pills extends StatelessWidget {
  const _Pills({required this.label, required this.options});

  final String label;
  final List<(String, bool, VoidCallback)> Function() options;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return ListenableBuilder(
      listenable: context.app.settings,
      builder: (_, _) => Semantics(
        label: label,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: skin.line),
            borderRadius: BorderRadius.circular(999),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (text, selected, onTap) in options())
                  Semantics(
                    selected: selected,
                    button: true,
                    child: InkWell(
                      onTap: onTap,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 52,
                          minHeight: 40,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        color: selected ? skin.panel : null,
                        child: Text(
                          text,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected ? skin.accent : skin.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
