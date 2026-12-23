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

/// Verbindung zum Server und angemeldeter Benutzer. Die Oberfläche hört auf Änderungen.
class Session extends ChangeNotifier {
  Session._(this._prefs, this._secure);

  static const _serverKey = 'server_url';
  static const _refreshKey = 'refresh_token';
  static const _accessKey = 'access_token';
  static const _lastUserKey = 'last_user';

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
    final refresh = await _secure.read(key: _refreshKey);
    if (refresh == null) return;
    _api!.useTokens(Tokens(await _secure.read(key: _accessKey) ?? '', refresh));
    try {
      await refreshAccount();
    } on ApiException catch (e) {
      // Ohne Netz oder bei Serverfehler bleibt die Anmeldung gespeichert
      if (e.code == 'network' || (e.status ?? 0) >= 500) {
        await _startOffline();
      } else {
        await _forget();
      }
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
    return raw == null ? null : User.fromJson(jsonDecode(raw) as Json);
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

  Future<void> _storeTokens(Tokens? t) async {
    if (t == null) return _forget();
    await _secure.write(key: _refreshKey, value: t.refresh);
    await _secure.write(key: _accessKey, value: t.access);
  }

  /// Abgemeldet oder Anmeldung abgelehnt (Konto gelöscht, Passwort geändert):
  /// offline gespeicherte Bücher gehen mit.
  Future<void> _forget() async {
    _user = null;
    _offlineUser = null;
    await _secure.delete(key: _refreshKey);
    await _secure.delete(key: _accessKey);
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

  /// Prüft eine Server-Adresse und merkt sie sich. Antwortet unter `https://`
  /// niemand, folgt im eigenen Netz `http://`; ein Zertifikatsfehler bricht sofort ab.
  Future<SystemInfo> connect(String url) async {
    final candidates = fixedServer ? [url] : serverCandidates(url);
    for (final candidate in candidates) {
      _connectTo(candidate);
      try {
        _system = SystemInfo.fromJson(
          await api.request<Json>('GET', '/system', auth: false),
        );
      } on ApiException catch (e) {
        if (e.code == 'network' && candidate != candidates.last) continue;
        rethrow;
      }
      if (!fixedServer) await _prefs.setString(_serverKey, candidate);
      break;
    }
    notifyListeners();
    return _system!;
  }

  Future<void> login(String username, String password) async {
    await api.signIn('/auth/login', {
      'username': username,
      'password': password,
      'device': _device,
    });
    await refreshAccount();
  }

  Future<void> setup(
    String username,
    String password,
    String displayName,
  ) async {
    await api.signIn('/system/setup', {
      'username': username,
      'password': password,
      'display_name': displayName,
      'device': _device,
    });
    await refreshAccount();
  }

  /// Zweiter Schritt der OIDC-Anmeldung: Einmal-Code gegen Tokens tauschen.
  Future<void> exchangeOidcCode(String code) async {
    await api.signIn('/auth/oidc/exchange', {'code': code});
    await refreshAccount();
  }

  Future<void> refreshAccount() async {
    _system ??= SystemInfo.fromJson(
      await api.request<Json>('GET', '/system', auth: false),
    );
    final user = User.fromJson(await api.get<Json>('/me'));
    _user = user;
    _offlineUser = null;
    await _prefs.setString(_lastUserKey, jsonEncode(user.toJson()));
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

  static String get _device => kIsWeb ? 'Browser' : defaultTargetPlatform.name;
}
