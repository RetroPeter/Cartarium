import 'dart:io';

import 'package:cartarium/offline/book_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late BookCache cache;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('cache');
    cache = BookCache(Directory('${dir.path}/books'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Stream<List<int>> bytes(int n) => Stream.fromIterable([List.filled(n, 1)]);

  test('keeps a complete download and serves it next time', () async {
    final out = await cache
        .keep(1, 0, 'epub', 9, bytes(100), 100, limitBytes: 1000)
        .expand((c) => c)
        .length;
    expect(out, 100);
    final f = await cache.get(1, 0, 'epub', 9);
    expect(await f!.length(), 100);
  });

  test('a new version of the file is loaded again', () async {
    await cache
        .keep(1, 0, 'epub', 100, bytes(100), 100, limitBytes: 1000)
        .drain<void>();
    await cache.keepPage(1, 3, 100, [1], limitBytes: 1000);
    expect(await cache.get(1, 0, 'epub', 100), isNotNull);
    expect(await cache.get(1, 0, 'epub', 120), isNull);
    expect(await cache.page(1, 3, 120), isNull);
  });

  test('drops an incomplete download', () async {
    await cache
        .keep(2, 0, 'epub', 9, bytes(50), 100, limitBytes: 1000)
        .drain<void>();
    expect(await cache.get(2, 0, 'epub', 9), isNull);
    expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('evicts the least recently opened books over the limit', () async {
    for (final id in [1, 2, 3]) {
      await cache
          .keep(id, 0, 'epub', 9, bytes(400), 400, limitBytes: 2000)
          .drain<void>();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    // Buch 1 gerade geöffnet: Buch 2 ist das älteste
    await cache.get(1, 0, 'epub', 9);
    await cache.trim(1000);
    expect(await cache.get(2, 0, 'epub', 9), isNull);
    expect(await cache.get(1, 0, 'epub', 9), isNotNull);
    expect(await cache.get(3, 0, 'epub', 9), isNotNull);
  });

  test('larger than the whole cache: passed through, not kept', () async {
    await cache
        .keep(4, 0, 'epub', 9, bytes(500), 500, limitBytes: 100)
        .drain<void>();
    expect(await cache.get(4, 0, 'epub', 9), isNull);
  });

  test('comic pages are kept one by one and count towards the limit', () async {
    expect(await cache.page(7, 0, 9), isNull);
    await cache.keepPage(7, 0, 9, [1, 2, 3], limitBytes: 1000);
    expect(await cache.page(7, 0, 9), [1, 2, 3]);
    expect(await cache.sizeInBytes(), 3);
    await cache.trim(0);
    expect(await cache.page(7, 0, 9), isNull);
  });
}
