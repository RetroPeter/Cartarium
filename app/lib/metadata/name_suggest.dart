import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/skin.dart';

/// Liefert vorhandene Namen zum getippten Text.
typedef NameSource = Future<List<String>> Function(String typed);

/// Schlägt beim Tippen vorhandene Autoren, Reihen, Genres oder Verlage vor. Bei Listen
/// (durch Komma getrennt) gilt der Vorschlag für den Eintrag, der gerade getippt wird.
class NameSuggest extends StatefulWidget {
  const NameSuggest({
    super.key,
    required this.controller,
    required this.source,
    required this.field,
    this.list = false,
  });

  final TextEditingController controller;
  final NameSource source;
  final bool list;

  /// Das eigentliche Eingabefeld; es muss den übergebenen Fokus verwenden.
  final Widget Function(FocusNode focus) field;

  @override
  State<NameSuggest> createState() => _NameSuggestState();
}

/// Ein Vorschlag: der Name und der ganze Feldtext nach dem Übernehmen
typedef _Option = ({String name, String text});

class _NameSuggestState extends State<NameSuggest> {
  final _focus = FocusNode();
  static const _min = 2;
  static const _max = 8;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<Iterable<_Option>> _options(TextEditingValue value) async {
    final parts = widget.list ? value.text.split(',') : [value.text];
    final typed = parts.last.trim();
    if (typed.length < _min) return const [];
    // Kurz warten: nur fragen, wenn nicht mehr weitergetippt wird
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || widget.controller.text != value.text) return const [];
    final List<String> names;
    try {
      names = await widget.source(typed);
    } catch (_) {
      return const []; // ohne Netz einfach keine Vorschläge
    }
    final taken = {
      for (final p in parts.take(parts.length - 1)) p.trim().toLowerCase(),
    };
    final head = parts.take(parts.length - 1).map((p) => p.trim()).join(', ');
    return [
      for (final name in names)
        if (!taken.contains(name.toLowerCase()) &&
            name.toLowerCase() != typed.toLowerCase())
          (
            name: name,
            text: widget.list
                ? '${head.isEmpty ? '' : '$head, '}$name, '
                : name,
          ),
    ].take(_max);
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return RawAutocomplete<_Option>(
      optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: _options,
      displayStringForOption: (o) => o.text,
      fieldViewBuilder: (context, _, focus, _) => widget.field(focus),
      optionsViewBuilder: (context, onSelected, options) => Material(
        elevation: 4,
        color: skin.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: skin.line),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280, maxWidth: 420),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            children: [
              for (final o in options)
                ListTile(
                  dense: true,
                  title: Text(o.name),
                  onTap: () => onSelected(o),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
