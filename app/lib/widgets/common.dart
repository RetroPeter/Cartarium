import 'package:flutter/material.dart';

import '../core/texts.dart';
import '../theme/skin.dart';

/// Überschrift im Stil der Entwürfe: Cinzel in Gold, Linie, Stern.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Row(
      children: [
        Expanded(
          // Die Breite muss bekannt sein: Eine lange Überschrift bricht dann um, statt rechts
          // abgeschnitten zu werden, und die Linie füllt, was daneben frei bleibt
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth - 10),
                  child: Text(
                    text.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'Cinzel',
                      fontSize: 15,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w600,
                      color: skin.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [skin.line, skin.line.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Raute als Zierde; ein Sternzeichen bräuchte eine Schrift aus dem Netz
        trailing ??
            Transform.rotate(
              angle: .785,
              child: Container(width: 6, height: 6, color: skin.accent),
            ),
      ],
    );
  }
}

/// Quer-Logo (Buch + Schriftzug) passend zur Darstellung.
class LogoQuer extends StatelessWidget {
  const LogoQuer({super.key, this.height = 28});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    context.skin.logoQuer,
    height: height,
    semanticLabel: 'Cartarium',
    filterQuality: FilterQuality.medium,
  );
}

/// Fehler mit „Erneut versuchen“.
class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            errorText(context, error),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.skin.body),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: Text(context.l.retry)),
          ],
        ],
      ),
    ),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.skin.muted, fontSize: 15),
      ),
    ),
  );
}

/// Lädt einmal und zeigt Laden, Fehler oder Inhalt. `reload` lädt neu.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snap) {
      if (snap.hasError) return ErrorView(snap.error!, onRetry: _reload);
      if (!snap.hasData)
        return const Center(child: CircularProgressIndicator());
      return widget.builder(context, snap.data as T, _reload);
    },
  );
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Führt eine Aktion aus und zeigt Fehler als Meldung; gibt zurück, ob sie geklappt hat.
Future<bool> run(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(context, e));
    return false;
  }
}

Future<bool> confirm(
  BuildContext context,
  String text, {
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        // Lange Fragen brechen um, statt den Dialog über den ganzen Bildschirm zu ziehen
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l.cancel),
          ),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: Skin.danger,
                    foregroundColor: Colors.white,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Schalter mit Beschriftung als Kasten, gestaltet wie die Eingabefelder. Auch die
/// Hervorhebung unter der Maus folgt dem Kasten. Ohne [onChanged] ist er nicht bedienbar.
class SwitchBox extends StatelessWidget {
  const SwitchBox({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Padding(
      // Mehrere untereinander stehen so nicht Kante an Kante
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        tileColor: skin.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: skin.line),
        ),
        title: title,
        subtitle: subtitle,
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}

/// Griff zum Verschieben in sortierbaren Listen; greift sofort, ohne langes Drücken.
class DragHandle extends StatelessWidget {
  const DragHandle(this.index, {super.key});

  final int index;

  @override
  Widget build(BuildContext context) {
    return ReorderableDragStartListener(
      index: index,
      child: Tooltip(
        message: context.l.dragToReorder,
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Icon(Icons.drag_handle),
        ),
      ),
    );
  }
}
