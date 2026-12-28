import 'package:cartarium/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_app.dart';

/// Abschnittsüberschriften: Am Handy passt eine lange nicht in eine Zeile. Sie bricht dann
/// um, statt rechts abgeschnitten zu werden; kurze bleiben einzeilig mit Linie daneben.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('lange Überschrift bricht um, kurze bleibt einzeilig', (t) async {
    Future<Size> heading(String text, {Widget? trailing}) async {
      await t.pumpWidget(
        await appAround(
          Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 358,
                child: SectionHeading(text, trailing: trailing),
              ),
            ),
          ),
        ),
      );
      // Abgeschnittenes meldet Flutter im Test als Fehler
      expect(t.takeException(), isNull, reason: text);
      return t.getSize(find.byType(SectionHeading));
    }

    final short = await heading('Sprache');
    final long = await heading('Automatisch als gelesen markieren');
    expect(long.height, greaterThan(short.height * 1.5));
    expect(long.width, 358);
    final text = t.getSize(find.text('AUTOMATISCH ALS GELESEN MARKIEREN'));
    expect(text.width, lessThanOrEqualTo(358 - 10 - 10 - 6));

    // Auch neben einem breiteren Abschluss (Knopf „Alle“) bleibt alles im Rahmen
    final button = TextButton(onPressed: () {}, child: const Text('Alle'));
    final withButton = await heading('Zuletzt hinzugefügt', trailing: button);
    expect(withButton.width, 358);
  });
}
