import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../l10n/app_localizations.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';
import 'bulk.dart';
import 'bulk_fields_tab.dart';
import 'match_fields.dart' show abridgementLabel;
import 'match_panel.dart' show matchFieldLabel;
import 'bulk_match.dart';

List<String> splitList(String text) =>
    text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Wie im Abgleich; bei Sammeländerungen geht es um alle Reihen, nicht nur die Hauptreihe
String changeLabel(L l, String field) => switch (field) {
  'series' => l.series,
  'locks' => l.locks,
  _ => matchFieldLabel(l, field),
};

/// Vorschau vor dem Speichern; bei „Ändern“ werden die Bücher nacheinander gespeichert.
/// `true`, wenn gespeichert wurde.
Future<bool> previewAndApply(
  BuildContext context,
  List<Planned> plan, {
  required int total,
}) async {
  final l = context.l;
  // Leer als Strich, das Datum in der Sprache der App
  String shown(String field, String value) => value.isEmpty
      ? '—'
      : switch (field) {
          'published' => displayDate(l, value),
          'abridgement' => abridgementLabel(l, value),
          'locks' =>
            value.split(', ').map((k) => matchFieldLabel(l, k)).join(', '),
          _ => value,
        };
  if (plan.isEmpty) {
    showMessage(context, l.previewNothing);
    return false;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) {
      final skin = dialog.skin;
      final ok = const Color(0xFF7C9A6E);
      final error = Theme.of(dialog).colorScheme.error;
      return AlertDialog(
        title: Text(l.previewTitle),
        content: SizedBox(
          width: 560,
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.previewSummary(plan.length, total - plan.length),
                style: TextStyle(color: skin.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (final p in plan)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: skin.line)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.book.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            for (final c in p.changes)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 90,
                                      child: Text(
                                        changeLabel(l, c.field),
                                        style: TextStyle(
                                          color: skin.muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: shown(c.field, c.before),
                                              style: TextStyle(
                                                color: error,
                                                decoration: c.before.isEmpty
                                                    ? null
                                                    : TextDecoration
                                                          .lineThrough,
                                              ),
                                            ),
                                            WidgetSpan(
                                              alignment:
                                                  PlaceholderAlignment.middle,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                    ),
                                                child: Icon(
                                                  Icons.arrow_forward,
                                                  size: 14,
                                                  color: skin.muted,
                                                ),
                                              ),
                                            ),
                                            TextSpan(
                                              text: shown(c.field, c.after),
                                              style: TextStyle(color: ok),
                                            ),
                                          ],
                                        ),
                                        style: const TextStyle(fontSize: 13.5),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.back),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.previewApply(plan.length)),
          ),
        ],
      );
    },
  );
  if (ok != true || !context.mounted) return false;
  return applyPlan(context, plan);
}

/// Speichert Buch für Buch mit Fortschritt; bricht beim ersten Fehler ab.
Future<bool> applyPlan(BuildContext context, List<Planned> plan) async {
  final repo = context.repo;
  final l = context.l;
  final done = ValueNotifier(0);
  // Der Fortschritt liegt über allem; nur ihn schließen, nicht die Seite darunter
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: ValueListenableBuilder<int>(
        valueListenable: done,
        builder: (_, n, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: n / plan.length),
            const SizedBox(height: 12),
            Text(l.saving(n, plan.length)),
          ],
        ),
      ),
    ),
  );
  Object? error;
  for (final p in plan) {
    try {
      await repo.editBook(p.book.id, p.edit);
    } catch (e) {
      error = e;
      break;
    }
    done.value++;
  }
  navigator.pop();
  if (context.mounted) {
    showMessage(
      context,
      error == null ? l.savedBooks(done.value) : errorText(context, error),
    );
  }
  return done.value > 0;
}

/// Sammelbearbeitung für die angehakten Bücher: Felder, Suchen und ersetzen, Abgleich.
class BulkPanel extends StatelessWidget {
  const BulkPanel({
    super.key,
    required this.books,
    required this.onSaved,
    this.onClose,
  });

  final List<BookDetail> books;
  final VoidCallback onSaved;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onClose != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.bulkTitle(books.length),
                      style: const TextStyle(
                        fontFamily: 'EB Garamond',
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l.close,
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Text(l.bulkHint, style: TextStyle(color: skin.muted, fontSize: 13)),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: l.bulkFields),
                Tab(text: l.replaceTab),
                Tab(text: l.matchTab),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  BulkFieldsTab(books: books, onSaved: onSaved),
                  _ReplaceTab(books: books, onSaved: onSaved),
                  BulkMatch(books: books, onSaved: onSaved),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReplaceTab extends StatefulWidget {
  const _ReplaceTab({required this.books, required this.onSaved});
  final List<BookDetail> books;
  final VoidCallback onSaved;

  @override
  State<_ReplaceTab> createState() => _ReplaceTabState();
}

class _ReplaceTabState extends State<_ReplaceTab> {
  final _find = TextEditingController();
  final _replace = TextEditingController();
  ReplaceField _field = ReplaceField.authors;
  bool _whole = true;
  bool _case = false;

  @override
  void dispose() {
    _find.dispose();
    _replace.dispose();
    super.dispose();
  }

  List<Planned> get _plan => planReplace(
    widget.books,
    field: _field,
    find: _find.text.trim(),
    replace: _replace.text.trim(),
    whole: _whole,
    caseSensitive: _case,
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final plan = _plan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              Text(
                l.replaceField,
                style: TextStyle(color: skin.muted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in ReplaceField.values)
                    ChoiceChip(
                      label: Text(changeLabel(l, f.name)),
                      selected: _field == f,
                      onSelected: (_) => setState(() => _field = f),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _find,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l.replaceFind),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _replace,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l.replaceWith),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _whole,
                onChanged: (v) => setState(() => _whole = v ?? true),
                title: Text(l.replaceWhole),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _case,
                onChanged: (v) => setState(() => _case = v ?? false),
                title: Text(l.replaceCase),
              ),
              if (_find.text.trim().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: skin.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    plan.isEmpty
                        ? l.replaceNoMatch
                        : l.replaceMatches(
                            plan.length,
                            widget.books.length,
                            plan.first.book.title,
                          ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: plan.isEmpty
                  ? null
                  : () async {
                      final saved = await previewAndApply(
                        context,
                        plan,
                        total: widget.books.length,
                      );
                      if (saved) widget.onSaved();
                    },
              child: Text(l.preview),
            ),
          ),
        ),
      ],
    );
  }
}
