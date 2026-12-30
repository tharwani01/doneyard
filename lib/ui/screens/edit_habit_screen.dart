import 'package:material_ui/material_ui.dart';

import '../../domain/amount.dart';
import '../../domain/habit.dart';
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

class _EditHabitScreenState extends State<EditHabitScreen> {
  late final _name = TextEditingController(
    text: widget.habit?.name ?? widget.suggestedName,
  );
  final _goal = TextEditingController();
  final _step = TextEditingController();
  final _unit = TextEditingController();
  var _kind = HabitKind.yesNo;
  bool _ready = false;
  bool _saving = false;
  bool _nameMissing = false;
  AmountError? _goalError;
  AmountError? _stepError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final rule = widget.habit?.currentRule;
    if (rule == null) return;
    _kind = rule.kind;
    if (!rule.kind.hasAmount) return;
    final amounts = Formats.of(context).amounts;
    _goal.text = amounts.formatForEditing(rule.goal);
    _step.text = amounts.formatForEditing(rule.step);
    _unit.text = rule.unit;
  }

  @override
  void dispose() {
    for (final field in [_name, _goal, _step, _unit]) {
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

  Future<void> _save() async {
    if (_saving) return;
    final amounts = Formats.of(context).amounts;
    final counted = _kind.hasAmount;
    final goal = amounts.parse(_goal.text);
    final step = amounts.parse(_step.text);
    setState(() {
      _nameMissing = _name.text.trim().isEmpty;
      _goalError = counted ? goal.error : null;
      _stepError = counted ? step.error : null;
    });
    if (_nameMissing || _goalError != null || _stepError != null) return;
    _saving = true;
    await save(context, () async {
      final repository = context.app.repository;
      final habit = widget.habit;
      final goalAmount = counted ? goal.amount! : Amount.one;
      final stepAmount = counted ? step.amount! : Amount.one;
      final unit = _kind == HabitKind.amount ? _unit.text.trim() : '';
      if (habit == null) {
        await repository.addHabit(
          _name.text,
          kind: _kind,
          goal: goalAmount,
          step: stepAmount,
          unit: unit,
        );
      } else {
        await repository.editHabit(
          habit.id,
          name: _name.text,
          kind: _kind,
          goal: goalAmount,
          step: stepAmount,
          unit: unit,
        );
      }
      if (mounted) Navigator.pop(context);
    });
    _saving = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final minutes = _kind == HabitKind.time;
    const gap = SizedBox(height: Look.pageMargin);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.habit == null ? l10n.addHabitTitle : l10n.editHabit),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Look.pageMargin),
          children: [
            EntryField(
              controller: _name,
              label: l10n.habitName,
              hint: l10n.habitNameHint,
              lines: 4,
              error: _nameMissing ? l10n.nameMissing : null,
            ),
            const SizedBox(height: Look.sectionGap),
            Text(l10n.howTracked, style: context.text.sectionTitle),
            const SizedBox(height: Look.gap),
            Wrap(
              spacing: Look.gap,
              children: [
                for (final kind in HabitKind.values)
                  ChoiceChip(
                    label: Text(switch (kind) {
                      HabitKind.yesNo => l10n.kindYesNo,
                      HabitKind.amount => l10n.kindAmount,
                      HabitKind.time => l10n.kindTime,
                    }),
                    selected: _kind == kind,
                    onSelected: (_) => _pickKind(kind),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              switch (_kind) {
                HabitKind.yesNo => l10n.kindYesNoHelp,
                HabitKind.amount => l10n.kindAmountHelp,
                HabitKind.time => l10n.kindTimeHelp,
              },
              style: context.text.small.copyWith(
                color: context.colours.onSurfaceVariant,
              ),
            ),
            if (_kind.hasAmount) ...[
              const SizedBox(height: Look.sectionGap),
              EntryField(
                controller: _goal,
                label: minutes ? l10n.dailyGoalMinutes : l10n.dailyGoal,
                number: true,
                error: switch (_goalError) {
                  final error? => amountErrorText(l10n, error),
                  null => null,
                },
              ),
              gap,
              EntryField(
                controller: _step,
                label: minutes ? l10n.stepLabelMinutes : l10n.stepLabel,
                number: true,
                error: switch (_stepError) {
                  final error? => amountErrorText(l10n, error),
                  null => null,
                },
              ),
              if (!minutes) ...[
                gap,
                EntryField(
                  controller: _unit,
                  label: l10n.unit,
                  hint: l10n.unitHint,
                ),
              ],
            ],
            if (widget.habit != null) ...[
              gap,
              Text(
                l10n.goalStartsToday,
                style: context.text.small.copyWith(
                  color: context.colours.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: Look.sectionGap),
            FilledButton(
              onPressed: _save,
              child: Text(widget.habit == null ? l10n.addHabit : l10n.save),
            ),
          ],
        ),
      ),
    );
  }
}
