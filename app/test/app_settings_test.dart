import 'package:cartarium/audio/sleep_schedule.dart';
import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/models.dart';
import 'package:cartarium/core/repository.dart';
import 'package:cartarium/reader/reader_prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Benutzereinstellungen auf dem „Server“, mit Merge-Patch wie der echte
class _Server extends Repository {
  _Server(this.data) : super(Api('http://test'));
  final Json data;

  @override
  Future<Json> preferences() async => {...data};

  @override
  Future<void> patchPreferences(Map<String, Object?> changes) async =>
      _merge(data, changes);
}

/// JSON-Merge-Patch (RFC 7386) wie SQLite json_patch
void _merge(Json target, Map<String, Object?> patch) => patch.forEach((k, v) {
  if (v == null) {
    target.remove(k);
  } else if (v is Map<String, Object?> && target[k] is Json) {
    _merge(target[k] as Json, v);
  } else {
    target[k] = v is Map<String, Object?> ? {...v} : v;
  }
});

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
    expect(server.data..remove('reader'), {'language': 'en'});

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

  test(
    'Lese-Einstellungen gelten auf allen Geräten, auf Wunsch pro Buch',
    () async {
      final server = _Server({});
      final phone = await _device({});
      await phone.connect(server);
      await phone.setReaderPrefs(const ReaderPrefs(fontSize: 130));
      await phone.setReaderPrefs(const ReaderPrefs(strip: true), book: 7);
      await pumpEventQueue();

      final pc = await _device({});
      await pc.connect(server);
      expect(pc.readerPrefs.fontSize, 130);
      expect(pc.readerPrefsFor(7).strip, isTrue);
      expect(pc.readerPrefsFor(8).fontSize, 130);

      await pc.clearBookPrefs(7);
      await pumpEventQueue();
      expect(pc.bookPrefs(7), isNull);
      expect((server.data['reader_books'] as Json).containsKey('7'), isFalse);
    },
  );

  test('automatischer Schlaftimer gehört zum Konto', () async {
    final server = _Server({});
    final phone = await _device({});
    await phone.connect(server);
    expect(phone.autoSleep, isNull);
    await phone.setAutoSleep(const SleepSchedule(from: 1380, minutes: 45));
    await pumpEventQueue();

    final pc = await _device({});
    await pc.connect(server);
    expect((pc.autoSleep?.from, pc.autoSleep?.minutes), (1380, 45));
    await pc.setAutoSleep(null);
    await pumpEventQueue();
    await phone.connect(server);
    expect(phone.autoSleep, isNull);
  });

  test(
    '„Alle Felder zeigen“ beim Abgleich bleibt und gehört zum Konto',
    () async {
      final server = _Server({});
      final phone = await _device({});
      await phone.connect(server);
      expect(phone.matchShowAll, isFalse);
      await phone.setMatchShowAll(true);
      expect(phone.matchShowAll, isTrue);
      await pumpEventQueue();

      final pc = await _device({});
      await pc.connect(server);
      expect(pc.matchShowAll, isTrue);
      await pc.setMatchShowAll(false);
      await pumpEventQueue();
      await phone.connect(server);
      expect(phone.matchShowAll, isFalse);

      // Kennt das Konto den Schalter noch nicht, bleibt der Stand des Geräts
      final known = await _device({'match_show_all': true});
      await known.connect(_Server({}));
      expect(known.matchShowAll, isTrue);
    },
  );

  test(
    'Ausgeblendete Art liegt beim Server, bevor die Listen neu laden',
    () async {
      final server = _Server({});
      final phone = await _device({});
      await phone.connect(server);
      Object? seen;
      phone.addListener(() => seen = server.data['hidden_kinds']);
      await phone.setKindShown(BookKind.ebook, false);
      expect(seen, ['ebook']);
    },
  );

  test('Ohne Server baut die App trotzdem neu auf', () async {
    final phone = await _device({});
    await phone.connect(_Offline());
    var notified = false;
    phone.addListener(() => notified = true);
    await phone.setKindShown(BookKind.comic, false);
    expect(notified, isTrue);
    expect(phone.hiddenKinds, {BookKind.comic});
  });
}

class _Offline extends _Server {
  _Offline() : super({});

  @override
  Future<void> patchPreferences(Map<String, Object?> changes) async =>
      throw ApiException('network');
}
