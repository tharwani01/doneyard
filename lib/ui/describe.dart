import 'package:flutter/widgets.dart';

import '../domain/amount.dart';
import '../domain/day.dart';
import '../domain/habit.dart';
import '../domain/history.dart';
import '../domain/schedule.dart';
import 'app_scope.dart';

// How schedules, days and results read in words. Every screen and the screen
// reader take their wording from here.

extension RuleText on HabitRule {
  /// "250 ml", "30 min" or just "8".
  String show(BuildContext context, Amount amount) {
    final number = Formats.of(context).amounts.format(amount);
    if (kind == HabitKind.time) return context.l10n.minutesShort(number);
    if (unit.isEmpty) return number;
    return context.l10n.amountWithUnit(number, unit);
  }

  /// "Mon, Wed, Fri" or "Every day: 8 glasses".
  String describe(BuildContext context) {
    final l10n = context.l10n;
    final amount = show(context, goal);
    switch (kind) {
      case HabitKind.quit:
        return l10n.slipsOnly;
      case HabitKind.track:
        return l10n.noGoal;
      case HabitKind.limit:
        return l10n.atMostADay(amount);
      case HabitKind.yesNo || HabitKind.amount || HabitKind.time:
    }
    if (period == GoalPeriod.week) return l10n.goalAWeek(amount);
    if (period == GoalPeriod.month) return l10n.goalAMonth(amount);
    final when = schedule.describe(context);
    if (!kind.hasAmount) return when;
    return schedule is EveryDay
        ? l10n.goalEveryDay(amount)
        : l10n.goalWhen(when, amount);
  }
}

extension ScheduleText on Schedule {
  String describe(BuildContext context) {
    final l10n = context.l10n;
    final formats = Formats.of(context);
    return switch (this) {
      EveryDay() => l10n.everyDay,
      ChosenDays(:final days) =>
        days.length == 7
            ? l10n.everyDay
            : [
                for (final day in formats.weekFrom(
                  context.app.settings.weekStart,
                ))
                  if (days.contains(day)) formats.weekdayName(day),
              ].join(', '),
      TimesAPeriod(:final times, per: GoalPeriod.month) => l10n.timesAMonth(
        times,
      ),
      TimesAPeriod(:final times) => l10n.timesAWeek(times),
      EveryFewDays(:final every, fromLastDone: true) => l10n.everyDaysFromLast(
        every,
      ),
      EveryFewDays(:final every) => l10n.everyDays(every),
      DayOfMonth(:final day) => l10n.dayOfMonth(day),
    };
  }
}

String skipReasonText(BuildContext context, SkipReason reason) =>
    switch (reason) {
      SkipReason.sick => context.l10n.reasonSick,
      SkipReason.travel => context.l10n.reasonTravel,
      SkipReason.rest => context.l10n.reasonRest,
      SkipReason.other => context.l10n.reasonOther,
    };

/// How a day reads aloud, such as "done, 8 of 8 glasses".
String describeDay(
  BuildContext context,
  HabitHistory history,
  Day day, {
  required Day today,
}) {
  final l10n = context.l10n;
  final log = history.on(day);
  final rule = history.habit.ruleOn(day);
  final amount = rule.show(context, log.total);
  String progress(String Function(String done, String goal) text) => text(
    Formats.of(context).amounts.format(log.total),
    rule.show(context, rule.goal),
  );

  return switch (history.stateOn(day, today: today)) {
    DayState.done => switch (rule.kind) {
      HabitKind.quit => l10n.stateNoSlip,
      HabitKind.limit => l10n.stateWithin(progress(l10n.limitProgress)),
      _ when rule.kind.hasAmount => progress(l10n.stateDoneAmount),
      _ => l10n.stateDone,
    },
    DayState.partlyDone => progress(l10n.statePartly),
    DayState.over =>
      rule.kind == HabitKind.quit
          ? l10n.stateSlip
          : l10n.stateOver(progress(l10n.limitProgress)),
    DayState.logged =>
      rule.kind == HabitKind.track
          ? l10n.stateLogged(rule.show(context, log.last))
          : rule.kind.hasAmount
          ? l10n.stateLogged(amount)
          : l10n.stateDone,
    DayState.skipped => l10n.stateSkipped(
      skipReasonText(context, log.skip!).toLowerCase(),
    ),
    DayState.extra => l10n.stateExtra,
    DayState.rest =>
      rule.kind.isGoal && rule.judgedBy == GoalPeriod.day
          ? l10n.stateRest
          : l10n.stateNothing,
    DayState.paused => l10n.statePaused,
    DayState.notLogged => l10n.stateNotLogged,
    DayState.missed => l10n.stateMissed,
    DayState.notStarted => l10n.stateNotStarted,
    DayState.future => l10n.stateFuture,
    DayState.open => l10n.stateNotDone,
  };
}

/// "1 of 2 this week" or "2 of 2, done this week".
String describePeriod(
  BuildContext context,
  PeriodResult period, {
  required Day today,
}) {
  final l10n = context.l10n;
  final (done, goal) = periodNumbers(context, period);
  final weekly = period.rule.judgedBy == GoalPeriod.week;
  if (period.last < today) {
    return weekly ? l10n.thatWeek(done, goal) : l10n.thatMonth(done, goal);
  }
  if (period.met) {
    return weekly
        ? l10n.thisWeekDone(done, goal)
        : l10n.thisMonthDone(done, goal);
  }
  return weekly ? l10n.thisWeek(done, goal) : l10n.thisMonth(done, goal);
}

/// What was done and what was asked, as "60" and "150 min".
(String, String) periodNumbers(BuildContext context, PeriodResult period) {
  final amounts = Formats.of(context).amounts;
  return (
    amounts.format(period.done),
    period.rule.countsDays
        ? amounts.format(period.goal)
        : period.rule.show(context, period.goal),
  );
}

/// The quiet line under a habit's name on the list for [day].
String describeRow(
  BuildContext context,
  HabitHistory history,
  Day day, {
  required Day today,
}) {
  final l10n = context.l10n;
  final formats = Formats.of(context);
  final habit = history.habit;
  final rule = habit.ruleOn(day);
  final log = history.on(day);
  final state = history.stateOn(day, today: today);

  if (state == DayState.skipped) {
    final text = describeDay(context, history, day, today: today);
    return text.replaceRange(0, 1, text[0].toUpperCase());
  }
  if (state == DayState.paused) {
    return l10n.pausedUntil(formats.nearDay(habit.pauseOn(day)!.until));
  }
  switch (rule.kind) {
    case HabitKind.quit:
      final slips = history.slips(today: day);
      if (slips.last == null) return l10n.noSlips;
      return slips.days == 0 ? l10n.slipToday : l10n.sinceSlip(slips.days);
    case HabitKind.track:
      final last = history.values().where((v) => v.day <= day).lastOrNull;
      return last == null
          ? l10n.nothingLogged
          : l10n.lastValue(
              rule.show(context, last.value),
              formats.nearDay(last.day),
            );
    case HabitKind.limit:
      final limit = rule.show(context, rule.goal);
      return log.logs == 0
          ? l10n.limitBlank(limit)
          : l10n.limitProgress(formats.amounts.format(log.total), limit);
    case HabitKind.yesNo || HabitKind.amount || HabitKind.time:
  }
  final period = history.periodOn(day);
  final periodText = period == null
      ? null
      : describePeriod(context, period, today: today);
  if (periodText != null && (!rule.countsDays || !rule.kind.hasAmount)) {
    return periodText;
  }
  if (rule.kind.hasAmount &&
      (log.logs > 0 || history.isListed(day, today: today))) {
    final progress = l10n.progressOf(
      formats.amounts.format(log.total),
      rule.show(context, rule.goal),
    );
    return periodText == null
        ? progress
        : l10n.dayAndPeriod(progress, periodText);
  }
  if (day == today && !history.isListed(day, today: today)) {
    final next = history.nextDue(today: today);
    if (next != null) return l10n.nextDue(formats.nearDay(next));
  }
  return rule.schedule.describe(context);
}
