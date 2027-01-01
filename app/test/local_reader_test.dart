import 'dart:io';

import 'package:cartarium/reader/local_reader_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Die Testumgebung blockiert echte Verbindungen; hier geht es um einen echten Server
  setUpAll(() => HttpOverrides.global = null);

  test('liefert Leserseite und Buch nur mit geheimem Pfad', () async {
    final reader = (await LocalReader.start())!
      ..source = (id, position) async =>
          id == 5 ? BookData(Stream.value([1, 2, 3]), 3) : null;
    final client = HttpClient();
    Future<(int, String?, List<int>)> get(String url) async {
      final res = await (await client.getUrl(Uri.parse(url))).close();
      final body = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      return (res.statusCode, res.headers.contentType?.mimeType, body);
    }

    final page = await get(reader.pageUrl);
    expect((page.$1, page.$2), (200, 'text/html'));
    final js = await get(
      reader.pageUrl.replaceFirst('index.html', 'reader.js'),
    );
    expect((js.$1, js.$2), (200, 'text/javascript'));
    final book = await get(reader.bookUrl(5, 0));
    expect((book.$1, book.$2), (200, 'application/octet-stream'));
    expect(book.$3, [1, 2, 3]);
    expect((await get(reader.bookUrl(6, 0))).$1, 404);

    // Ohne den zufälligen Pfadteil gibt es nichts
    final port = Uri.parse(reader.pageUrl).port;
    expect((await get('http://127.0.0.1:$port/x/reader/index.html')).$1, 404);
    expect(
      (await get(
        reader.pageUrl.replaceFirst('index.html', '..%2F..%2Fpubspec.yaml'),
      )).$1,
      404,
    );

    // Jede Datei des Lesers muss in der App stecken: ein Ordner, der in pubspec.yaml fehlt,
    // fällt sonst erst am Handy auf (etwa leere gescannte PDF-Seiten ohne den Ordner wasm)
    final files = Directory(
      'web/reader',
    ).listSync(recursive: true).whereType<File>().toList();
    expect(files.length, greaterThan(200));
    for (final file in files) {
      final path = file.path.replaceFirst('web/reader/', '');
      final got = await get(reader.pageUrl.replaceFirst('index.html', path));
      expect(got.$1, 200, reason: path);
      expect(got.$3.length, file.lengthSync(), reason: path);
    }
    final wasm = await get(
      reader.pageUrl.replaceFirst(
        'index.html',
        'foliate/vendor/pdfjs/wasm/jbig2.wasm',
      ),
    );
    expect(wasm.$2, 'application/wasm');

    // Für den Browsertest: Adresse ausgeben und eine Weile laufen lassen
    final keep = Platform.environment['KEEP_READER'];
    if (keep != null) {
      reader.source = (id, position) async {
        final f = File(keep);
        return BookData(f.openRead(), f.lengthSync());
      };
      File(
        '/tmp/local_reader_url',
      ).writeAsStringSync('${reader.pageUrl}\n${reader.bookUrl(1, 0)}');
      await Future<void>.delayed(const Duration(seconds: 60));
    }
    client.close();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
