import 'package:doneyard/data/database.dart';
import 'package:doneyard/data/repository.dart';
import 'package:doneyard/ui/app.dart';
import 'package:doneyard/ui/screens/quick_add_sheet.dart';
import 'package:doneyard/ui/widgets/tick_space.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Waits for [finder], because a real database takes a moment to open.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

/// Runs on a phone or emulator, with the real database file.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('add a habit, tick it, and find it after reopening', (
    tester,
  ) async {
    final name = 'Read ${DateTime.now().microsecondsSinceEpoch}';
    final tick = find.byWidgetPredicate(
      (w) => w is TickSpace && w.habit.name == name,
    );
    var db = AppDatabase.onDevice();
    await tester.pumpWidget(DoneyardApp(repository: HabitRepository(db)));
    await waitFor(tester, find.byType(NavigationBar));
    await waitFor(
      tester,
      find.byWidgetPredicate((w) => w is FilledButton || w is AddHabitButton),
    );
    await tester.tap(
      find.byTooltip('Add a habit').evaluate().isEmpty
          ? find.text('Add a habit')
          : find.byTooltip('Add a habit'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.text('Add habit'));
    await tester.pumpAndSettle();
    await waitFor(tester, tick);
    await tester.tap(tick);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await db.close();
    db = AppDatabase.onDevice();
    await tester.pumpWidget(DoneyardApp(repository: HabitRepository(db)));
    await waitFor(tester, tick);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: tick, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}
