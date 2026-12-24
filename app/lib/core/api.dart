import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

/// Ein Fehler des Servers: nur ein fester Code, die Oberfläche übersetzt ihn.
class ApiException implements Exception {
  ApiException(this.code, [this.status]);

  /// `network`, wenn der Server gar nicht antwortet; `wrong_server`, wenn dort etwas anderes läuft
  final String code;
  final int? status;

  @override
  String toString() => 'ApiException($code, $status)';
}

/// Zugangsdaten nach Anmeldung oder Erneuerung.
class Tokens {
  const Tokens(this.access, this.refresh);

  final String access;
  final String refresh;

  factory Tokens.fromJson(Map<String, dynamic> j) =>
      Tokens(j['access_token'] as String, j['refresh_token'] as String);
}

/// Der einzige Weg zum Server. Erneuert das Zugriffstoken bei 401 selbst,
/// und zwar nur einmal gleichzeitig, auch wenn viele Anfragen parallel scheitern.
///
/// Bevor irgendetwas anderes hinausgeht, muss sich die Gegenstelle als Cartarium Server
/// ausweisen ([identify]); vor Passwort und Erneuerungs-Token jedes Mal neu.
class Api {
  Api(String baseUrl, {this.onTokens, this.onSignedOut})
    : _dio = Dio(
        BaseOptions(
          baseUrl: '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/v1',
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 60),
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['identify'] != true) {
            try {
              await (_identified ??= identify());
            } on ApiException catch (e) {
              return handler.reject(
                DioException(requestOptions: options, error: e),
              );
            }
          }
          final access = _tokens?.access;
          if (access != null && options.extra['auth'] != false) {
            options.headers['Authorization'] = 'Bearer $access';
          }
          handler.next(options);
        },
        onError: (e, handler) async {
          // Nach einem Abbruch kann hinter der Adresse etwas anderes antworten (fremdes WLAN)
          if (e.response == null) _identified = null;
          final retried = e.requestOptions.extra['retried'] == true;
          if (e.response?.statusCode != 401 ||
              retried ||
              _tokens == null ||
              e.requestOptions.extra['auth'] == false) {
            return handler.next(e);
          }
          if (!await _refreshOnce()) return handler.next(e);
          final options = e.requestOptions..extra['retried'] = true;
          try {
            handler.resolve(await _dio.fetch(options));
          } on DioException catch (err) {
            handler.next(err);
          }
        },
      ),
    );
  }

  final Dio _dio;

  /// Speichert neue Tokens; erst danach werden sie benutzt.
  final FutureOr<void> Function(Tokens?)? onTokens;
  final void Function()? onSignedOut;
  Tokens? _tokens;
  Future<bool>? _refreshing;

  /// Laufende oder bestandene Prüfung der Gegenstelle
  Future<Map<String, dynamic>>? _identified;

  /// Diesen Namen meldet der Server seit der ersten Version unter `/system`.
  static const serverName = 'Cartarium Server';

  String get baseUrl => _dio.options.baseUrl;
  String? get accessToken => _tokens?.access;
  bool get signedIn => _tokens != null;

  void useTokens(Tokens? tokens) => _tokens = tokens;

  /// Fragt ohne Zugangsdaten, wer dort antwortet, und liefert die Angaben des Servers.
  /// Alles außer einem Cartarium Server ergibt `wrong_server`: HTML, 404, fremdes JSON,
  /// Weiterleitungen. Serverfehler (5xx) bleiben Serverfehler, etwa vom Proxy beim Neustart.
  Future<Map<String, dynamic>> identify() {
    final check = _askIdentity();
    _identified = check;
    // Nur eine bestandene Prüfung merken
    check.ignore();
    check.then<void>(
      (_) {},
      onError: (_) {
        if (identical(_identified, check)) _identified = null;
      },
    );
    return check;
  }

  Future<Map<String, dynamic>> _askIdentity() async {
    final Response<String> r;
    try {
      r = await _dio.get<String>(
        '/system',
        options: Options(
          extra: {'identify': true, 'auth': false},
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (_) => true,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
    } on DioException catch (e) {
      throw _toApiException(e);
    }
    final status = r.statusCode ?? 0;
    if (status >= 500) throw ApiException('http_$status', status);
    Object? data;
    try {
      data = jsonDecode(r.data ?? '');
    } on FormatException {
      // kein JSON, also nicht unser Server
    }
    if (data is Map<String, dynamic>) {
      if (status == 200 && data['name'] == serverName) return data;
      // Im Modus „nur Heimnetz“ nennt der Server seinen Namen nicht
      if (status == 403 && data['code'] == 'network_not_allowed') {
        throw ApiException('network_not_allowed');
      }
    }
    throw ApiException('wrong_server');
  }

  Future<bool> _refreshOnce() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<bool> _refresh() async {
    final refresh = _tokens?.refresh;
    if (refresh == null) return false;
    _identified = null;
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refresh},
        options: Options(extra: {'auth': false}),
      );
      await _setTokens(Tokens.fromJson(r.data!));
      return true;
    } on DioException catch (e) {
      // Nur bei abgelehntem Token abmelden; ohne Netz bleibt die Sitzung
      if (e.response?.statusCode == 401) {
        await _setTokens(null);
        onSignedOut?.call();
      }
      return false;
    }
  }

  /// Der Server verwirft das alte Erneuerungs-Token, sobald die neuen in Gebrauch sind.
  /// Deshalb liegen sie vorher sicher im Speicher.
  Future<void> _setTokens(Tokens? t) async {
    _tokens = t;
    await onTokens?.call(t);
  }

  /// Anmeldung, Einrichtung und OIDC-Austausch liefern alle neue Tokens.
  Future<void> signIn(String path, Map<String, dynamic> body) async {
    _identified = null;
    final data = await request<Map<String, dynamic>>(
      'POST',
      path,
      body: body,
      auth: false,
    );
    await _setTokens(Tokens.fromJson(data));
  }

  Future<void> signOut() async {
    final refresh = _tokens?.refresh;
    if (refresh != null) {
      _identified = null;
      try {
        await request<void>(
          'POST',
          '/auth/logout',
          body: {'refresh_token': refresh},
        );
      } on ApiException {
        // Abmelden klappt lokal auch ohne Server
      }
    }
    await _setTokens(null);
  }

  Future<T> request<T>(
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    bool auth = true,
    ResponseType? type,
  }) async {
    try {
      final r = await _dio.request<T>(
        path,
        data: body,
        queryParameters: query == null
            ? null
            : {
                for (final e in query.entries)
                  if (e.value != null && e.value != '') e.key: e.value,
              },
        options: Options(
          method: method,
          extra: {'auth': auth},
          responseType: type,
        ),
      );
      return r.data as T;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<T> get<T>(String path, [Map<String, Object?>? query]) =>
      request<T>('GET', path, query: query);
  Future<T> post<T>(String path, [Object? body]) =>
      request<T>('POST', path, body: body);
  Future<T> put<T>(String path, [Object? body]) =>
      request<T>('PUT', path, body: body);
  Future<T> patch<T>(String path, [Object? body]) =>
      request<T>('PATCH', path, body: body);
  Future<T> delete<T>(String path) => request<T>('DELETE', path);

  /// Gestreamter Upload roher Daten (große Dateien passen nicht in den Speicher).
  Future<void> upload(
    String path,
    Stream<List<int>> data,
    int length, {
    String method = 'PUT',
    Map<String, Object?>? query,
  }) async {
    try {
      await _dio.request<void>(
        path,
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {
            Headers.contentTypeHeader: 'application/octet-stream',
            Headers.contentLengthHeader: length,
          },
          sendTimeout: const Duration(minutes: 30),
        ),
      );
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  /// Lädt direkt in eine Datei, ohne alles im Speicher zu halten (offline speichern).
  Future<void> download(
    String path,
    String savePath, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancel,
  }) async {
    try {
      await _dio.download(
        path,
        savePath,
        onReceiveProgress: onProgress,
        cancelToken: cancel,
        options: Options(receiveTimeout: const Duration(minutes: 5)),
      );
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  /// Datei als Datenstrom (Leser in der App holt sie über den lokalen Server)
  Future<(Stream<List<int>>, int?)> stream(String path) async {
    try {
      final r = await _dio.get<ResponseBody>(
        path,
        options: Options(responseType: ResponseType.stream),
      );
      final body = r.data!;
      return (body.stream, body.contentLength >= 0 ? body.contentLength : null);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  /// Rohdaten, z. B. für Cover und Comicseiten
  Future<List<int>> bytes(String path, [Map<String, Object?>? query]) =>
      request<List<int>>('GET', path, query: query, type: ResponseType.bytes);

  static ApiException _toApiException(DioException e) {
    if (e.error case final ApiException own) return own;
    final data = e.response?.data;
    if (data is Map && data['code'] is String)
      return ApiException(data['code'] as String, e.response?.statusCode);
    if (e.response == null) {
      // Kein stiller Rückfall auf http, wenn das Zertifikat nicht stimmt
      final certificate =
          e.type == DioExceptionType.badCertificate ||
          '${e.error}'.contains('CERTIFICATE_VERIFY_FAILED');
      return ApiException(certificate ? 'certificate' : 'network');
    }
    return ApiException(
      'http_${e.response!.statusCode}',
      e.response!.statusCode,
    );
  }
}
