import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../domain/amount.dart';
import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../../domain/history.dart';
import '../../domain/schedule.dart';
import '../app_scope.dart';
import '../describe.dart';
import '../theme.dart';
import '../widgets/live.dart';
import '../widgets/tick_space.dart';
import '../widgets/value_chart.dart';
import 'day_sheet.dart';
import 'edit_habit_screen.dart';
import 'pause_sheet.dart';

void openHabit(BuildContext context, String id) => unawaited(
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => HabitScreen(id: id))),
);

/// Asks first, then still offers undo.
Future<void> deleteHabit(BuildContext context, Habit habit) async {
  final l10n = context.l10n;
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.deleteQuestion(habit.name)),
      content: Text(l10n.deleteBody),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.keepIt),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.colours.error),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.delete),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  await save(context, () async {
    final repository = context.app.repository;
    await repository.deleteHabit(habit.id);
    if (!context.mounted) return;
    offerUndo(
      context,
      context.l10n.deletedHabit(habit.name),
      () => repository.restoreHabit(habit.id),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  });
}

/// One habit: its plain count, a calendar to fix any day, and its notes.
class HabitScreen extends StatelessWidget {
  const HabitScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final (:repository, settings: _, :today) = context.app;
    return Live(
      keys: [today],
      open: () => repository.watchHabit(id),
      builder: (context, item) =>
          item == null ? const Scaffold() : _page(context, item, today),
    );
  }

  Widget _page(BuildContext context, HabitHistory item, Day today) {
    final l10n = context.l10n;
    final habit = item.habit;
    final repository = context.app.repository;
    final pause = habit.pauseOn(today);
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditHabitScreen(habit: habit),
                ),
              ),
            ),
            child: Text(l10n.edit),
          ),
          const SizedBox(width: Look.gap),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Look.pageMargin,
            0,
            Look.pageMargin,
            Look.sectionGap * 2,
          ),
          children: [
            Semantics(
              header: true,
              child: Text(habit.name, style: context.text.sheetTitle),
            ),
            const SizedBox(height: Look.pageMargin),
            _Headline(history: item, today: today),
            const SizedBox(height: Look.gap),
            Text(
              habit.currentRule.describe(context),
              style: context.text.bodyLarge!.copyWith(
                color: context.colours.onSurfaceVariant,
              ),
            ),
            if (pause != null)
              Text(
                l10n.pausedUntil(Formats.of(context).longDay(pause.until)),
                style: context.text.bodyLarge!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: Look.pageMargin),
            OutlinedButton(
              onPressed: () => unawaited(showDaySheet(context, id, today)),
              child: Text(l10n.openToday),
            ),
            const SizedBox(height: Look.sectionGap),
            if (habit.currentRule.kind == HabitKind.track) ...[
              _Values(history: item, today: today),
              const SizedBox(height: Look.sectionGap),
            ],
            _Calendar(history: item),
            const SizedBox(height: Look.sectionGap),
            _LatestNotes(habit: habit),
            if (!habit.archived) ...[
              OutlinedButton(
                onPressed: () => unawaited(
                  pause == null
                      ? showPauseSheet(context, habit: habit)
                      : save(context, () => repository.endPause(id)),
                ),
                child: Text(pause == null ? l10n.pause : l10n.startAgain),
              ),
              const SizedBox(height: Look.gap),
            ],
            OutlinedButton(
              onPressed: () => unawaited(
                save(context, () async {
                  await repository.setArchived(id, !habit.archived);
                  if (habit.archived || !context.mounted) return;
                  offerUndo(
                    context,
                    l10n.archivedHabit(habit.name),
                    () => repository.setArchived(id, false),
                  );
                  Navigator.of(context).popUntil((route) => route.isFirst);
                }),
              ),
              child: Text(habit.archived ? l10n.bringBack : l10n.archive),
            ),
            const SizedBox(height: Look.gap),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: context.colours.errorContainer,
                foregroundColor: context.colours.onErrorContainer,
              ),
              onPressed: () => unawaited(deleteHabit(context, habit)),
              child: Text(l10n.delete),
            ),
          ],
        ),
      ),
    );
  }
}

/// The number a habit's page leads with, and the quiet lines that go with it.
class _Headline extends StatelessWidget {
  const _Headline({required this.history, required this.today});

  final HabitHistory history;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final (:number, :text, :notes) = switch (history.habit.currentRule.kind) {
      HabitKind.quit => _slips(context),
      HabitKind.track => _latest(context),
      _ => _count(context),
    };
    return MergeSemantics(
      child: Row(
        children: [
          TickMark(
            size: 132,
            done: true,
            child: Padding(
              padding: const EdgeInsets.all(26),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  number,
                  style: context.text.bloomNumber.copyWith(
                    color: context.marks.onDone,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Look.pageMargin),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: context.text.titleLarge),
                for (final note in notes)
                  Text(
                    note,
                    style: context.text.small.copyWith(
                      color: context.colours.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ({String number, String text, List<String> notes}) _count(
    BuildContext context,
  ) {
    final l10n = context.l10n;
    final count = history.count(today: today);
    final period = history.periodOn(today);
    final before = history.countBefore(today: today);
    final notes = [
      if (period != null && count.of > 0)
        describePeriod(context, period, today: today),
      if (count.notLogged > 0) l10n.notLoggedCount(count.notLogged),
      if (before != null)
        l10n.countBefore(
          Formats.of(context).dayAndMonth(before.changed),
          before.count.done,
          _outOf(context, before.count),
        ),
    ];
    if (count.of > 0) {
      return (
        number: l10n.countBig(count.done),
        text: _outOf(context, count),
        notes: notes,
      );
    }
    if (period == null) {
      return (number: l10n.newCount, text: l10n.newCountSub, notes: notes);
    }
    final (done, goal) = periodNumbers(context, period);
    return (
      number: done,
      text: period.rule.judgedBy == GoalPeriod.week
          ? l10n.ofGoalWeek(goal)
          : l10n.ofGoalMonth(goal),
      notes: notes,
    );
  }

  String _outOf(BuildContext context, PlainCount count) {
    final l10n = context.l10n;
    return switch (count.unit) {
      CountUnit.days =>
        count.full ? l10n.countOfLast30 : l10n.countOfDays(count.of),
      CountUnit.weeks =>
        count.full ? l10n.ofLast12Weeks : l10n.countOfWeeks(count.of),
      CountUnit.months =>
        count.full ? l10n.ofLast12Months : l10n.countOfMonths(count.of),
      CountUnit.times =>
        count.full ? l10n.ofLast12Times : l10n.countOfTimes(count.of),
    };
  }

  ({String number, String text, List<String> notes}) _slips(
    BuildContext context,
  ) {
    final l10n = context.l10n;
    final slips = history.slips(today: today);
    final before = slips.before;
    return (
      number: l10n.countBig(slips.days),
      text: slips.last == null
          ? l10n.daysNoSlip(slips.days)
          : l10n.daysSinceSlip(slips.days),
      notes: [
        if (before != null) l10n.beforeSlip(before),
        if (before != null && slips.longest != before)
          l10n.longestStretch(slips.longest),
      ],
    );
  }

  ({String number, String text, List<String> notes}) _latest(
    BuildContext context,
  ) {
    final l10n = context.l10n;
    final formats = Formats.of(context);
    final last = history.values().lastOrNull;
    if (last == null) {
      return (number: l10n.newCount, text: l10n.trackEmpty, notes: const []);
    }
    final unit = history.habit.ruleOn(last.day).unit;
    final day = formats.nearDay(last.day);
    return (
      number: formats.amounts.format(last.value),
      text: unit.isEmpty ? day : l10n.unitOnDay(unit, day),
      notes: const [],
    );
  }
}

/// The chart of a "just track" habit. Changing the unit starts a new chart.
class _Values extends StatelessWidget {
  const _Values({required this.history, required this.today});

  static const _days = 90;

  final HabitHistory history;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final habit = history.habit;
    final rule = habit.currentRule;
    final values = [
      for (final v in history.values())
        if (v.day > today - _days && habit.ruleOn(v.day).unit == rule.unit) v,
    ];
    if (values.isEmpty) return const SizedBox.shrink();
    final sorted = [for (final v in values) v.value.thousandths]..sort();
    final range = l10n.chartRange(
      rule.show(context, Amount(sorted.first)),
      rule.show(context, Amount(sorted.last)),
    );
    final muted = context.text.small.copyWith(
      color: context.colours.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.last90Days, style: context.text.sectionTitle),
        ValueChart(
          values: values,
          first: today - _days + 1,
          last: today,
          label: l10n.last90Days,
        ),
        Text(range, style: muted),
      ],
    );
  }
}

/// A month at a time. Any day up to today opens its details.
class _Calendar extends StatefulWidget {
  const _Calendar({required this.history});

  final HabitHistory history;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  /// Months before the current one.
  int _back = 0;

  static final _earliest = DateTime(1970);

  Future<void> _pickDate(Day today) async {
    final last = DateTime(today.date.year, today.date.month, today.date.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: _earliest,
      lastDate: last,
      initialDate: last,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked == null || !mounted) return;
    setState(
      () => _back = (last.year - picked.year) * 12 + last.month - picked.month,
    );
    await showDaySheet(
      context,
      widget.history.habit.id,
      Day.of(picked.year, picked.month, picked.day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (repository: _, :settings, :today) = context.app;
    final l10n = context.l10n;
    final formats = Formats.of(context);
    final now = today.date;
    final first = Day.of(now.year, now.month - _back, 1);
    final last = Day.of(now.year, now.month - _back + 1, 1) - 1;
    final blanks = first.number - first.weekStart(settings.weekStart).number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Tooltip(
                  message: l10n.pickMonth,
                  child: TextButton.icon(
                    onPressed: () => _pickDate(today),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_drop_down_rounded),
                    label: Text(formats.month(first)),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.earlierMonth,
              onPressed: first.date.year <= _earliest.year
                  ? null
                  : () => setState(() => _back++),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: l10n.laterMonth,
              onPressed: _back == 0 ? null : () => setState(() => _back--),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    formats.weekday(first - blanks + i),
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: context.text.small.copyWith(
                      color: context.colours.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        _grid(widget.history, first, last, blanks, today),
        const SizedBox(height: Look.gap),
        _Key(rule: widget.history.habit.currentRule),
        const SizedBox(height: Look.gap),
        Text(
          l10n.tapToFix,
          style: context.text.small.copyWith(
            color: context.colours.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _grid(HabitHistory item, Day first, Day last, int blanks, Day today) {
    final days = last.number - first.number + 1;
    return Column(
      children: [
        for (var start = -blanks; start < days; start += 7) ...[
          Row(
            children: [
              for (var i = start; i < start + 7; i++)
                Expanded(
                  child: i < 0 || i >= days
                      ? const SizedBox.shrink()
                      : _cell(item, first + i, today),
                ),
            ],
          ),
          ?_weekResult(item, first + (start < 0 ? 0 : start), today),
        ],
      ],
    );
  }

  /// "1 of 2" under a week, for habits that are judged by the week.
  Widget? _weekResult(HabitHistory item, Day day, Day today) {
    if (day > today) return null;
    final period = item.periodOn(day);
    if (period == null ||
        period.rule.judgedBy != GoalPeriod.week ||
        period.last < item.habit.firstDay) {
      return null;
    }
    final (done, goal) = periodNumbers(context, period);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.only(right: Look.gap, bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (period.met)
              Icon(
                Icons.check_rounded,
                size: 18,
                color: context.colours.primary,
              ),
            Flexible(
              child: Text(
                context.l10n.weekResult(done, goal),
                style: context.text.small.copyWith(
                  color: context.colours.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(HabitHistory item, Day day, Day today) {
    final habit = item.habit;
    final log = item.on(day);
    final state = item.stateOn(day, today: today);
    final rule = habit.ruleOn(day);
    final open = state == DayState.future
        ? null
        : () => unawaited(showDaySheet(context, habit.id, day));
    return Semantics(
      button: true,
      enabled: open != null,
      label: context.l10n.dayLabel(
        Formats.of(context).longDay(day),
        describeDay(context, item, day, today: today),
      ),
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Look.fieldCorner),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(1.5),
          child: DayCell(
            day: day,
            state: state,
            share: log.total.ratioOf(rule.goal),
            isToday: day == today,
          ),
        ),
      ),
    );
  }
}

/// What the shapes in the calendar mean, for this kind of habit.
class _Key extends StatelessWidget {
  const _Key({required this.rule});

  final HabitRule rule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final byDay = rule.judgedBy == GoalPeriod.day;
    final entries = switch (rule.kind) {
      HabitKind.track => {DayState.logged: l10n.keyLogged},
      HabitKind.quit => {
        DayState.over: l10n.keySlip,
        DayState.done: l10n.keyNoSlip,
      },
      HabitKind.limit => {
        DayState.done: l10n.keyWithin,
        DayState.over: l10n.keyOver,
        DayState.notLogged: l10n.keyNotLogged,
        DayState.skipped: l10n.keySkipped,
      },
      _ => {
        if (rule.period == GoalPeriod.day)
          DayState.done: l10n.keyDone
        else
          DayState.logged: l10n.keyLogged,
        if (rule.kind.hasAmount && rule.period == GoalPeriod.day)
          DayState.partlyDone: l10n.keyPartly,
        if (byDay) DayState.missed: l10n.keyMissed,
        if (byDay && rule.schedule is! EveryDay) DayState.extra: l10n.keyExtra,
        DayState.skipped: l10n.keySkipped,
      },
    };
    return Wrap(
      spacing: Look.pageMargin,
      runSpacing: 4,
      children: [
        for (final MapEntry(key: state, value: name) in entries.entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: DayCell(state: state)),
              const SizedBox(width: 6),
              Flexible(child: Text(name, style: context.text.small)),
            ],
          ),
      ],
    );
  }
}

class _LatestNotes extends StatelessWidget {
  const _LatestNotes({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) => Live(
    open: () => context.app.repository.watchNotes(habit.id),
    builder: (context, notes) => notes.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l10n.notes, style: context.text.sectionTitle),
              for (final note in notes.take(2))
                _NoteTile(habitId: habit.id, note: note, lines: 3),
              const SizedBox(height: Look.gap),
              OutlinedButton(
                onPressed: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NotesScreen(habit: habit),
                    ),
                  ),
                ),
                child: Text(context.l10n.allNotes),
              ),
              const SizedBox(height: Look.sectionGap),
            ],
          ),
  );
}

/// Every note of a habit on one page, newest first.
class NotesScreen extends StatelessWidget {
  const NotesScreen({required this.habit, super.key});

  final Habit habit;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.habitNotes(habit.name))),
    body: SafeArea(
      child: Live(
        open: () => context.app.repository.watchNotes(habit.id),
        builder: (context, notes) => notes.isEmpty
            ? Center(child: Text(context.l10n.noNotes))
            : ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: Look.pageMargin,
                ),
                itemCount: notes.length,
                itemBuilder: (context, i) =>
                    _NoteTile(habitId: habit.id, note: notes[i]),
              ),
      ),
    ),
  );
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.habitId, required this.note, this.lines});

  final String habitId;
  final DayNote note;
  final int? lines;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      note.text,
      maxLines: lines,
      overflow: lines == null ? null : TextOverflow.ellipsis,
    ),
    subtitle: Text(Formats.of(context).shortDay(note.day)),
    onTap: () => unawaited(showDaySheet(context, habitId, note.day)),
  );
}
