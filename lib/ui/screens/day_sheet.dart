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
import '../widgets/entry_field.dart';
import '../widgets/live.dart';
import 'edit_habit_screen.dart';

/// Opens everything about one habit on one day: its logs and its note.
Future<void> showDaySheet(BuildContext context, String habitId, Day day) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Live(
        open: () => context.app.repository.watchDay(habitId, day),
        builder: (context, details) => details == null
            ? const SizedBox.shrink()
            : _DaySheet(details: details, day: day),
      ),
    );

class _DaySheet extends StatefulWidget {
  const _DaySheet({required this.details, required this.day});

  final DayDetails details;
  final Day day;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  final _amount = TextEditingController();
  AmountError? _amountError;

  /// The log removed last, kept here so it can be put back.
  LogEntry? _removed;

  Habit get _habit => widget.details.habit;
  HabitRule get _rule => _habit.ruleOn(widget.day);

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _toggle() => save(context, () async {
    await context.app.repository.toggle(_habit.id, widget.day);
    if (mounted) Navigator.pop(context);
  });

  /// Logs one slip, or that there was nothing: no coffee, or no slips.
  Future<void> _addPlain(Amount amount) => save(context, () async {
    await context.app.repository.addAmount(_habit.id, widget.day, amount);
    if (mounted) Navigator.pop(context);
  });

  Future<void> _add() async {
    final parsed = Formats.of(context).amounts
        .parse(_amount.text, allowZero: _rule.kind == HabitKind.track);
    setState(() => _amountError = parsed.error);
    final amount = parsed.amount;
    if (amount == null) return;
    await save(context, () async {
      await context.app.repository.addAmount(_habit.id, widget.day, amount);
      _amount.clear();
    });
  }

  Future<void> _remove(LogEntry log) => save(context, () async {
    await context.app.repository.removeLog(log.id);
    if (mounted) setState(() => _removed = log);
  });

  Future<void> _putBack(LogEntry log) => save(context, () async {
    await context.app.repository.restoreLog(log.id);
    if (mounted) setState(() => _removed = null);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = widget.details;
    final rule = _rule;
    final today = context.app.today;
    final state = details.history.stateOn(widget.day, today: today);
    final period = details.history.periodOn(widget.day);
    final blank = details.logs.isEmpty;
    final muted = context.text.bodyLarge!.copyWith(
      color: context.colours.onSurfaceVariant,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Look.pageMargin,
        0,
        Look.pageMargin,
        Look.sectionGap + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              _habit.name,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: context.text.sheetTitle,
            ),
          ),
          Text(
            l10n.dayLabel(
              Formats.of(context).longDay(widget.day),
              describeDay(context, details.history, widget.day, today: today),
            ),
            style: muted,
          ),
          if (period != null)
            Text(describePeriod(context, period, today: today), style: muted),
          const SizedBox(height: Look.pageMargin),
          if (rule.kind == HabitKind.yesNo)
            details.logs.isNotEmpty
                ? OutlinedButton(onPressed: _toggle, child: Text(l10n.undoDone))
                : FilledButton(onPressed: _toggle, child: Text(l10n.markDone))
          else if (rule.kind == HabitKind.quit) ...[
            if (blank) ...[
              OutlinedButton(
                onPressed: () => _addPlain(Amount.zero),
                child: Text(l10n.noSlipsThatDay),
              ),
              const SizedBox(height: Look.gap),
            ],
            OutlinedButton(
              onPressed: () => _addPlain(Amount.one),
              child: Text(l10n.logSlip),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: EntryField(
                    controller: _amount,
                    label: switch (rule.kind) {
                      HabitKind.time => l10n.addAmountMinutes,
                      HabitKind.track when rule.unit.isEmpty => l10n.valueLabel,
                      HabitKind.track => l10n.valueWithUnit(rule.unit),
                      _ => l10n.addAmount,
                    },
                    number: true,
                    error: switch (_amountError) {
                      final error? => amountErrorText(l10n, error),
                      null => null,
                    },
                    onSubmitted: (_) => unawaited(_add()),
                  ),
                ),
                const SizedBox(width: Look.gap),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: FilledButton(
                    onPressed: _add,
                    child: Text(
                      rule.kind == HabitKind.track ? l10n.log : l10n.add,
                    ),
                  ),
                ),
              ],
            ),
            if (rule.kind == HabitKind.limit && blank) ...[
              const SizedBox(height: Look.gap),
              OutlinedButton(
                onPressed: () => _addPlain(Amount.zero),
                child: Text(l10n.noneThatDay),
              ),
            ],
            if (_goalLine(context, rule) case final line?) ...[
              const SizedBox(height: Look.gap),
              Text(line, style: muted),
            ],
          ],
          if (details.logs.isNotEmpty || _removed != null) ...[
            const SizedBox(height: Look.sectionGap),
            Text(l10n.logged, style: context.text.sectionTitle),
            for (final log in details.logs) _logRow(log),
            if (_removed case final log?)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.removedLog(
                        rule.kind == HabitKind.quit
                            ? l10n.slip
                            : rule.show(context, log.amount),
                      ),
                      style: muted,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _putBack(log),
                    child: Text(l10n.undo),
                  ),
                ],
              ),
          ],
          if (_canSkip(rule, state)) ...[
            const SizedBox(height: Look.sectionGap),
            _SkipChoice(
              habitId: _habit.id,
              day: widget.day,
              chosen: details.total.skip,
            ),
          ],
          const SizedBox(height: Look.sectionGap),
          _NoteField(
            habitId: _habit.id,
            day: widget.day,
            initial: details.note,
          ),
          const SizedBox(height: Look.pageMargin),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  String? _goalLine(BuildContext context, HabitRule rule) {
    final goal = rule.show(context, rule.goal);
    return switch (rule.kind) {
      HabitKind.track => null,
      HabitKind.limit => context.l10n.atMostADay(goal),
      _ => switch (rule.period) {
        GoalPeriod.day => context.l10n.goalLine(goal),
        GoalPeriod.week => context.l10n.goalWeekLine(goal),
        GoalPeriod.month => context.l10n.goalMonthLine(goal),
      },
    };
  }

  /// A day that is done has nothing to skip.
  bool _canSkip(HabitRule rule, DayState state) =>
      rule.kind != HabitKind.quit &&
      rule.kind != HabitKind.track &&
      state != DayState.done &&
      state != DayState.extra;

  Widget _logRow(LogEntry log) {
    final formats = Formats.of(context);
    final time = formats.time(log.loggedAt);
    // A log usually falls on its own date, or just after midnight when the
    // day ends late. Anything else was filled in on another date.
    final date = Day.of(
      log.loggedAt.year,
      log.loggedAt.month,
      log.loggedAt.day,
    );
    final sameDay =
        date == widget.day || (date == widget.day + 1 && log.loggedAt.hour < 6);
    final when = sameDay
        ? time
        : context.l10n.addedLater(formats.shortDay(date), time);
    if (_rule.kind == HabitKind.yesNo) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(when, style: context.text.bodyLarge),
      );
    }
    final nothing = log.amount == Amount.zero;
    final amount = switch (_rule.kind) {
      HabitKind.quit => nothing ? context.l10n.none : context.l10n.slip,
      HabitKind.limit when nothing => context.l10n.none,
      _ => _rule.show(context, log.amount),
    };
    return Row(
      children: [
        Expanded(child: Text(when, style: context.text.bodyLarge)),
        const SizedBox(width: Look.gap),
        Expanded(
          child: Text(
            amount,
            textAlign: TextAlign.end,
            style: context.text.number,
          ),
        ),
        IconButton(
          tooltip: context.l10n.removeLog(amount),
          onPressed: () => _remove(log),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

/// Why the day is skipped. Tapping the chosen reason takes the skip away.
class _SkipChoice extends StatelessWidget {
  const _SkipChoice({
    required this.habitId,
    required this.day,
    required this.chosen,
  });

  final String habitId;
  final Day day;
  final SkipReason? chosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.l10n.skipDay, style: context.text.sectionTitle),
      const SizedBox(height: Look.gap),
      Wrap(
        spacing: Look.gap,
        children: [
          for (final reason in SkipReason.values)
            ChoiceChip(
              label: Text(skipReasonText(context, reason)),
              selected: chosen == reason,
              onSelected: (on) => unawaited(
                save(
                  context,
                  () => context.app.repository.setSkip(
                    habitId,
                    day,
                    on ? reason : null,
                  ),
                ),
              ),
            ),
        ],
      ),
      Text(
        context.l10n.skipHelp,
        style: context.text.small.copyWith(
          color: context.colours.onSurfaceVariant,
        ),
      ),
    ],
  );
}

/// Saves the note shortly after typing stops, and when the sheet closes.
class _NoteField extends StatefulWidget {
  const _NoteField({
    required this.habitId,
    required this.day,
    required this.initial,
  });

  final String habitId;
  final Day day;
  final String initial;

  @override
  State<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<_NoteField> with WidgetsBindingObserver {
  late final _note = TextEditingController(text: widget.initial);
  late String _saved = widget.initial;
  late HabitRepository _repository;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _repository = context.app.repository;
  }

  void _write() {
    _timer?.cancel();
    if (_note.text == _saved) return;
    _saved = _note.text;
    unawaited(_repository.setNote(widget.habitId, widget.day, _saved));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _write();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _write();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EntryField(
    controller: _note,
    label: context.l10n.note,
    hint: context.l10n.noteHint,
    lines: 6,
    onChanged: (_) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 400), _write);
    },
  );
}
