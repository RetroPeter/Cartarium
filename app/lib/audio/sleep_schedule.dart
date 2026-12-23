/// Zeitfenster, in dem sich der Schlaftimer von selbst einschaltet
class SleepSchedule {
  const SleepSchedule({
    this.from = 22 * 60,
    this.to = 6 * 60,
    this.minutes = 30,
  });

  /// `null` = ausgeschaltet oder unbrauchbarer Eintrag
  static SleepSchedule? fromJson(Object? json) => switch (json) {
    {'from': final int from, 'to': final int to, 'minutes': final int minutes}
        when _isMinute(from) && _isMinute(to) && durations.contains(minutes) =>
      SleepSchedule(from: from, to: to, minutes: minutes),
    _ => null,
  };

  static bool _isMinute(int v) => v >= 0 && v < _day;
  static const _day = 24 * 60;

  /// Wählbare Laufzeiten des Schlaftimers in Minuten
  static const durations = [15, 30, 45, 60];

  /// Beginn und Ende in Minuten seit Mitternacht; das Ende darf am nächsten Tag liegen
  final int from;
  final int to;

  /// Laufzeit des Timers
  final int minutes;

  /// Ende des laufenden Zeitfensters, oder `null` außerhalb. Gleicher Beginn und
  /// gleiches Ende heißt: rund um die Uhr.
  DateTime? endsAt(DateTime now) {
    final since = (now.hour * 60 + now.minute - from) % _day;
    final length = from == to ? _day : (to - from) % _day;
    if (since >= length) return null;
    return DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + length - since,
    );
  }

  SleepSchedule copyWith({int? from, int? to, int? minutes}) => SleepSchedule(
    from: from ?? this.from,
    to: to ?? this.to,
    minutes: minutes ?? this.minutes,
  );

  Map<String, Object?> toJson() => {'from': from, 'to': to, 'minutes': minutes};
}
