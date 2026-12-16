/// Im Browser liefert der Server den Leser selbst aus.
class LocalReader {
  static Future<LocalReader?> start() async => null;

  String get pageUrl => throw UnsupportedError('web');
  String bookUrl(int id, int position) => throw UnsupportedError('web');
  set source(BookSource? s) {}
}

/// Datei eines Buches: lokal gespeichert oder vom Server geholt
typedef BookSource = Future<BookData?> Function(int id, int position);

class BookData {
  const BookData(this.data, this.length);
  final Stream<List<int>> data;
  final int? length;
}
