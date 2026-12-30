import 'package:doneyard/data/database.dart';
import 'package:doneyard/data/repository.dart';
import 'package:doneyard/ui/app.dart';
import 'package:doneyard/ui/widgets/tick_space.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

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
    await tester.pumpAndSettle();
    await tester.tap(
      find.byTooltip('Add a habit').evaluate().isEmpty
          ? find.text('Add a habit')
          : find.byTooltip('Add a habit'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), name);
    await tester.tap(find.text('Add habit'));
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await db.close();
    db = AppDatabase.onDevice();
    await tester.pumpWidget(DoneyardApp(repository: HabitRepository(db)));
    await tester.pumpAndSettle();
    expect(tick, findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}
