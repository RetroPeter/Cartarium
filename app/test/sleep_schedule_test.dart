import 'package:cartarium/audio/sleep_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);

  test('Zeitfenster über Mitternacht', () {
    const s = SleepSchedule(); // 22 bis 6 Uhr
    expect(s.endsAt(at(23, 21, 59)), isNull);
    expect(s.endsAt(at(23, 22)), at(24, 6));
    expect(s.endsAt(at(24, 0, 30)), at(24, 6));
    expect(s.endsAt(at(24, 5, 59)), at(24, 6));
    expect(s.endsAt(at(24, 6)), isNull);
  });

  test('Zeitfenster am selben Tag und rund um die Uhr', () {
    const nap = SleepSchedule(from: 13 * 60, to: 15 * 60);
    expect(nap.endsAt(at(23, 14)), at(23, 15));
    expect(nap.endsAt(at(23, 15)), isNull);
    const always = SleepSchedule(from: 60, to: 60);
    expect(always.endsAt(at(23, 1)), at(24, 1));
    expect(always.endsAt(at(23, 0, 59)), at(23, 1));
  });

  test('unbrauchbare Einträge gelten als ausgeschaltet', () {
    const s = SleepSchedule(from: 1, to: 2, minutes: 45);
    expect(SleepSchedule.fromJson(s.toJson())?.toJson(), s.toJson());
    for (final bad in [
      null,
      'x',
      {'from': 1},
      {'from': -1, 'to': 2, 'minutes': 15},
      {'from': 1, 'to': 1440, 'minutes': 15},
      {'from': 1, 'to': 2, 'minutes': 0},
    ]) {
      expect(SleepSchedule.fromJson(bad), isNull, reason: '$bad');
    }
  });
}
