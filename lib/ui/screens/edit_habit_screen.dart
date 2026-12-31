import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/amount.dart';
import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../../domain/schedule.dart';
import '../../l10n/app_localizations.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/entry_field.dart';

/// Explains why a typed amount was not accepted.
String amountErrorText(AppLocalizations l10n, AmountError error) =>
    switch (error) {
      AmountError.empty => l10n.errEmpty,
      AmountError.notANumber => l10n.errNotANumber,
      AmountError.notPositive => l10n.errNotPositive,
      AmountError.tooLarge => l10n.errTooLarge,
      AmountError.tooPrecise => l10n.errTooPrecise,
    };

/// Adds a habit with every option, or edits [habit].
class EditHabitScreen extends StatefulWidget {
  const EditHabitScreen({this.habit, this.suggestedName = '', super.key});

  final Habit? habit;
  final String suggestedName;

  @override
  State<EditHabitScreen> createState() => _EditHabitScreenState();
}

/// The schedules on this page. Each asks for its own details.
enum _When { everyDay, chosenDays, timesAWeek, timesAMonth, everyFew, monthDay }

class _EditHabitScreenState extends State<EditHabitScreen> {
  late final _name = TextEditingController(
    text: widget.habit?.name ?? widget.suggestedName,
  );
  final _goal = TextEditingController();
  final _step = TextEditingController();
  final _unit = TextEditingController();
  var _kind = HabitKind.yesNo;
  var _period = GoalPeriod.day;
  var _when = _When.everyDay;

  /// The number that goes with [_when], such as 3 times a week.
  final _count = TextEditingController();
  var _days = {1, 2, 3, 4, 5};
  late Day _start;
  bool _fromLast = false;

  bool _ready = false;
  bool _saving = false;
  bool _nameMissing = false;
  bool _daysMissing = false;
  bool _countWrong = false;
  AmountError? _goalError;
  AmountError? _stepError;

  bool get _hasGoal => _kind.hasAmount && _kind != HabitKind.track;
  bool get _hasPeriod => _kind == HabitKind.amount || _kind == HabitKind.time;
  bool get _hasSchedule =>
      _kind.isGoal && (!_hasPeriod || _period == GoalPeriod.day);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _start = context.app.today;
    final rule = widget.habit?.currentRule;
    if (rule == null) return;
    _kind = rule.kind;
    _period = rule.period;
    _readSchedule(rule.schedule);
    if (!rule.kind.hasAmount) return;
    final amounts = Formats.of(context).amounts;
    _goal.text = amounts.formatForEditing(rule.goal);
    _step.text = amounts.formatForEditing(rule.step);
    _unit.text = rule.unit;
  }

  void _readSchedule(Schedule schedule) {
    switch (schedule) {
      case EveryDay():
        _when = _When.everyDay;
      case ChosenDays(:final days):
        _when = _When.chosenDays;
        _days = {...days};
      case TimesAPeriod(:final times, :final per):
        _when = per == GoalPeriod.week ? _When.timesAWeek : _When.timesAMonth;
        _count.text = '$times';
      case EveryFewDays(:final every, :final start, :final fromLastDone):
        _when = _When.everyFew;
        _count.text = '$every';
        _start = start;
        _fromLast = fromLastDone;
      case DayOfMonth(:final day):
        _when = _When.monthDay;
        _count.text = '$day';
    }
  }

  @override
  void dispose() {
    for (final field in [_name, _goal, _step, _unit, _count]) {
      field.dispose();
    }
    super.dispose();
  }

  void _pickKind(HabitKind kind) => setState(() {
    _kind = kind;
    _goalError = null;
    _stepError = null;
    if (kind.hasAmount && _step.text.isEmpty) {
      _step.text = kind == HabitKind.time ? '10' : '1';
    }
  });

  void _pickWhen(_When when) => setState(() {
    _when = when;
    _countWrong = false;
    _daysMissing = false;
    _count.text = switch (when) {
      _When.timesAWeek => '2',
      _When.timesAMonth => '4',
      _When.everyFew => '3',
      _When.monthDay => '1',
      _ => '',
    };
  });

  /// The numbers [_count] can hold.
  (int, int) get _countRange => switch (_when) {
    _When.timesAWeek => (1, TimesAPeriod.mostIn(GoalPeriod.week)),
    _When.timesAMonth => (1, TimesAPeriod.mostIn(GoalPeriod.month)),
    _When.everyFew => (2, EveryFewDays.most),
    _ => (1, 31),
  };

  /// The chosen schedule, or null after showing what is missing.
  Schedule? _schedule() {
    if (!_hasSchedule || _when == _When.everyDay) return const EveryDay();
    if (_when == _When.chosenDays) {
      setState(() => _daysMissing = _days.isEmpty);
      if (_days.isEmpty) return null;
      return _days.length == 7 ? const EveryDay() : ChosenDays(_days);
    }
    final typed = Formats.of(context).amounts.parse(_count.text).amount;
    final (least, most) = _countRange;
    final count = typed == null || typed.thousandths % 1000 != 0
        ? null
        : typed.thousandths ~/ 1000;
    final wrong = count == null || count < least || count > most;
    setState(() => _countWrong = wrong);
    if (wrong) return null;
    return switch (_when) {
      _When.timesAWeek => TimesAPeriod(count, GoalPeriod.week),
      _When.timesAMonth => TimesAPeriod(count, GoalPeriod.month),
      _When.everyFew => EveryFewDays(
        count,
        start: _start,
        fromLastDone: _fromLast,
      ),
      _ => DayOfMonth(count),
    };
  }

  Future<void> _save() async {
    if (_saving) return;
    final amounts = Formats.of(context).amounts;
    final goal = amounts.parse(_goal.text);
    final step = amounts.parse(_step.text);
    setState(() {
      _nameMissing = _name.text.trim().isEmpty;
      _goalError = _hasGoal ? goal.error : null;
      _stepError = _hasGoal ? step.error : null;
    });
    final schedule = _schedule();
    if (_nameMissing ||
        _goalError != null ||
        _stepError != null ||
        schedule == null) {
      return;
    }
    _saving = true;
    await save(context, () async {
      final repository = context.app.repository;
      final habit = widget.habit;
      final goalAmount = _hasGoal ? goal.amount! : Amount.one;
      final stepAmount = _hasGoal ? step.amount! : Amount.one;
      final unit = _kind.hasAmount && _kind != HabitKind.time
          ? _unit.text.trim()
          : '';
      final period = _hasPeriod ? _period : GoalPeriod.day;
      if (habit == null) {
        await repository.addHabit(
          _name.text,
          kind: _kind,
          goal: goalAmount,
          step: stepAmount,
          unit: unit,
          period: period,
          schedule: schedule,
        );
      } else {
        await repository.editHabit(
          habit.id,
          name: _name.text,
          kind: _kind,
          goal: goalAmount,
          step: stepAmount,
          unit: unit,
          period: period,
          schedule: schedule,
        );
      }
      if (mounted) Navigator.pop(context);
    });
    _saving = false;
  }

  Future<void> _pickStart() async {
    DateTime local(Day day) =>
        DateTime(day.date.year, day.date.month, day.date.day);
    final today = context.app.today;
    final picked = await showDatePicker(
      context: context,
      firstDate: local(_start < today ? _start : today),
      lastDate: local(today + EveryFewDays.most),
      initialDate: local(_start),
    );
    if (picked == null || !mounted) return;
    setState(() => _start = Day.of(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.habit == null ? l10n.addHabitTitle : l10n.editHabit),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Look.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EntryField(
                controller: _name,
                label: l10n.habitName,
                hint: l10n.habitNameHint,
                lines: 4,
                error: _nameMissing ? l10n.nameMissing : null,
              ),
              _title(l10n.howTracked),
              _chips(
                HabitKind.values,
                _kind,
                _pickKind,
                (kind) => switch (kind) {
                  HabitKind.yesNo => l10n.kindYesNo,
                  HabitKind.amount => l10n.kindAmount,
                  HabitKind.time => l10n.kindTime,
                  HabitKind.limit => l10n.kindLimit,
                  HabitKind.quit => l10n.kindQuit,
                  HabitKind.track => l10n.kindTrack,
                },
              ),
              _help(switch (_kind) {
                HabitKind.yesNo => l10n.kindYesNoHelp,
                HabitKind.amount => l10n.kindAmountHelp,
                HabitKind.time => l10n.kindTimeHelp,
                HabitKind.limit => l10n.kindLimitHelp,
                HabitKind.quit => l10n.kindQuitHelp,
                HabitKind.track => l10n.kindTrackHelp,
              }),
              ..._goalFields(),
              if (_hasSchedule) ..._scheduleFields(),
              if (widget.habit != null) ...[
                const SizedBox(height: Look.pageMargin),
                _help(l10n.goalStartsToday),
              ],
              const SizedBox(height: Look.sectionGap),
              FilledButton(
                onPressed: _save,
                child: Text(widget.habit == null ? l10n.addHabit : l10n.save),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _goalFields() {
    final l10n = context.l10n;
    final minutes = _kind == HabitKind.time;
    String? errorText(AmountError? error) =>
        error == null ? null : amountErrorText(l10n, error);
    return [
      if (_hasGoal) ...[
        const SizedBox(height: Look.sectionGap),
        EntryField(
          controller: _goal,
          label: _kind == HabitKind.limit
              ? l10n.limitLabel
              : minutes
              ? l10n.goalLabelMinutes
              : l10n.goalLabel,
          number: true,
          error: errorText(_goalError),
        ),
        const SizedBox(height: Look.pageMargin),
        EntryField(
          controller: _step,
          label: minutes ? l10n.stepLabelMinutes : l10n.stepLabel,
          number: true,
          error: errorText(_stepError),
        ),
      ],
      if (_kind.hasAmount && !minutes) ...[
        const SizedBox(height: Look.pageMargin),
        EntryField(controller: _unit, label: l10n.unit, hint: l10n.unitHint),
      ],
      if (_hasPeriod) ...[
        _title(l10n.goalFor),
        _chips(
          GoalPeriod.values,
          _period,
          (period) => setState(() => _period = period),
          (period) => switch (period) {
            GoalPeriod.day => l10n.aDay,
            GoalPeriod.week => l10n.aWeek,
            GoalPeriod.month => l10n.aMonth,
          },
        ),
      ],
    ];
  }

  List<Widget> _scheduleFields() {
    final l10n = context.l10n;
    final formats = Formats.of(context);
    final (least, most) = _countRange;
    return [
      _title(l10n.when),
      _chips(
        _When.values,
        _when,
        _pickWhen,
        (when) => switch (when) {
          _When.everyDay => l10n.everyDay,
          _When.chosenDays => l10n.schedDays,
          _When.timesAWeek => l10n.schedWeek,
          _When.timesAMonth => l10n.schedMonth,
          _When.everyFew => l10n.schedEvery,
          _When.monthDay => l10n.schedMonthDay,
        },
      ),
      if (_when == _When.chosenDays) ...[
        const SizedBox(height: Look.pageMargin),
        Wrap(
          spacing: Look.gap,
          children: [
            for (final day in formats.weekFrom(context.app.settings.weekStart))
              FilterChip(
                label: Text(formats.weekdayName(day)),
                tooltip: formats.fullWeekday(day),
                selected: _days.contains(day),
                onSelected: (on) => setState(() {
                  _daysMissing = false;
                  on ? _days.add(day) : _days.remove(day);
                }),
              ),
          ],
        ),
        if (_daysMissing)
          Text(
            l10n.pickDays,
            style: context.text.small.copyWith(color: context.colours.error),
          ),
      ] else if (_when != _When.everyDay) ...[
        const SizedBox(height: Look.pageMargin),
        EntryField(
          controller: _count,
          number: true,
          label: switch (_when) {
            _When.timesAWeek => l10n.schedWeek,
            _When.timesAMonth => l10n.schedMonth,
            _When.everyFew => l10n.everyLabel,
            _ => l10n.monthDayLabel,
          },
          helper: switch (_when) {
            _When.timesAWeek => l10n.timesWeekHelp,
            _When.timesAMonth => l10n.timesMonthHelp,
            _When.monthDay => l10n.monthDayHelp,
            _ => null,
          },
          error: _countWrong ? l10n.errWhole(least, most) : null,
        ),
      ],
      if (_when == _When.everyFew) ...[
        _title(l10n.countFrom),
        _chips(
          const [false, true],
          _fromLast,
          (last) => setState(() => _fromLast = last),
          (last) => last ? l10n.fromLast : l10n.fromStart,
        ),
        _help(_fromLast ? l10n.fromLastHelp : l10n.fromStartHelp),
        const SizedBox(height: Look.gap),
        OutlinedButton(
          onPressed: () => unawaited(_pickStart()),
          child: Text(l10n.startsOn(formats.shortDay(_start))),
        ),
      ],
    ];
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: Look.sectionGap, bottom: Look.gap),
    child: Text(text, style: context.text.sectionTitle),
  );

  Widget _help(String text) => Text(
    text,
    style: context.text.small.copyWith(color: context.colours.onSurfaceVariant),
  );

  Widget _chips<T>(
    List<T> values,
    T chosen,
    ValueChanged<T> onPick,
    String Function(T) name,
  ) => Wrap(
    spacing: Look.gap,
    children: [
      for (final value in values)
        ChoiceChip(
          label: Text(name(value)),
          selected: value == chosen,
          onSelected: (_) => onPick(value),
        ),
    ],
  );
}
