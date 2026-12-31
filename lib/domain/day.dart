/// A calendar day with no time and no time zone, stored as days since
/// 1 January 1970.
///
/// A tick belongs to a [Day], not to a moment. That is what keeps old ticks on
/// their day when the phone changes time zone or the day end setting changes.
extension type const Day(int number) {
  Day.of(int year, int month, int day)
    : number =
          DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;

  /// The day [now] counts for when days end [dayEndMinutes] after midnight.
  ///
  /// With a day end of 3 AM, 1 AM on Tuesday still counts for Monday.
  factory Day.at(DateTime now, {int dayEndMinutes = 0}) {
    final calendarDay = Day.of(now.year, now.month, now.day);
    final minutes = now.hour * 60 + now.minute;
    return minutes < dayEndMinutes ? calendarDay - 1 : calendarDay;
  }

  /// Midnight UTC on this day. Use it for formatting only.
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(
    number * Duration.millisecondsPerDay,
    isUtc: true,
  );

  /// Monday is 1 and Sunday is 7.
  int get weekday => (number + 3) % 7 + 1;

  Day get monthStart => Day.of(date.year, date.month, 1);
  Day get monthEnd => Day.of(date.year, date.month + 1, 1) - 1;

  /// The first day of the week this day is in, when weeks start on [first].
  Day weekStart(int first) => this - (weekday - first) % 7;

  Day operator +(int days) => Day(number + days);
  Day operator -(int days) => Day(number - days);
  bool operator <(Day other) => number < other.number;
  bool operator >(Day other) => number > other.number;
  bool operator <=(Day other) => number <= other.number;
  bool operator >=(Day other) => number >= other.number;
}

/// When the day that contains [now] ends, in local time.
DateTime nextDayStart(DateTime now, {int dayEndMinutes = 0}) {
  final next = Day.at(now, dayEndMinutes: dayEndMinutes) + 1;
  final d = next.date;
  return DateTime(
    d.year,
    d.month,
    d.day,
    dayEndMinutes ~/ 60,
    dayEndMinutes % 60,
  );
}
