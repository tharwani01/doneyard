import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/amount.dart';
import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../../domain/history.dart';
import '../app_scope.dart';
import '../describe.dart';
import '../theme.dart';
import '../widgets/live.dart';
import '../widgets/tick_space.dart';
import 'day_sheet.dart';
import 'habit_screen.dart';
import 'quick_add_sheet.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// An earlier day being looked at, or null to follow today.
  Day? _picked;

  /// Whether the habits that are not due are shown too.
  bool _showRest = false;

  @override
  Widget build(BuildContext context) {
    final today = context.app.today;
    final picked = _picked;
    final day = picked != null && picked > today - 7 && picked < today
        ? picked
        : today;
    return Live(
      keys: [today],
      open: () =>
          context.app.repository.watchHabits(first: today - 6, last: today),
      builder: (context, habits) {
        if (habits.isEmpty) return const _Welcome();
        final listed = [
          for (final h in habits)
            if (h.isListed(day, today: today)) h,
        ];
        final resting = [
          for (final h in habits)
            if (!h.isListed(day, today: today)) h,
        ];
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Look.pageMargin,
                Look.sectionGap,
                Look.pageMargin,
                Look.sectionGap,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      habits: habits,
                      day: day,
                      today: today,
                      onToday: () => setState(() => _picked = null),
                    ),
                    const SizedBox(height: Look.sectionGap),
                    _WeekStrip(
                      habits: habits,
                      day: day,
                      today: today,
                      onPick: (d) =>
                          setState(() => _picked = d == today ? null : d),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
              sliver: _rows(listed, day, today),
            ),
            if (resting.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  Look.pageMargin,
                  listed.isEmpty ? 0 : Look.pageMargin,
                  Look.pageMargin,
                  Look.gap,
                ),
                sliver: SliverToBoxAdapter(
                  child: _RestToggle(
                    label: day == today
                        ? context.l10n.notDueToday(resting.length)
                        : context.l10n.notDueThen(resting.length),
                    open: _showRest,
                    onTap: () => setState(() => _showRest = !_showRest),
                  ),
                ),
              ),
              if (_showRest)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Look.pageMargin,
                  ),
                  sliver: _rows(resting, day, today),
                ),
            ],
            const SliverPadding(
              padding: EdgeInsets.only(bottom: Look.sectionGap * 2),
            ),
          ],
        );
      },
    );
  }

  Widget _rows(List<HabitHistory> habits, Day day, Day today) =>
      SliverList.builder(
        itemCount: habits.length,
        itemBuilder: (context, i) => Padding(
          key: ValueKey(habits[i].habit.id),
          padding: const EdgeInsets.only(bottom: Look.rowGap),
          child: HabitRow(
            item: habits[i],
            day: day,
            today: today,
            corners: Look.rowCorners(i, habits.length),
          ),
        ),
      );
}

/// Opens and closes the habits that are not due, so they can still be ticked.
class _RestToggle extends StatelessWidget {
  const _RestToggle({
    required this.label,
    required this.open,
    required this.onTap,
  });

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    expanded: open,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: onTap,
        iconAlignment: IconAlignment.end,
        icon: Icon(
          open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
        ),
        label: Text(label),
      ),
    ),
  );
}

/// How many habits due on [day] are done, and how many were due. Weekly goals,
/// limits and tracked numbers belong to no single day, so they are left out.
({int done, int total}) _progress(
  List<HabitHistory> habits,
  Day day,
  Day today,
) {
  var done = 0;
  var total = 0;
  for (final item in habits) {
    if (!item.isTask(day, today: today)) continue;
    total++;
    if (item.stateOn(day, today: today) == DayState.done) done++;
  }
  return (done: done, total: total);
}

class _Header extends StatelessWidget {
  const _Header({
    required this.habits,
    required this.day,
    required this.today,
    required this.onToday,
  });

  final List<HabitHistory> habits;
  final Day day;
  final Day today;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:done, :total) = _progress(habits, day, today);
    final left = total - done;
    final title = total == 0
        ? l10n.nothingDue
        : left == 0
        ? l10n.allDone
        : day == today
        ? l10n.todoCount(left)
        : l10n.notDoneCount(left);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              Formats.of(context).longDay(day),
              style: context.text.titleMedium!.copyWith(
                color: context.colours.onSurfaceVariant,
              ),
            ),
            if (day != today)
              TextButton(onPressed: onToday, child: Text(l10n.backToToday)),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: context.text.pageTitle),
              ),
            ),
            const SizedBox(width: Look.gap),
            const AddHabitButton(),
          ],
        ),
        if (total > 0 && left == 0 && day == today)
          Text(
            l10n.allDoneSub,
            style: context.text.bodyLarge!.copyWith(
              color: context.colours.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The last seven days. Tapping one shows that day, to fix it.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.habits,
    required this.day,
    required this.today,
    required this.onPick,
  });

  final List<HabitHistory> habits;
  final Day day;
  final Day today;
  final ValueChanged<Day> onPick;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var d = today - 6; d <= today; d += 1)
        Expanded(child: _day(context, d)),
    ],
  );

  Widget _day(BuildContext context, Day d) {
    final colours = context.colours;
    final formats = Formats.of(context);
    final (:done, :total) = _progress(habits, d, today);
    final full = total > 0 && done == total;
    final selected = d == day;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.stripLabel(formats.longDay(d), done, total),
      onTap: () => onPick(d),
      excludeSemantics: true,
      child: Material(
        color: selected ? colours.secondaryContainer : Colors.transparent,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          onTap: () => onPick(d),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
            child: Column(
              children: [
                // All seven share one row, so each name shrinks to fit.
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(20),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formats.weekday(d),
                      style: context.text.small.copyWith(
                        color: selected
                            ? colours.onSecondaryContainer
                            : colours.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TickMark(
                  size: 40,
                  done: full,
                  progress: total == 0 ? 0 : done / total,
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${d.date.day}',
                        style: context.text.number.copyWith(
                          fontSize: 17,
                          color: full
                              ? context.marks.onDone
                              : colours.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A habit and its tick space. The name opens the habit's page, the tick space
/// logs, and holding either opens the day's details.
class HabitRow extends StatelessWidget {
  const HabitRow({
    required this.item,
    required this.day,
    required this.today,
    required this.corners,
    super.key,
  });

  final HabitHistory item;
  final BorderRadius corners;
  final Day day;
  final Day today;

  void _tap(BuildContext context) {
    final habit = item.habit;
    final rule = habit.ruleOn(day);
    final repository = context.app.repository;
    unawaited(
      save(context, () async {
        if (rule.kind == HabitKind.yesNo) {
          await repository.toggle(habit.id, day);
          return;
        }
        final slip = rule.kind == HabitKind.quit;
        final added = await repository.addAmount(
          habit.id,
          day,
          slip ? Amount.one : rule.step,
        );
        if (!context.mounted) return;
        offerUndo(
          context,
          slip
              ? context.l10n.slipLogged(habit.name)
              : context.l10n.addedTo(rule.show(context, rule.step), habit.name),
          () => repository.undoAdd(habit.id, day, added),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final habit = item.habit;
    void details() => unawaited(showDaySheet(context, habit.id, day));
    return Material(
      color: context.marks.card,
      clipBehavior: Clip.antiAlias,
      borderRadius: corners,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Semantics(
                button: true,
                onTapHint: context.l10n.actionOpen,
                onLongPressHint: context.l10n.actionDetails,
                child: InkWell(
                  onTap: () => openHabit(context, habit.id),
                  onLongPress: details,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Look.rowHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.name,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.habitName,
                          ),
                          Text(
                            describeRow(context, item, day, today: today),
                            style: context.text.small.copyWith(
                              color: context.colours.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: Look.tickWidth,
              child: TickSpace(
                history: item,
                day: day,
                today: today,
                // A number has to be typed, so tapping opens the day.
                onTap: habit.ruleOn(day).kind == HabitKind.track
                    ? details
                    : () => _tap(context),
                onHold: details,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Look.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.emptyTitle, style: context.text.pageTitle),
          const SizedBox(height: Look.gap),
          Text(
            context.l10n.emptyBody,
            style: context.text.bodyLarge!.copyWith(
              color: context.colours.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Look.sectionGap),
          FilledButton(
            onPressed: () => showQuickAdd(context),
            child: Text(context.l10n.addHabitTitle),
          ),
        ],
      ),
    ),
  );
}
