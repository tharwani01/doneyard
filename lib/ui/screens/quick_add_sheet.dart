import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../widgets/entry_field.dart';
import 'edit_habit_screen.dart';

void showQuickAdd(BuildContext context) => unawaited(
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _QuickAdd(),
  ),
);

/// Adds a habit from nothing but a name.
class _QuickAdd extends StatefulWidget {
  const _QuickAdd();

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  final _name = TextEditingController();
  bool _missing = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _missing = true);
      return;
    }
    _saving = true;
    await save(context, () async {
      await context.app.repository.addHabit(_name.text);
      if (mounted) Navigator.pop(context);
    });
    _saving = false;
  }

  void _more() {
    final navigator = Navigator.of(context);
    final name = _name.text;
    navigator.pop();
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => EditHabitScreen(suggestedName: name),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
            child: Text(l10n.addHabitTitle, style: context.text.sheetTitle),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.addHabitSub,
            style: context.text.bodyLarge!.copyWith(
              color: context.colours.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Look.pageMargin),
          EntryField(
            controller: _name,
            label: l10n.habitName,
            hint: l10n.habitNameHint,
            error: _missing ? l10n.nameMissing : null,
            autofocus: true,
            onChanged: (_) {
              if (_missing) setState(() => _missing = false);
            },
            onSubmitted: (_) => unawaited(_add()),
          ),
          const SizedBox(height: Look.pageMargin),
          FilledButton(onPressed: _add, child: Text(l10n.addHabit)),
          const SizedBox(height: Look.gap),
          OutlinedButton(onPressed: _more, child: Text(l10n.moreOptions)),
        ],
      ),
    );
  }
}

/// The square add button at the top of a page, where it never covers a tick.
class AddHabitButton extends StatelessWidget {
  const AddHabitButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.addHabitTitle,
    iconSize: 30,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(Look.addButton),
      backgroundColor: context.marks.done,
      foregroundColor: context.marks.onDone,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Look.addCorner),
      ),
    ),
    onPressed: () => showQuickAdd(context),
    icon: const Icon(Icons.add_rounded),
  );
}
