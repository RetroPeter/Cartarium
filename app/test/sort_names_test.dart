import 'package:cartarium/core/sort_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> sorted(List<String> names) => [...names]..sort(compareNames);

  // Dieselben Fälle wie in server/src/collate.rs: App und Server sortieren gleich
  test('Umlaute und Akzente stehen bei ihrem Grundbuchstaben', () {
    expect(
      sorted([
        'Zebra',
        'Ärger',
        'apfel',
        'Österreich',
        'Azur',
        'Übermut',
        'Ozean',
        'Ufer',
      ]),
      [
        'apfel',
        'Ärger',
        'Azur',
        'Österreich',
        'Ozean',
        'Übermut',
        'Ufer',
        'Zebra',
      ],
    );
    expect(
      sorted(['Zola', 'Émile', 'Eco', 'Çelik', 'Camus', 'Łem', 'Lessing']),
      ['Camus', 'Çelik', 'Eco', 'Émile', 'Łem', 'Lessing', 'Zola'],
    );
  });

  test('ß zählt als ss, Groß und Klein zählen nicht', () {
    expect(compareNames('Straße 1', 'strasse 2'), lessThan(0));
    expect(compareNames('STRASSE 3', 'Straße 2'), greaterThan(0));
    expect(compareNames('Masse', 'Maße'), lessThan(0));
    expect(sorted(['b', 'A', 'a', 'B']), ['A', 'a', 'B', 'b']);
  });

  test('zerlegte Akzente sortieren wie zusammengesetzte', () {
    expect(sorted(['Azur', 'A\u0308rger', 'Apfel']), [
      'Apfel',
      'A\u0308rger',
      'Azur',
    ]);
  });
}
