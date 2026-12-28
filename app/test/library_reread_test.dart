import 'package:cartarium/pages/settings/library_admin.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

/// „Neu aus den Dateien einlesen“ entfernt alle Schlösser der Bibliothek. Deshalb fragt die
/// App vorher nach und sagt das dabei; erst die Bestätigung geht an den Server.
void main() {
  testWidgets('Rückfrage nennt die Schlösser; erst dann wird eingelesen', (
    t,
  ) async {
    useTestServer(t);
    await t.runAsync(() async {
      final posted = <String>[];
      final server = await TestServer.start((r) {
        if (r.method == 'POST') posted.add(r.uri.path);
        return switch (r.uri.path) {
          '/api/v1/libraries' => [
            {
              'id': 4,
              'name': 'Romane',
              'paths': ['/books/romane'],
              'kind': 'ebook',
              'audio_kind': 'audiobook',
              'audio_unit': 'folder',
              'book_count': 12,
              'audio_count': 0,
              'scanning': false,
              'waiting': false,
            },
          ],
          '/api/v1/libraries/4/reread' => <String, Object?>{},
          _ => null,
        };
      });
      await t.pumpWidget(await server.app(const LibrariesPage()));
      await settle(t);
      expect(t.takeException(), isNull);

      // Abgebrochen: nichts geht an den Server
      await t.tap(find.byTooltip('Neu aus den Dateien einlesen'));
      await settle(t);
      expect(find.textContaining('Bibliothek „Romane“'), findsOneWidget);
      expect(find.textContaining('alle Schlösser'), findsOneWidget);
      await t.tap(find.text('Abbrechen'));
      await settle(t);
      expect(posted, isEmpty);

      await t.tap(find.byTooltip('Neu aus den Dateien einlesen'));
      await settle(t);
      await t.tap(find.text('Neu einlesen'));
      await settle(t);
      expect(posted, ['/api/v1/libraries/4/reread']);
      expect(t.takeException(), isNull);
      await server.close();
    });
  });
}
