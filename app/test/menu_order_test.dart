import 'package:cartarium/pages/shell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Comics, Hörbücher und Hörspiele stehen von Haus aus unter „Bibliothek“',
    () {
      expect(orderedAreas(const []).take(5), [
        Area.home,
        Area.library,
        Area.comics,
        Area.audiobooks,
        Area.audiodramas,
      ]);
    },
  );

  test('Eine selbst gewählte Reihenfolge bleibt', () {
    expect(orderedAreas(const ['search', 'home']).take(3), [
      Area.search,
      Area.home,
      Area.library,
    ]);
  });
}
