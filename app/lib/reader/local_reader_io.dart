import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

/// Kleiner Server nur auf dem Gerät (127.0.0.1): liefert die Leserseite aus den
/// App-Daten und das Buch aus dem Offline-Speicher oder vom Cartarium Server.
/// So läuft der Leser offline und online gleich. Ein zufälliger Pfadteil
/// verhindert, dass andere Apps auf dem Gerät mitlesen.
class LocalReader {
  LocalReader._(this._http, this._secret) {
    _http.listen(_handle);
  }

  static Future<LocalReader>? _instance;

  static Future<LocalReader?> start() => _instance ??= _bind();

  static Future<LocalReader> _bind() async {
    final random = Random.secure();
    final secret = List.generate(
      24,
      (_) => random.nextInt(36).toRadixString(36),
    ).join();
    return LocalReader._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      secret,
    );
  }

  final HttpServer _http;
  final String _secret;

  /// Werden vom geöffneten Leser gesetzt
  BookSource? source;
  PageSource? pageSource;

  String get _base => 'http://127.0.0.1:${_http.port}/$_secret';
  String get pageUrl => '$_base/reader/index.html';
  String bookUrl(int id, int position) => '$_base/book/$id/$position';

  /// Davor kommt die Seitennummer (ab 0)
  String comicPagesUrl(int id) => '$_base/page/$id';

  static const _csp =
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; "
      "style-src 'self' 'unsafe-inline' blob:; img-src 'self' data: blob:; "
      "font-src 'self' data: blob:; connect-src 'self' blob:; media-src 'self' blob:; "
      "worker-src 'self' blob:; frame-src 'self' blob:; base-uri 'self'";

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'mjs': 'text/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'json': 'application/json',
    'wasm': 'application/wasm',
  };

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    final parts = req.uri.pathSegments;
    try {
      if (req.method != 'GET' || parts.length < 3 || parts[0] != _secret) {
        res.statusCode = HttpStatus.notFound;
      } else if (parts[1] == 'reader' && !parts.contains('..')) {
        final path = parts.skip(2).join('/');
        final bytes = await rootBundle.load('web/reader/$path');
        res.headers
          ..set(
            HttpHeaders.contentTypeHeader,
            _types[path.split('.').last] ?? 'application/octet-stream',
          )
          ..set('Content-Security-Policy', _csp)
          ..set('X-Content-Type-Options', 'nosniff');
        res.add(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } else if (parts[1] == 'book' && parts.length == 4) {
        final id = int.tryParse(parts[2]);
        final position = int.tryParse(parts[3]);
        final book = id == null || position == null
            ? null
            : await source?.call(id, position);
        if (book == null) {
          res.statusCode = HttpStatus.notFound;
        } else {
          res.headers.contentType = ContentType.binary;
          if (book.length != null) res.contentLength = book.length!;
          await res.addStream(book.data);
        }
      } else if (parts[1] == 'page' && parts.length == 4) {
        final id = int.tryParse(parts[2]);
        final number = int.tryParse(parts[3]);
        final bytes = id == null || number == null
            ? null
            : await pageSource?.call(id, number);
        if (bytes == null) {
          res.statusCode = HttpStatus.notFound;
        } else {
          res.headers.contentType = ContentType.binary;
          res.add(bytes);
        }
      } else {
        res.statusCode = HttpStatus.notFound;
      }
    } catch (_) {
      // Fehlende Datei in den App-Daten oder Abbruch beim Server
      try {
        res.statusCode = HttpStatus.notFound;
      } on StateError {
        // Kopfzeilen waren schon raus: die Verbindung endet einfach
      }
    } finally {
      await res.close().catchError((_) => res);
    }
  }
}

/// Datei eines Buches: lokal gespeichert oder vom Server geholt
typedef BookSource = Future<BookData?> Function(int id, int position);

/// Einzelne Comic-Seite: aus dem Zwischenspeicher oder vom Server
typedef PageSource = Future<List<int>?> Function(int id, int number);

class BookData {
  const BookData(this.data, this.length);
  final Stream<List<int>> data;
  final int? length;
}
