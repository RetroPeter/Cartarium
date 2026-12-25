import 'package:cartarium/pages/shell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Hörbücher und Hörspiele stehen von Haus aus unter „Bibliothek“', () {
    expect(orderedAreas(const []).take(4), [
      Area.home,
      Area.library,
      Area.audiobooks,
      Area.audiodramas,
    ]);
  });

  test('Eine selbst gewählte Reihenfolge bleibt', () {
    expect(orderedAreas(const ['search', 'home']).take(3), [
      Area.search,
      Area.home,
      Area.library,
    ]);
  });
}
