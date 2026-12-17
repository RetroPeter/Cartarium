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
    final current =
        settings.locale?.languageCode ??
        Localizations.localeOf(context).languageCode;
    return _Pills(
      label: context.l.languageSetting,
      options: [
        for (final code in AppSettings.supportedLanguages)
          (
            code.toUpperCase(),
            code == current,
            () => settings.setLanguage(code),
          ),
      ],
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
    final current = settings.appearance;
    return _Pills(
      label: l.appearance,
      options: [
        for (final (a, text) in [
          (Appearance.system, l.themeSystem),
          (Appearance.light, l.themeLight),
          (Appearance.dark, l.themeDark),
          (Appearance.oled, l.themeOled),
        ])
          (text, a == current, () => settings.setAppearance(a)),
      ],
    );
  }
}

class _Pills extends StatelessWidget {
  const _Pills({required this.label, required this.options});

  final String label;
  final List<(String, bool, VoidCallback)> options;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Semantics(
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
              for (final (text, selected, onTap) in options)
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
    );
  }
}
