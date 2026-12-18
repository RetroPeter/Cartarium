import 'package:flutter/material.dart';

import '../core/texts.dart';
import '../theme/skin.dart';

/// Verbindet ein Formular mit der Speichern-Leiste und der Rückfrage beim Verlassen.
/// Das Formular meldet, wie viele Felder geändert sind, und stellt Speichern und
/// Verwerfen bereit; Leiste und Rückfrage sitzen außerhalb des scrollenden Formulars.
class EditGuard extends ChangeNotifier {
  int _changed = 0;
  bool _busy = false;
  String _title = '';
  Future<bool> Function()? _save;
  VoidCallback? _discard;

  int get changed => _changed;
  bool get dirty => _changed > 0;
  bool get busy => _busy;

  /// Titel des Buchs für die Rückfrage
  String get title => _title;

  void attach({
    required String title,
    required Future<bool> Function() save,
    required VoidCallback discard,
  }) {
    _title = title;
    _save = save;
    _discard = discard;
  }

  /// Nur lösen, wenn noch dasselbe Formular angemeldet ist
  void detach(Future<bool> Function() save) {
    if (_save != save) return;
    _save = null;
    _discard = null;
    _report(0);
  }

  void report(int changed) => _report(changed);

  void _report(int changed) {
    if (changed == _changed) return;
    _changed = changed;
    notifyListeners();
  }

  Future<bool> save() async {
    final save = _save;
    if (save == null || _busy) return false;
    _busy = true;
    notifyListeners();
    try {
      return await save();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void discard() => _discard?.call();
}

/// Vor einem Wechsel (anderes Buch, Schließen, Zurück): bei offenen Änderungen fragen.
/// `true` heißt: weitermachen.
Future<bool> confirmLeave(BuildContext context, EditGuard guard) async {
  if (!guard.dirty) return true;
  final l = context.l;
  final choice = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.unsavedTitle),
      content: Text(l.unsavedFields(guard.title, guard.changed)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.back),
        ),
        OutlinedButton(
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
  if (choice == null) return false;
  if (choice) return guard.save();
  guard.discard();
  return true;
}

/// Leiste unten: erscheint nur, wenn etwas geändert ist.
class SaveBar extends StatelessWidget {
  const SaveBar({super.key, required this.guard});

  final EditGuard guard;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: guard,
    builder: (context, _) => AnimatedSize(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.bottomCenter,
      child: guard.dirty
          ? _bar(context)
          : const SizedBox(width: double.infinity),
    ),
  );

  Widget _bar(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: skin.accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            l.fieldsChanged(guard.changed),
            style: TextStyle(color: skin.text, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
    final discard = TextButton(
      onPressed: guard.busy ? null : guard.discard,
      child: Text(l.discard),
    );
    final save = FilledButton(
      onPressed: guard.busy ? null : guard.save,
      child: guard.busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(l.save),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: skin.line)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A3C2814),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 380
              // Handy: Text oben, große Knöpfe darunter
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    label,
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: discard),
                        const SizedBox(width: 10),
                        Expanded(flex: 2, child: save),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: label),
                    discard,
                    const SizedBox(width: 8),
                    save,
                  ],
                ),
        ),
      ),
    );
  }
}
