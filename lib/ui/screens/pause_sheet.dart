import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../app_scope.dart';
import '../theme.dart';

/// Asks when [habit] should come back, or every habit when it is null.
Future<void> showPauseSheet(BuildContext context, {Habit? habit}) async {
  final (:repository, :settings, :today) = context.app;
  final until = await showModalBottomSheet<Day>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _PauseSheet(
      title: habit == null
          ? context.l10n.pauseAllTitle
          : context.l10n.pauseTitle(habit.name),
      today: today,
      nextWeek: today.weekStart(settings.weekStart) + 7,
    ),
  );
  if (until == null || !context.mounted) return;
  await save(
    context,
    () => habit == null
        ? repository.pauseAll(until: until)
        : repository.pauseHabit(habit.id, until: until),
  );
}

class _PauseSheet extends StatelessWidget {
  const _PauseSheet({
    required this.title,
    required this.today,
    required this.nextWeek,
  });

  final String title;
  final Day today;
  final Day nextWeek;

  Future<void> _pick(BuildContext context) async {
    DateTime local(Day day) =>
        DateTime(day.date.year, day.date.month, day.date.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: local(today + 1),
      lastDate: local(today + 366),
      initialDate: local(nextWeek),
    );
    if (picked == null || !context.mounted) return;
    Navigator.pop(context, Day.of(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choices = {nextWeek, nextWeek + 7, today + 30}.toList()
      ..sort((a, b) => a.number - b.number);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Look.pageMargin,
        0,
        Look.pageMargin,
        Look.sectionGap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: context.text.sheetTitle),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.pauseBody,
            style: context.text.bodyLarge!.copyWith(
              color: context.colours.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Look.pageMargin),
          for (final day in choices) ...[
            OutlinedButton(
              onPressed: () => Navigator.pop(context, day),
              child: Text(l10n.until(Formats.of(context).longDay(day))),
            ),
            const SizedBox(height: Look.gap),
          ],
          OutlinedButton(
            onPressed: () => unawaited(_pick(context)),
            child: Text(l10n.pickDate),
          ),
          const SizedBox(height: Look.gap),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }
}
