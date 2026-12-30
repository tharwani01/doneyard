import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/live.dart';
import '../widgets/tick_space.dart';
import 'day_sheet.dart';
import 'edit_habit_screen.dart';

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
      open: () => repository.watchHabit(id, first: today - 31, last: today),
      builder: (context, item) =>
          item == null ? const Scaffold() : _page(context, item, today),
    );
  }

  Widget _page(BuildContext context, HabitWithDays item, Day today) {
    final l10n = context.l10n;
    final habit = item.habit;
    final repository = context.app.repository;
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
            _Count(count: countRecent(habit, item.days, today: today)),
            const SizedBox(height: Look.gap),
            Text(
              habit.currentRule.kind.hasAmount
                  ? l10n.goalEveryDay(
                      habit.currentRule.show(context, habit.currentRule.goal),
                    )
                  : l10n.everyDay,
              style: context.text.bodyLarge!.copyWith(
                color: context.colours.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Look.pageMargin),
            OutlinedButton(
              onPressed: () => unawaited(showDaySheet(context, id, today)),
              child: Text(l10n.openToday),
            ),
            const SizedBox(height: Look.sectionGap),
            _Calendar(habitId: id),
            const SizedBox(height: Look.sectionGap),
            _LatestNotes(habit: habit),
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

class _Count extends StatelessWidget {
  const _Count({required this.count});

  final PlainCount count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:done, :of) = count;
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
                  of == 0 ? l10n.newCount : l10n.countBig(done),
                  style: context.text.bloomNumber.copyWith(
                    color: context.marks.onDone,
                    fontSize: of == 0 ? 40 : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Look.pageMargin),
          Expanded(
            child: Text(
              of == 0
                  ? l10n.newCountSub
                  : of == 30
                  ? l10n.countOfLast30
                  : l10n.countOfDays(of),
              style: context.text.titleLarge,
            ),
          ),
        ],
      ),
    );
  }
}

/// A month at a time. Any day up to today opens its details.
class _Calendar extends StatefulWidget {
  const _Calendar({required this.habitId});

  final String habitId;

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
      widget.habitId,
      Day.of(picked.year, picked.month, picked.day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (:repository, settings: _, :today) = context.app;
    final l10n = context.l10n;
    final formats = Formats.of(context);
    final now = today.date;
    final first = Day.of(now.year, now.month - _back, 1);
    final last = Day.of(now.year, now.month - _back + 1, 1) - 1;
    final blanks = (first.date.weekday - formats.firstWeekday + 7) % 7;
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
        Live(
          keys: [first, last],
          open: () =>
              repository.watchHabit(widget.habitId, first: first, last: last),
          builder: (context, item) => item == null
              ? const SizedBox.shrink()
              : _grid(item, first, last, blanks, today),
        ),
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

  Widget _grid(HabitWithDays item, Day first, Day last, int blanks, Day today) {
    final days = last.number - first.number + 1;
    return Column(
      children: [
        for (var start = -blanks; start < days; start += 7)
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
      ],
    );
  }

  Widget _cell(HabitWithDays item, Day day, Day today) {
    final habit = item.habit;
    final log = item.on(day);
    final state = judge(habit, day, log, today: today);
    final rule = habit.ruleOn(day);
    final open = state == DayState.future
        ? null
        : () => unawaited(showDaySheet(context, habit.id, day));
    return Semantics(
      button: true,
      enabled: open != null,
      label: context.l10n.dayLabel(
        Formats.of(context).longDay(day),
        describeDay(context, rule, state, log),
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
