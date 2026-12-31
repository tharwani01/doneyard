import 'amount.dart';
import 'day.dart';
import 'schedule.dart';

/// How a habit is recorded. Stored by name, so never rename a value.
enum HabitKind {
  yesNo,
  amount,
  time,

  /// Stay at or under a number. A day counts only once something is logged.
  limit,

  /// Each log is a slip. What matters is the time since the last one.
  quit,

  /// A number with no goal, such as weight. Never done and never missed.
  track;

  /// Whether a log holds a number, and not only the fact that it happened.
  bool get hasAmount => this != yesNo && this != quit;

  /// Whether reaching a goal finishes the day, week or month.
  bool get isGoal => this == yesNo || this == amount || this == time;
}

/// What a habit asks for from [from] onwards.
///
/// Changing a goal adds a new rule. Older days are still judged by the rule
/// they had, so an edit never rewrites history.
class HabitRule {
  const HabitRule({
    required this.from,
    this.kind = HabitKind.yesNo,
    this.goal = Amount.one,
    this.step = Amount.one,
    this.unit = '',
    this.period = GoalPeriod.day,
    this.schedule = const EveryDay(),
    this.weekStart = DateTime.monday,
  });

  final Day from;
  final HabitKind kind;

  /// What to reach in one [period], or not to go over on a limit habit.
  final Amount goal;

  /// How much one tap of the plus button adds.
  final Amount step;
  final String unit;

  /// Longer than a day for totals, such as 150 minutes a week.
  final GoalPeriod period;
  final Schedule schedule;

  /// The first day of this habit's weeks. It is part of the rule, so changing
  /// the setting leaves finished weeks alone.
  final int weekStart;

  /// What gets judged: each day, or a whole week or month.
  GoalPeriod get judgedBy => switch (schedule) {
    TimesAPeriod(:final per) => per,
    _ => period,
  };

  /// "3 times a week" counts days. "150 minutes a week" adds up amounts.
  bool get countsDays => schedule is TimesAPeriod;

  /// What a whole week or month needs, in days or in the habit's unit.
  Amount get periodGoal => switch (schedule) {
    TimesAPeriod(:final times) => Amount.whole(times),
    _ => goal,
  };

  bool sameAs(HabitRule other) =>
      kind == other.kind &&
      goal == other.goal &&
      step == other.step &&
      unit == other.unit &&
      period == other.period &&
      schedule == other.schedule &&
      (judgedBy != GoalPeriod.week || weekStart == other.weekStart);

  HabitRule startingOn(Day day, {int? weekStart}) => HabitRule(
    from: day,
    kind: kind,
    goal: goal,
    step: step,
    unit: unit,
    period: period,
    schedule: schedule,
    weekStart: weekStart ?? this.weekStart,
  );
}

/// Days a habit is stopped: [from] is the first, and it is back on [until].
typedef Pause = ({Day from, Day until});

/// Why a day was skipped. Stored by name, so never rename a value.
enum SkipReason { sick, travel, rest, other }

class Habit {
  Habit({
    required this.id,
    required this.name,
    required this.firstDay,
    required List<HabitRule> rules,
    this.pauses = const [],
    this.archived = false,
  }) : assert(rules.isNotEmpty),
       rules = [...rules]..sort((a, b) => a.from.number - b.from.number);

  final String id;
  final String name;

  /// The day it was created, or its earliest log if that is older.
  final Day firstDay;

  /// Oldest first, never empty.
  final List<HabitRule> rules;
  final List<Pause> pauses;
  final bool archived;

  HabitRule ruleOn(Day day) =>
      rules.lastWhere((r) => r.from <= day, orElse: () => rules.first);

  HabitRule get currentRule => rules.last;

  /// The pause that covers [day], if there is one.
  Pause? pauseOn(Day day) =>
      pauses.where((p) => p.from <= day && day < p.until).firstOrNull;
}

/// Everything logged for one habit on one day, added up.
class DayTotal {
  const DayTotal({
    this.total = Amount.zero,
    this.logs = 0,
    this.last = Amount.zero,
    this.skip,
  });

  static const nothing = DayTotal();

  final Amount total;
  final int logs;

  /// The newest log, which is the day's value on a "just track" habit.
  final Amount last;
  final SkipReason? skip;
}
