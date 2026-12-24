import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../offline/book_cache.dart';
import '../offline/offline_store.dart';
import 'api.dart';
import 'models.dart';
import 'repository.dart';
import 'server_url.dart';
import 'web_url.dart' show secureContext;

/// Verbindung zum Server und angemeldeter Benutzer. Die Oberfläche hört auf Änderungen.
class Session extends ChangeNotifier {
  Session._(this._prefs, this._secure);

  static const _serverKey = 'server_url';
  static const _refreshKey = 'refresh_token';
  static const _accessKey = 'access_token';
  static const _lastUserKey = 'last_user';
  static const _serverIdKey = 'server_id';

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  Api? _api;
  String? _url;
  SystemInfo? _system;
  User? _user;
  OfflineStore? _offline;
  User? _offlineUser;

  Api get api => _api!;
  SystemInfo? get system => _system;
  User? get user => _user;
  String? get serverUrl => _prefs.getString(_serverKey);
  bool get hasServer => _api != null;
  bool get signedIn => _user != null;

  /// Offline gespeicherte Bücher des angemeldeten Kontos (nicht im Browser)
  OfflineStore? get offline => _offline;

  /// Zwischenspeicher zuletzt gelesener Bücher des angemeldeten Kontos (nicht im Browser)
  BookCache? get cache => _cache;
  BookCache? _cache;

  /// Server nicht erreichbar, aber gespeicherte Bücher da: die App zeigt nur diese.
  bool get offlineMode => _user == null && _offlineUser != null;

  /// Warum die App beim Start nicht verbinden konnte
  ApiException? get offlineReason => _offlineReason;
  ApiException? _offlineReason;

  /// So lange wartet die App auf https, wenn danach noch http möglich ist.
  static const httpsWait = Duration(seconds: 4);

  /// Im Browser kommt die App vom Server selbst, die Adresse steht also fest.
  static bool get fixedServer => kIsWeb;

  static Future<Session> load() async {
    final s = Session._(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
    await s._restore();
    return s;
  }

  Future<void> _restore() async {
    final url = fixedServer ? Uri.base.origin : serverUrl;
    // Eine früher gemerkte http-Adresse im Internet verbindet nicht mehr;
    // die Anmeldeseite zeigt dann den Grund.
    if (url == null || !fixedServer && !serverAllowed(url)) return;
    _connectTo(url);
    // Unlesbare Daten (Schlüsselspeicher, Dateien) dürfen den Start nicht verhindern;
    // dann beginnt die App auf der Anmeldeseite, und gelöscht wird nichts.
    try {
      await _resume();
    } on ApiException catch (e) {
      _offlineReason = e;
      try {
        await _startOffline();
      } catch (e) {
        debugPrint('Offline-Start: $e');
      }
    } catch (e) {
      debugPrint('Start: $e');
    }
  }

  /// Mit der gespeicherten Anmeldung weitermachen, sofern es eine gibt. Nur wenn der
  /// Server sie ablehnt, ist sie weg; bei jedem anderen Fehler bleibt sie gespeichert.
  Future<void> _resume() async {
    final tokens = await _readTokens();
    if (tokens == null) return;
    api.useTokens(tokens);
    try {
      await refreshAccount();
    } on ApiException {
      if (api.signedIn) rethrow;
      await _forget();
    }
  }

  /// Gespeicherte Bücher des zuletzt angemeldeten Kontos zeigen, sofern die Frist nicht um ist.
  Future<void> _startOffline() async {
    final last = _lastUser;
    if (last == null) return;
    final store = await OfflineStore.open(_url!, last.id);
    if (store == null) return;
    if (await store.expired()) {
      await store.removeAll();
      return;
    }
    if (store.isEmpty) return;
    _offline = store;
    _offlineUser = last;
  }

  User? get _lastUser {
    final raw = _prefs.getString(_lastUserKey);
    if (raw == null) return null;
    try {
      return User.fromJson(jsonDecode(raw) as Json);
    } catch (_) {
      return null; // beschädigt: wie nie angemeldet
    }
  }

  /// Aus dem Offline-Modus erneut verbinden
  Future<void> reconnect() => refreshAccount();

  void _connectTo(String url) {
    _url = url;
    _api = Api(
      url,
      onTokens: _storeTokens,
      onSignedOut: () {
        unawaited(_forget().whenComplete(notifyListeners));
      },
    );
  }

  // Die Anmeldung liegt im Schlüsselspeicher des Systems. Im Browser auf einer
  // http-Seite im eigenen Netz kann er nicht verschlüsseln; dort liegt sie
  // unverschlüsselt im Speicher des Browsers wie die übrigen Einstellungen.
  Future<void> _storeTokens(Tokens? t) async {
    if (t == null) return _forget();
    if (!secureContext) {
      await _prefs.setString(_refreshKey, t.refresh);
      await _prefs.setString(_accessKey, t.access);
      return;
    }
    await _secure.write(key: _refreshKey, value: t.refresh);
    await _secure.write(key: _accessKey, value: t.access);
  }

  Future<Tokens?> _readTokens() async {
    final (refresh, access) = secureContext
        ? (
            await _secure.read(key: _refreshKey),
            await _secure.read(key: _accessKey),
          )
        : (_prefs.getString(_refreshKey), _prefs.getString(_accessKey));
    return refresh == null ? null : Tokens(access ?? '', refresh);
  }

  Future<void> _deleteTokens() async {
    if (!secureContext) {
      await _prefs.remove(_refreshKey);
      await _prefs.remove(_accessKey);
      return;
    }
    await _secure.delete(key: _refreshKey);
    await _secure.delete(key: _accessKey);
  }

  /// Abgemeldet oder Anmeldung abgelehnt (Konto gelöscht, Passwort geändert):
  /// offline gespeicherte Bücher gehen mit.
  /// Server und App lösen das beim Abmelden mehrfach aus; gelöscht wird nur einmal.
  Future<void> _forget() =>
      _forgetting ??= _deleteAccount().whenComplete(() => _forgetting = null);
  Future<void>? _forgetting;

  Future<void> _deleteAccount() async {
    _user = null;
    _offlineUser = null;
    await _deleteTokens();
    final last = _lastUser;
    final store =
        _offline ??
        (last == null || _url == null
            ? null
            : await OfflineStore.open(_url!, last.id));
    _offline = null;
    await store?.removeAll();
    final cache =
        _cache ??
        (kIsWeb || last == null || _url == null
            ? null
            : await BookCache.open(_url!, last.id));
    _cache = null;
    await cache?.clear();
    await _prefs.remove(_lastUserKey);
  }

  /// Prüft eine Server-Adresse und merkt sie sich, wenn dort ein Cartarium Server
  /// läuft; eine gespeicherte Anmeldung gilt nur für dieselbe Adresse. Antwortet unter `https://`
  /// niemand, folgt im eigenen Netz `http://`; ein Zertifikatsfehler bricht sofort ab.
  Future<SystemInfo> connect(String url) async {
    final candidates = fixedServer ? [url] : serverCandidates(url);
    if (candidates.isEmpty) {
      throw ApiException(
        url.contains('://') ? 'http_not_local' : 'invalid_server_url',
      );
    }
    _system = null;
    for (final candidate in candidates) {
      _connectTo(candidate);
      try {
        final check = api.identify();
        _system = SystemInfo.fromJson(
          // Schweigt https, soll http im eigenen Netz bald drankommen
          await (candidate == candidates.last
              ? check
              : check.timeout(
                  httpsWait,
                  onTimeout: () => throw ApiException('network'),
                )),
        );
      } on ApiException catch (e) {
        if (e.code == 'network' && candidate != candidates.last) continue;
        rethrow;
      }
      if (!fixedServer && candidate != serverUrl) {
        _offline = null;
        await _moveOffline(candidate);
        await _deleteTokens();
        await _prefs.setString(_serverKey, candidate);
      }
      break;
    }
    await _resume();
    notifyListeners();
    return _system!;
  }

  /// Derselbe Server unter neuer Adresse (https, VPN): Die gespeicherten Bücher ziehen mit.
  /// Bei einem anderen Server bleiben sie unter der alten Adresse liegen.
  Future<void> _moveOffline(String url) async {
    final (old, last) = (serverUrl, _lastUser);
    final id = _system?.id;
    if (old == null || last == null || id == null) return;
    if (id == _prefs.getString(_serverIdKey))
      await OfflineStore.move(old, url, last.id);
  }

  /// Meldet an. Läuft unter der Adresse inzwischen etwas anderes, geht es
  /// zurück zur Eingabe der Adresse.
  Future<void> _signIn(String path, Json body) async {
    try {
      await api.signIn(path, body);
    } on ApiException catch (e) {
      if (e.code == 'wrong_server') _system = null;
      rethrow;
    }
    await refreshAccount();
  }

  Future<void> login(String username, String password) => _signIn(
    '/auth/login',
    {'username': username, 'password': password, 'device': _device},
  );

  Future<void> setup(String username, String password, String displayName) =>
      _signIn('/system/setup', {
        'username': username,
        'password': password,
        'display_name': displayName,
        'device': _device,
      });

  /// Zweiter Schritt der OIDC-Anmeldung: Einmal-Code gegen Tokens tauschen.
  Future<void> exchangeOidcCode(String code) =>
      _signIn('/auth/oidc/exchange', {'code': code});

  Future<void> refreshAccount() async {
    _system = SystemInfo.fromJson(await api.identify());
    final user = User.fromJson(await api.get<Json>('/me'));
    _user = user;
    _offlineUser = null;
    await _prefs.setString(_lastUserKey, jsonEncode(user.toJson()));
    if (_system?.id case final id?) {
      await _prefs.setString(_serverIdKey, id);
    } else {
      await _prefs.remove(_serverIdKey);
    }
    if (_offline?.userId != user.id)
      _offline = await OfflineStore.open(_url!, user.id);
    if (!kIsWeb) _cache = await BookCache.open(_url!, user.id);
    notifyListeners();
    // Warteschlange senden und Rechte abgleichen; ohne Netz klappt es beim nächsten Mal
    unawaited(_offline?.sync(Repository(api), user).catchError((_) {}));
  }

  Future<void> logout() async {
    await api.signOut();
    await _forget();
    notifyListeners();
  }

  /// Nur in der App: zurück zur Eingabe der Server-Adresse.
  Future<void> changeServer() async {
    if (signedIn) await logout();
    await _prefs.remove(_serverKey);
    _api = null;
    _system = null;
    notifyListeners();
  }

  /// Aus dem Offline-Modus zur Eingabe der Adresse. Bücher, Anmeldung und bisherige
  /// Adresse bleiben gespeichert, bis eine andere Adresse verbunden ist.
  void editServer() {
    _offlineUser = null;
    _api = null;
    _system = null;
    notifyListeners();
  }

  /// Gibt es Bücher, zu denen man von der Eingabe der Adresse zurückkann?
  bool get canGoOffline => !signedIn && _offline != null;

  /// Von der Eingabe der Adresse zurück zu den offline gespeicherten Büchern
  Future<void> showOffline() async {
    final url = serverUrl;
    if (url == null) return;
    _connectTo(url);
    if (await _readTokens() case final tokens?) api.useTokens(tokens);
    await _startOffline();
    notifyListeners();
  }

  static String get _device => kIsWeb ? 'Browser' : defaultTargetPlatform.name;
}
