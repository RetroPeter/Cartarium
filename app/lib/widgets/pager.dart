import 'package:flutter/widgets.dart' hide Page;

import '../core/models.dart';

/// Lädt eine seitenweise Liste nach (Bücher, Autoren, Reihen). Eine ältere, langsame
/// Antwort überschreibt nie eine neuere: jede neue Abfrage hat ihre eigene Generation.
class Pager<T> extends ChangeNotifier {
  Pager(this._fetch);

  Future<Page<T>> Function(String? cursor) _fetch;
  final items = <T>[];
  String? _cursor;
  bool loading = false;
  bool done = false;
  Object? error;
  int _generation = 0;

  /// Neue Abfrage; [load] = sofort die erste Seite holen.
  void reset(
    Future<Page<T>> Function(String? cursor) fetch, {
    bool load = true,
  }) {
    _fetch = fetch;
    items.clear();
    _cursor = null;
    done = false;
    error = null;
    loading = false;
    _generation++;
    notifyListeners();
    if (load) more();
  }

  Future<void> more() async {
    if (loading || done) return;
    final generation = _generation;
    loading = true;
    notifyListeners();
    try {
      final page = await _fetch(_cursor);
      if (generation != _generation) return;
      items.addAll(page.items);
      _cursor = page.nextCursor;
      done = page.nextCursor == null;
    } catch (e) {
      if (generation == _generation) error = e;
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Lädt nach, wenn der Rand naht oder die erste Seite den Bildschirm nicht füllt.
  void watch(ScrollController scroll) {
    void check() {
      if (scroll.hasClients &&
          scroll.position.extentAfter < 600 &&
          error == null)
        more();
    }

    scroll.addListener(check);
    addListener(
      () => WidgetsBinding.instance.addPostFrameCallback((_) => check()),
    );
  }
}
