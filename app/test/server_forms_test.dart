import 'dart:convert';

import 'package:cartarium/pages/settings/server_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

/// Einstellungen → Metadaten: „Datei daneben“ wirkt nur zusammen mit dem Schreiben in
/// Dateien. „CBR und CB7 in CBZ umwandeln“ löscht Originale: Deshalb nennt die App vor dem
/// Speichern die Anzahl und fragt nach; erst die Bestätigung geht an den Server.
void main() {
  testWidgets(
    'Datei daneben braucht den oberen Schalter; Umwandeln fragt nach',
    (t) async {
      useTestServer(t, size: const Size(980, 2600));
      await t.runAsync(() async {
        final settings = <String, Object?>{};
        final patched = <Object?>[];
        final server = await TestServer.start((r) async {
          switch (r.uri.path) {
            case '/api/v1/settings':
              if (r.method == 'PATCH') {
                final body = jsonDecode(await utf8.decoder.bind(r).join());
                patched.add(body);
                settings.addAll(body as Map<String, Object?>);
              }
              return settings;
            case '/api/v1/settings/convertible-comics':
              return {'count': 37};
            default:
              return null;
          }
        });
        await t.pumpWidget(
          await server.app(const ServerFormPage(ServerForm.metadata)),
        );
        await settle(t);
        expect(t.takeException(), isNull);

        SwitchListTile tile(String title) =>
            t.widget(find.widgetWithText(SwitchListTile, title));
        const write = 'Beim Speichern auch in die Datei schreiben';
        const beside = 'Sonst eine Datei daneben anlegen';
        const convert = 'CBR und CB7 in CBZ umwandeln';

        // Ohne den oberen Schalter ist „Datei daneben“ nicht bedienbar
        expect(tile(beside).onChanged, isNull);
        await t.tap(find.text(write));
        await t.pump();
        expect(tile(beside).onChanged, isNotNull);
        expect(tile(beside).value, isFalse);

        expect(
          find.textContaining('Das Original wird gelöscht'),
          findsOneWidget,
        );
        await t.tap(find.text(convert));
        await t.pump();
        expect(tile(convert).value, isTrue);

        // Abgebrochen: nichts geht an den Server, die Änderung bleibt offen
        await t.tap(find.text('Speichern'));
        await settle(t);
        expect(
          find.textContaining(
            '37 Comics werden beim nächsten Einlesen umgewandelt',
          ),
          findsOneWidget,
        );
        await t.tap(find.text('Abbrechen'));
        await settle(t);
        expect(patched, isEmpty);
        expect(tile(convert).value, isTrue);

        await t.tap(find.text('Speichern'));
        await settle(t);
        await t.tap(find.text('Umwandeln'));
        await settle(t);
        expect(patched, [
          {'write_on_save': 'true', 'convert_comics': 'true'},
        ]);

        // Schon eingeschaltet: Eine andere Änderung fragt nicht noch einmal
        await t.tap(find.text(beside));
        await t.pump();
        await t.tap(find.text('Speichern'));
        await settle(t);
        expect(find.text('Umwandeln'), findsNothing);
        expect(patched.last, {'write_sidecar': 'true'});
        expect(t.takeException(), isNull);
        await server.close();
      });
    },
  );
}
