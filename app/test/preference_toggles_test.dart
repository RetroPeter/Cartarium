import 'package:cartarium/core/app_info.dart';
import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/session.dart';
import 'package:cartarium/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Umschalter auf der Anmeldeseite zeigen sofort die neue Wahl', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Cartarium',
      packageName: 'test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await loadAppInfo();
    final settings = await AppSettings.load();
    await settings.setLanguage('de');
    await t.pumpWidget(
      CartariumApp(session: await Session.load(), settings: settings),
    );
    await t.pumpAndSettle();
    final wrong = <String>[];
    for (final label in ['Hell', 'Dunkel', 'OLED', 'System', 'Hell', 'EN']) {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pumpAndSettle();
      final chosen = t.widget<Text>(find.text(label == 'EN' ? 'EN' : label));
      if (chosen.style!.fontWeight != FontWeight.w600) wrong.add(label);
    }
    expect(wrong, isEmpty);
  });
}
