import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:cartarium/widgets/book_tiles.dart';
import 'package:cartarium/widgets/cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_app.dart';

/// Was auf dem Cover einer Buchkachel liegt und wo: oben links das Band mit der Nummer
/// in der Reihe (oder „4 Bände“), unten rechts der Haken „gelesen“, unten der Fortschritt.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Book book({
    double? number,
    int? volumes,
    int? read,
    String? status,
    double? percent,
    String kind = 'comic',
  }) => Book.fromJson({
    'id': 1,
    'library_id': 1,
    'kind': kind,
    'title': 'Die Liga der Rothaarigen',
    'authors': ['Arthur Conan Doyle'],
    'series': number == null ? null : 'Sherlock Holmes',
    'series_index': number,
    'has_cover': false,
    'added_at': 0,
    'status': status,
    'percent': percent,
    'series_count': volumes,
    'series_read': read,
  });

  Future<void> show(
    WidgetTester t,
    Book b, {
    double width = 130,
    AppSettings? settings,
    Skin skin = Skin.dark,
  }) async {
    await t.pumpWidget(
      await appAround(
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: BookTile(book: b, frame: b.kind.isAudio ? 1 : 2 / 3),
            ),
          ),
        ),
        settings: settings,
        skin: skin,
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
  }

  Rect cover(WidgetTester t) => t.getRect(find.byType(BookCover));
  // Das Band ist die einzige ausgeschnittene Form auf der Kachel
  final ribbon = find.byType(ClipPath);
  Rect check(WidgetTester t) => t.getRect(
    find
        .ancestor(
          of: find.byIcon(Icons.check),
          matching: find.byType(Container),
        )
        .first,
  );

  testWidgets('Band mit der Nummer hängt oben links am Cover', (t) async {
    await show(t, book(number: 3));
    expect(find.text('3'), findsOneWidget);
    final band = t.getRect(ribbon);
    expect(band.top, cover(t).top);
    expect(band.left, cover(t).left + 10);
    expect(band.width, 28);
    expect(
      find.bySemanticsLabel(RegExp('Arthur Conan Doyle, Sherlock Holmes 3')),
      findsOneWidget,
    );

    // Ohne Reihe gibt es kein Band
    await show(t, book());
    expect(ribbon, findsNothing);
  });

  testWidgets('kleine Kacheln bekommen das kleinere Band', (t) async {
    double? font(WidgetTester t) =>
        t.widget<Text>(find.text('3')).style?.fontSize;
    // Handy-Leiste, Handy-Raster, knapp darunter und ab der Grenze, Rechner
    for (final (tile, width, size) in [
      (96.0, 24.0, 12.0),
      (110.0, 24.0, 12.0),
      (119.0, 24.0, 12.0),
      (120.0, 28.0, 13.0),
      (130.0, 28.0, 13.0),
      (180.0, 28.0, 13.0),
    ]) {
      await show(t, book(number: 3), width: tile);
      expect(t.getRect(ribbon).width, width, reason: 'Kachel $tile');
      expect(font(t), size, reason: 'Kachel $tile');
      expect(t.getRect(ribbon).left, cover(t).left + 10);
    }
  });

  testWidgets('lange Nummern bleiben im Band, auch auf kleinen Kacheln', (
    t,
  ) async {
    for (final (tile, width) in [(96.0, 30.0), (130.0, 34.0)]) {
      for (final (number, text) in [
        (112.0, '112'),
        (1.5, '1.5'),
        (1234.5, '1234.5'),
      ]) {
        await show(t, book(number: number), width: tile);
        expect(find.text(text), findsOneWidget, reason: text);
        final band = t.getRect(ribbon);
        expect(band.width, width, reason: '$text auf $tile');
        // Die Schrift wird kleiner, statt über das Band hinauszulaufen
        final digits = t.getRect(find.text(text));
        expect(digits.left, greaterThanOrEqualTo(band.left), reason: text);
        expect(digits.right, lessThanOrEqualTo(band.right), reason: text);
      }
    }
  });

  testWidgets('zusammengefasste Reihe: „4 Bände“ statt einer Nummer', (
    t,
  ) async {
    await show(t, book(number: 1, volumes: 4));
    expect(find.text('4 Bände'), findsOneWidget);
    expect(ribbon, findsNothing);
    expect(find.text('1'), findsNothing);
    // Sie heißt wie die Reihe, auch für den Bildschirmleser
    // (das Platzhalter-Cover zeigt weiter den Titel des ersten Bands)
    expect(find.text('Sherlock Holmes'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('^Sherlock Holmes, Arthur Conan Doyle')),
      findsOneWidget,
    );
    // Eine Reihe aus einem einzigen Band ist nicht zusammengefasst
    await show(t, book(number: 1, volumes: 1));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Sherlock Holmes'), findsNothing);
  });

  testWidgets('Listenzeile: zusammengefasste Reihe wie auf der Kachel', (
    t,
  ) async {
    Future<void> row(Book b) async {
      await t.pumpWidget(await appAround(Scaffold(body: BookRow(book: b))));
      await t.pump();
      expect(t.takeException(), isNull);
    }

    await row(book(number: 1, volumes: 4));
    expect(find.text('Sherlock Holmes'), findsOneWidget);
    expect(find.text('Arthur Conan Doyle · 4 Bände'), findsOneWidget);
    // Ein einzelner Band bleibt bei Titel und Nummer
    await row(book(number: 1, volumes: 1));
    expect(find.text('Sherlock Holmes'), findsNothing);
    expect(find.text('Arthur Conan Doyle · Sherlock Holmes 1'), findsOneWidget);
  });

  testWidgets('zusammengefasste Reihe: gelesen zählt die ganz gelesenen Bände', (
    t,
  ) async {
    double? bar() => t
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .singleOrNull
        ?.value;
    // Der erste Band ist gelesen, die Reihe noch nicht: kein Haken, Balken bei einem Viertel
    await show(
      t,
      book(number: 1, volumes: 4, read: 1, status: 'read', percent: 100),
    );
    expect(find.byIcon(Icons.check), findsNothing);
    expect(bar(), 0.25);
    expect(find.bySemanticsLabel(RegExp('Gelesen')), findsNothing);
    // Alle gelesen: Haken, kein Balken
    await show(t, book(number: 1, volumes: 4, read: 4));
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(bar(), isNull);
    // Nichts gelesen, auch wenn der erste Band angefangen ist
    await show(
      t,
      book(number: 1, volumes: 4, read: 0, status: 'reading', percent: 60),
    );
    expect((find.byIcon(Icons.check).evaluate().length, bar()), (0, null));

    // Liste: rechts „1/4“ statt der Prozent des ersten Bands
    Future<void> row(Book b) async {
      await t.pumpWidget(await appAround(Scaffold(body: BookRow(book: b))));
      await t.pump();
    }

    await row(book(number: 1, volumes: 4, read: 1, percent: 100));
    expect(find.text('1/4'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await row(book(number: 1, volumes: 4, read: 0, percent: 60));
    expect(find.textContaining('%'), findsNothing);
    await row(book(number: 1, volumes: 1, percent: 60));
    expect(find.textContaining('60'), findsOneWidget);
  });

  testWidgets('Haken „gelesen“ sitzt unten rechts und lässt das Band frei', (
    t,
  ) async {
    for (final (kind, width) in [
      ('comic', 130.0),
      ('comic', 96.0),
      ('audiodrama', 130.0),
    ]) {
      await show(
        t,
        book(number: 12, status: 'read', kind: kind),
        width: width,
      );
      final mark = check(t);
      expect(mark.bottomRight, cover(t).bottomRight - const Offset(6, 6));
      expect(mark.overlaps(t.getRect(ribbon)), isFalse, reason: '$kind $width');
      // Gelesen heißt: kein Fortschrittsbalken, der unter dem Haken läge
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }
    // Angefangen: Balken unten, kein Haken
    await show(t, book(number: 12, status: 'reading', percent: 40));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('abgeschaltet verschwindet das Band sofort und bleibt weg', (
    t,
  ) async {
    final settings = await AppSettings.load();
    expect(settings.seriesNumberOnCover, isTrue, reason: 'von Haus aus an');
    await show(t, book(number: 3), settings: settings);
    expect(find.text('3'), findsOneWidget);

    await settings.setSeriesNumberOnCover(false);
    await t.pump();
    expect(find.text('3'), findsNothing);
    expect((await AppSettings.load()).seriesNumberOnCover, isFalse);
    // Die Ansage für Screenreader nennt die Nummer weiter
    expect(find.bySemanticsLabel(RegExp('Sherlock Holmes 3')), findsOneWidget);

    await settings.setSeriesNumberOnCover(true);
    await t.pump();
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('das Band sieht im hellen Farbschema gleich aus', (t) async {
    Color? color(WidgetTester t) => t.widget<Text>(find.text('3')).style?.color;
    await show(t, book(number: 3), skin: Skin.light);
    final light = color(t);
    await show(t, book(number: 3), skin: Skin.dark);
    expect(light, color(t));
    expect(light, Skin.dark.accent);
  });
}
