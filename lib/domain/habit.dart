import 'amount.dart';
import 'day.dart';

/// How a habit is recorded. Stored by name, so never rename a value.
enum HabitKind {
  yesNo,
  amount,
  time;

  bool get hasAmount => this != yesNo;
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
  });

  final Day from;
  final HabitKind kind;
  final Amount goal;

  /// How much one tap of the plus button adds.
  final Amount step;
  final String unit;

  bool sameAs(HabitRule other) =>
      kind == other.kind &&
      goal == other.goal &&
      step == other.step &&
      unit == other.unit;
}

class Habit {
  Habit({
    required this.id,
    required this.name,
    required this.firstDay,
    required List<HabitRule> rules,
    this.archived = false,
  }) : assert(rules.isNotEmpty),
       rules = [...rules]..sort((a, b) => a.from.number - b.from.number);

  final String id;
  final String name;

  /// The day it was created, or its earliest log if that is older.
  final Day firstDay;

  /// Oldest first, never empty.
  final List<HabitRule> rules;
  final bool archived;

  HabitRule ruleOn(Day day) =>
      rules.lastWhere((r) => r.from <= day, orElse: () => rules.first);

  HabitRule get currentRule => rules.last;
}

/// Everything logged for one habit on one day, added up.
class DayTotal {
  const DayTotal({this.total = Amount.zero, this.logs = 0});

  static const nothing = DayTotal();

  final Amount total;
  final int logs;
}

enum DayState {
  /// Before the habit's first day.
  notStarted,

  /// Today, with nothing logged yet. Today is never shown as missed.
  open,
  partlyDone,
  done,
  missed,
  future,
}

DayState judge(Habit habit, Day day, DayTotal log, {required Day today}) {
  if (day > today) return DayState.future;
  final rule = habit.ruleOn(day);
  final done = rule.kind == HabitKind.yesNo
      ? log.logs > 0
      : log.logs > 0 && log.total >= rule.goal;
  if (done) return DayState.done;
  if (log.logs > 0) return DayState.partlyDone;
  if (day < habit.firstDay) return DayState.notStarted;
  return day == today ? DayState.open : DayState.missed;
}

/// "24 of the last 30 days": the plain count shown on a habit's page.
typedef PlainCount = ({int done, int of});

/// Counts the 30 days up to today, or fewer for a newer habit.
///
/// Today joins the count once it is done, and becomes a miss only after it
/// ends.
PlainCount countRecent(
  Habit habit,
  Map<Day, DayTotal> logs, {
  required Day today,
  int window = 30,
}) {
  DayState stateOf(Day day) =>
      judge(habit, day, logs[day] ?? DayTotal.nothing, today: today);

  final last = stateOf(today) == DayState.done ? today : today - 1;
  var done = 0;
  var of = 0;
  for (var day = last; day > last - window && day >= habit.firstDay; day -= 1) {
    of++;
    if (stateOf(day) == DayState.done) done++;
  }
  return (done: done, of: of);
}
