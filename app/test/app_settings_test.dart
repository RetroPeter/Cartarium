import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Benutzereinstellungen auf dem „Server“, mit Merge-Patch wie der echte
class _Server extends Repository {
  _Server(this.data) : super(Api('http://test'));
  final Json data;

  @override
  Future<Json> preferences() async => {...data};

  @override
  Future<void> patchPreferences(Map<String, Object?> changes) async {
    changes.forEach((k, v) => v == null ? data.remove(k) : data[k] = v);
  }
}

Future<AppSettings> _device(Map<String, Object> local) async {
  SharedPreferences.setMockInitialValues(local);
  return AppSettings.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Sprache wird standardmäßig abgeglichen, Darstellung nicht', () async {
    final server = _Server({});
    final phone = await _device({'locale': 'en', 'appearance': 'oled'});
    await phone.connect(server);
    await pumpEventQueue();
    // Erstes Gerät: seine Sprache wird die gemeinsame, die Darstellung bleibt privat
    expect(server.data, {'language': 'en'});

    final pc = await _device({'appearance': 'light'});
    await pc.connect(server);
    expect((pc.locale?.languageCode, pc.appearance), ('en', Appearance.light));
  });

  test(
    'Schalter selbst sind synchron und nehmen den Wert des Geräts mit',
    () async {
      final server = _Server({'language': 'de'});
      final phone = await _device({'appearance': 'oled'});
      await phone.connect(server);
      await phone.setSyncAppearance(true);
      await phone.setSyncLanguage(false);
      await pumpEventQueue();
      expect(server.data['sync_appearance'], true);
      expect(server.data['appearance'], 'oled');
      expect(server.data['sync_language'], false);

      final pc = await _device({'locale': 'en', 'appearance': 'light'});
      await pc.connect(server);
      expect(pc.syncAppearance, isTrue);
      expect(pc.appearance, Appearance.oled);
      // Sprache nicht mehr abgeglichen: der PC behält Englisch
      expect(pc.locale?.languageCode, 'en');

      // Änderung auf dem PC geht an den Server, „Sprache des Geräts“ ausdrücklich
      await pc.setAppearance(Appearance.dark);
      await pc.setSyncLanguage(true);
      await pc.setLanguage(null);
      await pumpEventQueue();
      expect(
        (server.data['appearance'], server.data['language']),
        ('dark', 'system'),
      );
    },
  );

  test('ohne Server bleibt alles auf dem Gerät', () async {
    final s = await _device({'locale': 'en'});
    await s.connect(null);
    await s.setLanguage('de');
    expect(s.locale?.languageCode, 'de');
  });
}
