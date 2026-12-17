import 'package:cartarium/reader/reader_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('alter Schalter „zwei Spalten“ wird zur Spaltenzahl', () {
    expect(ReaderPrefs.fromJson({'twoColumns': false}).columns, 1);
    expect(ReaderPrefs.fromJson({'twoColumns': true}).columns, 2);
    expect(ReaderPrefs.fromJson({'columns': 9}).columns, 3);
  });

  test('neue Einstellungen überstehen Speichern und Laden', () {
    const prefs = ReaderPrefs(
      columns: 3,
      gap: ColumnGap.wide,
      zoom: FixedZoom.fitHeight,
      spreadCover: false,
      rtl: true,
      slideshowSeconds: 10,
    );
    final back = ReaderPrefs.fromJson(prefs.toJson());
    expect(back.columns, 3);
    expect(back.gap, ColumnGap.wide);
    expect(back.zoom, FixedZoom.fitHeight);
    expect(back.spreadCover, isFalse);
    expect(back.rtl, isTrue);
    expect(back.slideshowSeconds, 10);
    // Unbekannte Dauer fällt auf den Standard zurück
    expect(ReaderPrefs.fromJson({'slideshowSeconds': 7}).slideshowSeconds, 5);
  });
}
