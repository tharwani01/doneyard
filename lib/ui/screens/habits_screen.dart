import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/habit.dart';
import '../../domain/history.dart';
import '../app_scope.dart';
import '../describe.dart';
import '../theme.dart';
import '../widgets/live.dart';
import 'habit_screen.dart';
import 'pause_sheet.dart';
import 'quick_add_sheet.dart';

/// Every habit: drag to reorder, tap to open, and bring back archived ones.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  Stream<List<HabitHistory>> _open(
    BuildContext context, {
    required bool archived,
  }) {
    final (:repository, settings: _, :today) = context.app;
    return repository.watchHabits(
      first: today,
      last: today,
      archived: archived,
    );
  }

  @override
  Widget build(BuildContext context) => Live(
    open: () => _open(context, archived: false),
    builder: (context, active) => Live(
      open: () => _open(context, archived: true),
      builder: (context, archived) => _HabitList(
        active: [for (final item in active) item.habit],
        archived: [for (final item in archived) item.habit],
      ),
    ),
  );
}

class _HabitList extends StatefulWidget {
  const _HabitList({required this.active, required this.archived});

  final List<Habit> active;
  final List<Habit> archived;

  @override
  State<_HabitList> createState() => _HabitListState();
}

class _HabitListState extends State<_HabitList> {
  late List<Habit> _active = widget.active;

  @override
  void didUpdateWidget(_HabitList old) {
    super.didUpdateWidget(old);
    _active = widget.active;
  }

  void _move(int from, int to) {
    final moved = [..._active];
    moved.insert(to, moved.removeAt(from));
    // Show the new order at once, so the row does not jump back while saving.
    setState(() => _active = moved);
    unawaited(
      save(
        context,
        () => context.app.repository.reorder([for (final h in moved) h.id]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.text.bodyLarge!.copyWith(
      color: context.colours.onSurfaceVariant,
    );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(Look.pageMargin),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.tabHabits,
                          style: context.text.pageTitle,
                        ),
                      ),
                    ),
                    const AddHabitButton(),
                  ],
                ),
                const SizedBox(height: Look.gap),
                Text(
                  _active.isEmpty ? l10n.noHabits : l10n.reorderHint,
                  style: muted,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
          sliver: SliverReorderableList(
            itemCount: _active.length,
            onReorderItem: _move,
            itemBuilder: (context, i) => _HabitTile(
              key: ValueKey(_active[i].id),
              habit: _active[i],
              corners: Look.rowCorners(i, _active.length),
              handle: _Handle(
                index: i,
                name: _active[i].name,
                onUp: i == 0 ? null : () => _move(i, i - 1),
                onDown: i == _active.length - 1 ? null : () => _move(i, i + 1),
              ),
            ),
          ),
        ),
        if (_active.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Look.pageMargin,
              Look.pageMargin,
              Look.pageMargin,
              0,
            ),
            sliver: SliverToBoxAdapter(child: _PauseAll(habits: _active)),
          ),
        if (widget.archived.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Look.pageMargin,
              Look.sectionGap,
              Look.pageMargin,
              Look.gap,
            ),
            sliver: SliverToBoxAdapter(
              child: Text(l10n.archived, style: context.text.sectionTitle),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
            sliver: SliverList.builder(
              itemCount: widget.archived.length,
              itemBuilder: (context, i) {
                final habit = widget.archived[i];
                return _HabitTile(
                  key: ValueKey(habit.id),
                  habit: habit,
                  corners: Look.rowCorners(i, widget.archived.length),
                  handle: TextButton(
                    onPressed: () => unawaited(
                      save(
                        context,
                        () =>
                            context.app.repository.setArchived(habit.id, false),
                      ),
                    ),
                    child: Text(l10n.bringBack),
                  ),
                );
              },
            ),
          ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 40)),
      ],
    );
  }
}

class _HabitTile extends StatelessWidget {
  const _HabitTile({
    required this.habit,
    required this.handle,
    required this.corners,
    super.key,
  });

  final Habit habit;
  final BorderRadius corners;
  final Widget handle;

  @override
  Widget build(BuildContext context) {
    final pause = habit.pauseOn(context.app.today);
    return Padding(
      padding: const EdgeInsets.only(bottom: Look.rowGap),
      child: Material(
        color: context.marks.card,
        clipBehavior: Clip.antiAlias,
        borderRadius: corners,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => openHabit(context, habit.id),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    heightFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.name,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.habitName,
                          ),
                          Text(
                            pause == null
                                ? habit.currentRule.describe(context)
                                : context.l10n.pausedUntil(
                                    Formats.of(context).nearDay(pause.until),
                                  ),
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
            handle,
          ],
        ),
      ),
    );
  }
}

/// Pauses every habit, or starts them again once all of them are paused.
class _PauseAll extends StatelessWidget {
  const _PauseAll({required this.habits});

  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final (:repository, settings: _, :today) = context.app;
    final paused = habits.every((h) => h.pauseOn(today) != null);
    return OutlinedButton(
      onPressed: () => unawaited(
        paused ? save(context, repository.endPause) : showPauseSheet(context),
      ),
      child: Text(paused ? context.l10n.startAll : context.l10n.pauseAll),
    );
  }
}

/// Drag it to reorder. A screen reader gets Move up and Move down instead.
class _Handle extends StatelessWidget {
  const _Handle({
    required this.index,
    required this.name,
    required this.onUp,
    required this.onDown,
  });

  final int index;
  final String name;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.l10n.reorderHandle(name),
    customSemanticsActions: {
      CustomSemanticsAction(label: context.l10n.moveUp): ?onUp,
      CustomSemanticsAction(label: context.l10n.moveDown): ?onDown,
    },
    child: ReorderableDragStartListener(
      index: index,
      child: SizedBox(
        width: 56,
        height: 56,
        child: Icon(
          Icons.drag_handle_rounded,
          color: context.colours.onSurfaceVariant,
        ),
      ),
    ),
  );
}
