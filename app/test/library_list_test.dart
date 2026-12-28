import 'package:cartarium/core/models.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:cartarium/pages/book_page.dart';
import 'package:cartarium/pages/settings/library_list.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Library _lib(
  int id,
  String name, {
  int books = 10,
  int? audio = 0,
  String kind = 'audiobook',
  String? type,
  String unit = 'folder',
  String path = '/books/x',
  bool scanning = false,
}) => Library.fromJson({
  'id': id,
  'name': name,
  'paths': ['$path$id'],
  'kind': type,
  'audio_kind': kind,
  'audio_unit': unit,
  'book_count': books,
  'audio_count': ?audio,
  'scanning': scanning,
  'waiting': false,
});

void main() {
  test('Art der Bibliothek: was am meisten drin ist', () {
    expect(libraryGroup(_lib(1, 'Romane')), BookKind.ebook);
    expect(libraryGroup(_lib(1, 'Hören', audio: 10)), BookKind.audiobook);
    expect(
      libraryGroup(_lib(1, 'Krimis', audio: 8, kind: 'audiodrama')),
      BookKind.audiodrama,
    );
    expect(libraryGroup(_lib(1, 'Gemischt', audio: 4)), BookKind.ebook);
    // Ein Begleitheft macht eine Hörbibliothek nicht zur E-Book-Bibliothek
    expect(libraryGroup(_lib(1, 'Hörbücher', audio: 9)), BookKind.audiobook);
    // Server vor 1.6.0 ohne Zahl: zählt als E-Book-Bibliothek, steht also unter „Bibliothek“
    expect(libraryGroup(_lib(1, 'Alt', audio: null)), BookKind.ebook);
    // Leer: der Ordnername entscheidet wie beim Anlegen
    expect(libraryGroup(_lib(1, 'Neu', books: 0)), BookKind.ebook);
    Library empty(String path, [String kind = 'audiobook']) =>
        _lib(1, 'Neu', books: 0, path: path, kind: kind);
    expect(libraryGroup(empty('/audiobooks/')), BookKind.audiobook);
    expect(libraryGroup(empty('/x/', 'audiodrama')), BookKind.audiodrama);
    // Festgelegte Art geht vor, egal was drin ist
    expect(libraryGroup(_lib(1, 'Mangas', type: 'comic')), BookKind.comic);
    expect(
      libraryGroup(_lib(1, 'Hören', audio: 10, type: 'ebook')),
      BookKind.ebook,
    );
  });

  final libraries = [
    _lib(
      1,
      'Krimis',
      audio: 10,
      kind: 'audiodrama',
      type: 'audiodrama',
      unit: 'file',
    ),
    _lib(2, 'Romane', type: 'ebook'),
    _lib(3, 'Ratgeber', audio: 10, type: 'audiobook', scanning: true),
    _lib(4, 'Kinderbücher', type: 'ebook'),
    _lib(5, 'Mangas', type: 'comic'),
  ];

  Future<List<(int, LibraryAction)>> show(
    WidgetTester t,
    Size size,
    List<Library> libraries,
  ) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final done = <(int, LibraryAction)>[];
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        theme: Skin.light.toTheme(),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: LibraryList(
              libraries: libraries,
              onAction: (b, a) => done.add((b.id, a)),
            ),
          ),
        ),
      ),
    );
    return done;
  }

  // Breit steht die Art auch in der Zeile jeder Bibliothek: die Überschrift kommt zuerst
  double y(WidgetTester t, String text) =>
      t.getTopLeft(find.text(text).first).dy;

  for (final (name, size) in [
    ('Tablet', const Size(1000, 1400)),
    ('Handy', const Size(340, 1400)),
  ]) {
    testWidgets('$name: jede Bibliothek steht unter ihrer Art', (t) async {
      await show(t, size, libraries);
      final order = [
        'E-Books', 'Romane', 'Kinderbücher', //
        'Comics', 'Mangas', 'Hörbücher', 'Ratgeber', 'Hörspiele', 'Krimis',
      ].map((n) => y(t, n)).toList();
      expect(order, [...order]..sort());
      expect(find.text('2 Bibliotheken · 20 Titel'), findsOneWidget);
      // Zuklappen blendet nur diese Gruppe aus
      await t.tap(find.text('E-Books').first);
      await t.pump();
      expect(find.text('Romane'), findsNothing);
      expect(find.text('Krimis'), findsOneWidget);
    });
  }

  testWidgets('Art je Bibliothek, Aufteilung nur bei Hörbibliotheken', (
    t,
  ) async {
    final done = await show(t, const Size(1000, 1400), libraries);
    expect(find.text('Hörspiele · pro Datei'), findsOneWidget);
    expect(find.text('Hörbücher · pro Ordner'), findsOneWidget);
    // Zeilentext der Bibliotheken; die Überschrift der Gruppe zählt mit
    expect(find.text('Comics'), findsNWidgets(2));
    await t.tap(find.text('Hörspiele · pro Datei'));
    // Während des Einlesens gesperrt
    await t.tap(find.text('Hörbücher · pro Ordner'));
    await t.tap(find.byTooltip('Löschen').first);
    expect(done, [(1, LibraryAction.mode), (2, LibraryAction.delete)]);
  });

  testWidgets('„Neu aus den Dateien einlesen“ je Bibliothek', (t) async {
    final done = await show(t, const Size(1000, 1400), libraries);
    final reread = find.byTooltip('Neu aus den Dateien einlesen');
    expect(reread, findsNWidgets(libraries.length));
    // In der Reihenfolge der Liste: Romane, Kinderbücher, Mangas, Ratgeber, Krimis
    await t.tap(reread.first);
    // Während des Einlesens gesperrt
    await t.tap(reread.at(3));
    expect(done, [(2, LibraryAction.reread)]);
  });

  testWidgets('Handy: „Neu aus den Dateien einlesen“ steht im Menü', (t) async {
    final done = await show(t, const Size(340, 1400), libraries);
    await t.tap(find.byTooltip('Aktionen').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Neu aus den Dateien einlesen'));
    await t.pumpAndSettle();
    expect(done, [(2, LibraryAction.reread)]);
  });

  testWidgets('ohne festgelegte Art: eigene Gruppe mit Hinweis ganz oben', (
    t,
  ) async {
    final done = await show(t, const Size(1000, 1400), [
      _lib(1, 'Romane', type: 'ebook'),
      _lib(2, 'Alt'),
    ]);
    expect(y(t, 'Art noch nicht festgelegt'), lessThan(y(t, 'E-Books')));
    expect(find.textContaining('älteren Version'), findsOneWidget);
    await t.tap(find.text('Art festlegen'));
    expect(done, [(2, LibraryAction.mode)]);
  });

  testWidgets('Handy: Aktionen im Menü', (t) async {
    final done = await show(t, const Size(340, 1400), libraries);
    await t.tap(find.byTooltip('Aktionen').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Neu scannen'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Aktionen').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Art der Bibliothek'));
    await t.pumpAndSettle();
    expect(done, [(2, LibraryAction.scan), (1, LibraryAction.mode)]);
  });

  testWidgets('älterer Server: eine Liste ohne Einteilung', (t) async {
    await show(t, const Size(1000, 1400), [
      _lib(1, 'Krimis', audio: null),
      _lib(2, 'Romane', audio: null),
    ]);
    expect(find.text('E-Books'), findsNothing);
    expect(find.text('Krimis'), findsOneWidget);
    // Ein so alter Server kennt keine Art; festlegen geht erst nach seinem Update
    expect(find.text('Art festlegen'), findsNWidgets(2));
  });

  test('Dateien nach CD-Ordnern', () {
    BookFile file(int n, String? disc) => BookFile.fromJson({
      'position': n,
      'format': 'mp3',
      'size': 1,
      'disc': disc,
    });
    List<(String?, int)> shape(List<BookFile> files) => [
      for (final (disc, list) in discsOf(files)) (disc, list.length),
    ];
    expect(shape([file(0, 'CD1'), file(1, 'CD1'), file(2, 'CD2')]), [
      ('CD1', 2),
      ('CD2', 1),
    ]);
    expect(shape([file(0, null), file(1, 'CD1')]), [(null, 1), ('CD1', 1)]);
    expect(shape([file(0, 'CD1')]), [(null, 1)]);
  });
}
