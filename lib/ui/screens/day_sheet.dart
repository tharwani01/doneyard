import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../domain/amount.dart';
import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/entry_field.dart';
import '../widgets/live.dart';
import '../widgets/tick_space.dart';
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

  Future<void> _add() async {
    final parsed = Formats.of(context).amounts.parse(_amount.text);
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
    final state = judge(
      _habit,
      widget.day,
      details.total,
      today: context.app.today,
    );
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
              describeDay(context, rule, state, details.total),
            ),
            style: muted,
          ),
          const SizedBox(height: Look.pageMargin),
          if (rule.kind == HabitKind.yesNo)
            state == DayState.done
                ? OutlinedButton(onPressed: _toggle, child: Text(l10n.undoDone))
                : FilledButton(onPressed: _toggle, child: Text(l10n.markDone))
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: EntryField(
                    controller: _amount,
                    label: rule.kind == HabitKind.time
                        ? l10n.addAmountMinutes
                        : l10n.addAmount,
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
                  child: FilledButton(onPressed: _add, child: Text(l10n.add)),
                ),
              ],
            ),
            const SizedBox(height: Look.gap),
            Text(l10n.goalLine(rule.show(context, rule.goal)), style: muted),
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
                      l10n.removedLog(rule.show(context, log.amount)),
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
    if (!_rule.kind.hasAmount) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(when, style: context.text.bodyLarge),
      );
    }
    final amount = _rule.show(context, log.amount);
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
