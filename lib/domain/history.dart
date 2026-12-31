import 'amount.dart';
import 'day.dart';
import 'habit.dart';
import 'schedule.dart';

enum DayState {
  /// Before the habit's first day.
  notStarted,

  /// Today, with nothing logged yet. Today is never shown as missed.
  open,
  partlyDone,
  done,
  missed,
  future,

  /// Not due, and nothing logged.
  rest,

  /// Done on a day it was not due. It is kept, and the count does not change.
  extra,
  skipped,
  paused,

  /// Over the limit, or a slip on a quit habit.
  over,

  /// A past day on a limit habit with nothing logged. Never a success.
  notLogged,

  /// A number that is not judged by itself: a tracked value, or part of a
  /// week's or month's total.
  logged,
}

/// What a count counts.
enum CountUnit { days, weeks, months, times }

/// "24 of the last 30 days": the plain count shown on a habit's page.
class PlainCount {
  const PlainCount({
    required this.done,
    required this.of,
    this.unit = CountUnit.days,
    this.notLogged = 0,
    this.full = false,
  });

  final int done;
  final int of;
  final CountUnit unit;

  /// The blank days on a limit habit. They are part of [of].
  final int notLogged;

  /// Whether the whole window counts: 30 days, or 12 of anything else.
  final bool full;
}

/// One week or month of a habit that is judged by the week or month.
class PeriodResult {
  const PeriodResult({
    required this.first,
    required this.last,
    required this.rule,
    required this.done,
    required this.excused,
    required this.cutShort,
  });

  final Day first;
  final Day last;
  final HabitRule rule;
  final Amount done;

  /// It started late, or held a skipped or paused day. Then it counts if the
  /// goal was met, and is left out if it was not.
  final bool excused;

  /// The schedule changed before it ended, so it is never judged.
  final bool cutShort;

  Amount get goal => rule.periodGoal;
  bool get met => done >= goal;
}

/// The days since the last slip on a quit habit, and the stretches before it.
class SlipSummary {
  const SlipSummary({
    required this.last,
    required this.days,
    required this.before,
    required this.longest,
  });

  /// Null when none was ever logged. [days] then counts from the first day.
  final Day? last;
  final int days;

  /// The stretch that the last slip ended.
  final int? before;
  final int longest;
}

/// Consecutive rules that are counted the same way.
///
/// Moving from 3 times a week to every day starts a new count, because weeks
/// and days cannot share one. The old count stays as it was.
class _Stage {
  const _Stage(this.unit, this.kind, this.first, this.last);

  final CountUnit unit;

  /// All goal kinds count alike, so they share a stage.
  final HabitKind kind;
  final Day first;

  /// Null for the present stage.
  final Day? last;
}

/// One habit with what was logged, and every counting rule.
///
/// The rules are explained in docs/counting.md.
class HabitHistory {
  HabitHistory(this.habit, this.days);

  static const _window = 30;
  static const _periods = 12;

  final Habit habit;

  /// Only days with something in them. A list of habits holds just the days
  /// its answers depend on; a habit's own page holds all of them.
  final Map<Day, DayTotal> days;

  DayTotal on(Day day) => days[day] ?? DayTotal.nothing;

  // One day

  /// Whether what was logged on [day] reaches that day's own goal.
  bool _reached(Day day) {
    final log = on(day);
    final rule = habit.ruleOn(day);
    return log.logs > 0 &&
        switch (rule.kind) {
          HabitKind.yesNo => true,
          HabitKind.amount || HabitKind.time => log.total >= rule.goal,
          HabitKind.limit => rule.goal >= log.total,
          HabitKind.quit => log.total == Amount.zero,
          HabitKind.track => false,
        };
  }

  DayState stateOn(Day day, {required Day today}) {
    if (day > today) return DayState.future;
    final rule = habit.ruleOn(day);
    final log = on(day);
    final logged = log.logs > 0;
    if (log.skip != null) return DayState.skipped;

    switch (rule.kind) {
      case HabitKind.track when logged:
        return DayState.logged;
      case HabitKind.quit || HabitKind.limit when logged:
        return _reached(day) ? DayState.done : DayState.over;
      case HabitKind.yesNo || HabitKind.amount || HabitKind.time when logged:
        if (rule.period != GoalPeriod.day) return DayState.logged;
        if (_reached(day)) {
          return _isDue(day, rule) || habit.pauseOn(day) != null
              ? DayState.done
              : DayState.extra;
        }
        if (habit.pauseOn(day) == null) return DayState.partlyDone;
      case _:
    }

    if (day < habit.firstDay) return DayState.notStarted;
    if (habit.pauseOn(day) != null) return DayState.paused;
    if (rule.kind == HabitKind.quit || rule.kind == HabitKind.track) {
      return DayState.rest;
    }
    if (rule.judgedBy != GoalPeriod.day || !_isDue(day, rule)) {
      return DayState.rest;
    }
    if (day == today) return DayState.open;
    return rule.kind == HabitKind.limit ? DayState.notLogged : DayState.missed;
  }

  /// Whether the schedule asks for [day]. Weekly and monthly goals ask for no
  /// day in particular, so any day is fine.
  bool _isDue(Day day, HabitRule rule) => switch (rule.schedule) {
    EveryDay() || TimesAPeriod() => true,
    ChosenDays(:final days) => days.contains(day.weekday),
    final DayOfMonth schedule => schedule.isOn(day),
    final EveryFewDays schedule =>
      schedule.fromLastDone
          ? _isDueSinceLast(day, rule, schedule)
          : (day >= schedule.start || day < rule.from) &&
                (day.number - schedule.start.number) % schedule.every == 0,
  };

  /// Counting from the last time done, any day it is done is a due day. Until
  /// then it stays due, and one miss is counted each time the wait repeats.
  bool _isDueSinceLast(Day day, HabitRule rule, EveryFewDays schedule) {
    if (_reached(day)) return true;
    final next = _nextAfterLast(day, rule, schedule);
    return next != null &&
        day >= next &&
        (day.number - next.number) % schedule.every == 0;
  }

  /// When it first fell due after the last time it was done before [day].
  Day? _nextAfterLast(Day day, HabitRule rule, EveryFewDays schedule) {
    final last = _lastReachedBefore(day);
    // Days filled in from before the habit was added have no start to wait for.
    if (day < schedule.start && day < rule.from) {
      return last == null ? null : last + schedule.every;
    }
    if (last == null) return schedule.start;
    final next = last + schedule.every;
    return next < schedule.start ? schedule.start : next;
  }

  late final List<Day> _reachedDays = [
    for (final day in days.keys)
      if (_reached(day)) day,
  ]..sort((a, b) => a.number - b.number);

  Day? _lastReachedBefore(Day day) {
    var low = 0;
    var high = _reachedDays.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_reachedDays[middle] < day) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low == 0 ? null : _reachedDays[low - 1];
  }

  /// Whether the habit belongs on the list for [day]: it is due, it is overdue
  /// today, or it has no fixed days. A new habit is also listed on the days
  /// before it began, so that yesterday can still be ticked.
  bool isListed(Day day, {required Day today}) {
    final rule = habit.ruleOn(day);
    return switch (stateOn(day, today: today)) {
      DayState.future || DayState.paused => false,
      DayState.rest =>
        !rule.kind.isGoal ||
            rule.judgedBy != GoalPeriod.day ||
            day == today && _isOverdue(day, rule),
      _ => true,
    };
  }

  bool _isOverdue(Day day, HabitRule rule) {
    final schedule = rule.schedule;
    if (schedule is! EveryFewDays || !schedule.fromLastDone) return false;
    final next = _nextAfterLast(day, rule, schedule);
    return next != null && day >= next;
  }

  /// Whether [day] is one to tick off: due by itself, and not skipped. Weekly
  /// goals, limits and tracked numbers are never "to do" on one day.
  bool isTask(Day day, {required Day today}) {
    final rule = habit.ruleOn(day);
    if (!rule.kind.isGoal || rule.judgedBy != GoalPeriod.day) return false;
    return switch (stateOn(day, today: today)) {
      DayState.open || DayState.missed || DayState.done => true,
      DayState.partlyDone => _isDue(day, rule) || _isOverdue(day, rule),
      DayState.rest => day == today && _isOverdue(day, rule),
      _ => false,
    };
  }

  /// The next day after [today] that the schedule asks for, or null when it
  /// has no fixed days.
  Day? nextDue({required Day today}) {
    final rule = habit.currentRule;
    if (!rule.kind.isGoal || rule.judgedBy != GoalPeriod.day) return null;
    var day = habit.pauseOn(today)?.until ?? today + 1;
    if (rule.schedule case final EveryFewDays schedule
        when schedule.fromLastDone) {
      final next = _nextAfterLast(day, rule, schedule)!;
      return next > day ? next : day;
    }
    // The longest wait is a start date a year ahead.
    for (var i = 0; i <= 2 * EveryFewDays.most; i++, day += 1) {
      if (_isDue(day, rule) && habit.pauseOn(day) == null) return day;
    }
    return null;
  }

  // Weeks and months

  late final List<_Stage> _stages = _findStages();

  List<_Stage> _findStages() {
    CountUnit unitOf(HabitRule rule) =>
        switch ((rule.judgedBy, rule.schedule)) {
          (GoalPeriod.week, _) => CountUnit.weeks,
          (GoalPeriod.month, _) => CountUnit.months,
          // Too rare for a 30-day window to say anything.
          (_, DayOfMonth()) => CountUnit.times,
          (_, EveryFewDays(:final every)) when every > 7 => CountUnit.times,
          _ => CountUnit.days,
        };
    HabitKind kindOf(HabitRule rule) =>
        rule.kind.isGoal ? HabitKind.yesNo : rule.kind;

    final starts = <HabitRule>[];
    for (final rule in habit.rules) {
      if (starts.isEmpty ||
          unitOf(rule) != unitOf(starts.last) ||
          kindOf(rule) != kindOf(starts.last)) {
        starts.add(rule);
      }
    }
    return [
      for (final (i, rule) in starts.indexed)
        _Stage(
          unitOf(rule),
          kindOf(rule),
          i == 0 ? habit.firstDay : rule.from,
          i + 1 < starts.length ? starts[i + 1].from - 1 : null,
        ),
    ];
  }

  _Stage _stageOn(Day day) =>
      _stages.lastWhere((s) => s.first <= day, orElse: () => _stages.first);

  /// The week or month that [day] is in, or null if days are judged one by
  /// one there.
  PeriodResult? periodOn(Day day) {
    final stage = _stageOn(day);
    if (stage.unit != CountUnit.weeks && stage.unit != CountUnit.months) {
      return null;
    }
    final (:first, :last) = _spansOf(stage, until: day).last;
    return _periodResult(stage, first, last);
  }

  /// Every week or month of [stage], up to the one [until] is in.
  List<({Day first, Day last})> _spansOf(_Stage stage, {required Day until}) {
    final weekly = stage.unit == CountUnit.weeks;
    final result = <({Day first, Day last})>[];
    var first = weekly
        ? stage.first.weekStart(habit.ruleOn(stage.first).weekStart)
        : stage.first.monthStart;
    // A day before the habit began is in a week of its own.
    if (until < first) {
      first = weekly
          ? until.weekStart(habit.ruleOn(until).weekStart)
          : until.monthStart;
    }
    do {
      final last = weekly ? _weekEnd(stage, first) : first.monthEnd;
      result.add((first: first, last: last));
      first = last + 1;
    } while (first <= until);
    return result;
  }

  /// Normally six days on. When weeks begin to start on another day, the week
  /// of the change runs on until the first new week, so it is never cut short.
  Day _weekEnd(_Stage stage, Day first) {
    var last = first + 6;
    Day align(HabitRule rule) => last + (rule.weekStart - 1 - last.weekday) % 7;
    last = align(habit.ruleOn(first < stage.first ? stage.first : first));
    for (final rule in habit.rules) {
      if (rule.from > first &&
          rule.from <= last &&
          rule.judgedBy == GoalPeriod.week) {
        last = align(rule);
      }
    }
    return last;
  }

  PeriodResult _periodResult(_Stage stage, Day first, Day last) {
    final stageEnd = stage.last;
    final cutShort = stageEnd != null && stageEnd < last;
    // A new number applies to the week it is changed in.
    final rule = habit.ruleOn(cutShort ? stageEnd : last);
    var sum = 0;
    var excused = first < stage.first;
    for (var day = first; day <= last; day += 1) {
      final log = days[day];
      if (log?.skip != null || habit.pauseOn(day) != null) excused = true;
      if (log == null || log.logs == 0) continue;
      final then = habit.ruleOn(day);
      if (!then.kind.isGoal) continue;
      if (rule.countsDays) {
        if (then.period != GoalPeriod.day || _reached(day)) {
          sum += Amount.one.thousandths;
        }
      } else if (then.kind == rule.kind && then.unit == rule.unit) {
        sum += log.total.thousandths;
      }
    }
    return PeriodResult(
      first: first,
      last: last,
      rule: rule,
      done: Amount(sum),
      excused: excused,
      cutShort: cutShort,
    );
  }

  // Counts

  /// The count for the present schedule.
  PlainCount count({required Day today}) => _countOf(_stages.last, today);

  /// The last result before the schedule changed to one that is counted in
  /// another way, and the day it changed.
  ({Day changed, PlainCount count})? countBefore({required Day today}) {
    if (_stages.length < 2) return null;
    final stage = _stages[_stages.length - 2];
    if (stage.kind == HabitKind.quit || stage.kind == HabitKind.track) {
      return null;
    }
    final count = _countOf(stage, today);
    if (count.of == 0) return null;
    return (changed: _stages.last.first, count: count);
  }

  PlainCount _countOf(_Stage stage, Day today) => switch (stage.unit) {
    CountUnit.days => _countDays(stage, today),
    CountUnit.times => _countTimes(stage, today),
    CountUnit.weeks || CountUnit.months => _countPeriods(stage, today),
  };

  /// The last day that can be judged. Today joins once it is done, or when
  /// nothing is asked of it. It becomes a miss only after it ends.
  Day _lastJudged(_Stage stage, Day today) {
    final end = stage.last;
    if (end != null && end < today) return end;
    return switch (stateOn(today, today: today)) {
      DayState.open || DayState.partlyDone => today - 1,
      // A limit can still be passed before the day ends.
      DayState.done when stage.kind == HabitKind.limit => today - 1,
      DayState.rest when _isOverdue(today, habit.ruleOn(today)) => today - 1,
      _ => today,
    };
  }

  /// Whether [day] is in the count, and whether it was done. Null leaves it
  /// out: rest days, extras, skips and pauses change neither number.
  ({bool done, bool blank})? _verdict(Day day, Day today) =>
      switch (stateOn(day, today: today)) {
        DayState.done => (done: true, blank: false),
        DayState.notLogged => (done: false, blank: true),
        DayState.missed || DayState.over => (done: false, blank: false),
        DayState.partlyDone when _isDue(day, habit.ruleOn(day)) => (
          done: false,
          blank: false,
        ),
        _ => null,
      };

  PlainCount _countDays(_Stage stage, Day today) {
    final last = _lastJudged(stage, today);
    var done = 0;
    var of = 0;
    var blank = 0;
    for (var day = last; day > last - _window && day >= stage.first; day -= 1) {
      final verdict = _verdict(day, today);
      if (verdict == null) continue;
      of++;
      if (verdict.done) done++;
      if (verdict.blank) blank++;
    }
    return PlainCount(
      done: done,
      of: of,
      notLogged: blank,
      full: of == _window,
    );
  }

  PlainCount _countTimes(_Stage stage, Day today) {
    var done = 0;
    var of = 0;
    for (
      var day = _lastJudged(stage, today);
      of < _periods && day >= stage.first;
      day -= 1
    ) {
      final verdict = _verdict(day, today);
      if (verdict == null) continue;
      of++;
      if (verdict.done) done++;
    }
    return PlainCount(
      done: done,
      of: of,
      unit: CountUnit.times,
      full: of == _periods,
    );
  }

  PlainCount _countPeriods(_Stage stage, Day today) {
    final end = stage.last ?? today;
    final judged = [
      for (final (:first, :last) in _spansOf(stage, until: end))
        // The present week joins once its goal is met.
        if (_periodResult(stage, first, last) case final p
            when !p.cutShort && (p.met || p.last < today && !p.excused))
          p,
    ];
    final recent = judged.skip(
      judged.length > _periods ? judged.length - _periods : 0,
    );
    return PlainCount(
      done: recent.where((p) => p.met).length,
      of: recent.length,
      unit: stage.unit,
      full: recent.length == _periods,
    );
  }

  // Quit and just track

  SlipSummary slips({required Day today}) {
    final start = _stages.last.first;
    final slips = [
      for (final MapEntry(:key, :value) in days.entries)
        if (value.total > Amount.zero && key >= start && key <= today) key,
    ]..sort((a, b) => a.number - b.number);
    var from = start;
    int? before;
    var longest = 0;
    for (final slip in slips) {
      before = slip.number - from.number;
      if (before > longest) longest = before;
      from = slip;
    }
    final now = today.number - from.number;
    return SlipSummary(
      last: slips.lastOrNull,
      days: now,
      before: before,
      longest: now > longest ? now : longest,
    );
  }

  /// Each day's value on a "just track" habit, oldest first.
  List<({Day day, Amount value})> values() => [
    for (final MapEntry(:key, :value) in days.entries)
      if (value.logs > 0 && habit.ruleOn(key).kind == HabitKind.track)
        (day: key, value: value.last),
  ]..sort((a, b) => a.day.number - b.day.number);
}
