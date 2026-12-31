import 'dart:convert';

import 'day.dart';

/// The stretch of days a goal covers. Stored by name, so never rename a value.
enum GoalPeriod { day, week, month }

/// Which days a habit is due. Kept in the database as [name] and [data].
sealed class Schedule {
  const Schedule();

  factory Schedule.decode(String name, String? data) {
    final values = data == null
        ? const <String, Object?>{}
        : (jsonDecode(data) as Map).cast<String, Object?>();
    int read(String key) => values[key]! as int;
    return switch (name) {
      EveryDay._name => const EveryDay(),
      ChosenDays._name => ChosenDays({
        for (final day in values['days']! as List) day as int,
      }),
      EveryFewDays._name => EveryFewDays(
        read('every'),
        start: Day(read('start')),
        fromLastDone: values['from_last'] == true,
      ),
      DayOfMonth._name => DayOfMonth(read('day')),
      TimesAPeriod._name => TimesAPeriod(
        read('times'),
        GoalPeriod.values.byName(values['per']! as String),
      ),
      _ => throw FormatException('Unknown schedule', name),
    };
  }

  /// Never change these names: they are in people's databases.
  String get name;
  Map<String, Object?> get _values => const {};

  String? get data => _values.isEmpty ? null : jsonEncode(_values);

  @override
  bool operator ==(Object other) =>
      other is Schedule && other.name == name && other.data == data;

  @override
  int get hashCode => Object.hash(name, data);
}

class EveryDay extends Schedule {
  const EveryDay();

  static const _name = 'daily';

  @override
  String get name => _name;
}

/// Chosen weekdays, where Monday is 1.
class ChosenDays extends Schedule {
  ChosenDays(Set<int> days)
    : assert(days.isNotEmpty),
      days = Set.unmodifiable([...days]..sort());

  static const _name = 'weekdays';

  final Set<int> days;

  @override
  String get name => _name;
  @override
  Map<String, Object?> get _values => {'days': days.toList()};
}

/// Every [every] days, counted from [start] or from the last time it was done.
class EveryFewDays extends Schedule {
  const EveryFewDays(
    this.every, {
    required this.start,
    this.fromLastDone = false,
  }) : assert(every > 0);

  static const _name = 'every';
  static const most = 365;

  final int every;
  final Day start;
  final bool fromLastDone;

  @override
  String get name => _name;
  @override
  Map<String, Object?> get _values => {
    'every': every,
    'start': start.number,
    if (fromLastDone) 'from_last': true,
  };
}

/// One date each month. Shorter months use their last day.
class DayOfMonth extends Schedule {
  const DayOfMonth(this.day) : assert(day >= 1 && day <= 31);

  static const _name = 'month_day';

  final int day;

  bool isOn(Day date) {
    final last = date.monthEnd.date.day;
    return date.date.day == (day > last ? last : day);
  }

  @override
  String get name => _name;
  @override
  Map<String, Object?> get _values => {'day': day};
}

/// A number of days in each week or month, whichever days they are.
class TimesAPeriod extends Schedule {
  const TimesAPeriod(this.times, this.per)
    : assert(times > 0),
      assert(per != GoalPeriod.day);

  static const _name = 'times';

  /// One less than every day, in a week and in the shortest month.
  static int mostIn(GoalPeriod per) => per == GoalPeriod.week ? 6 : 27;

  final int times;
  final GoalPeriod per;

  @override
  String get name => _name;
  @override
  Map<String, Object?> get _values => {'times': times, 'per': per.name};
}
