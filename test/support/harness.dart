import 'package:doneyard/data/database.dart';
import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/ui/app.dart';
import 'package:doneyard/ui/widgets/tick_space.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A repository on an empty in-memory database, with a clock tests can move.
class Bench {
  Bench([DateTime? now]) : now = now ?? DateTime(2026, 12, 30, 10) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  DateTime now;
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  late final repository = HabitRepository(db, clock: () => now);

  /// The calendar day of [now].
  Day get day => Day.of(now.year, now.month, now.day);

  Future<List<LogRow>> liveLogs() =>
      (db.select(db.logs)..where((t) => t.deletedAt.isNull())).get();

  Future<HabitWithDays> habit(String id, {int days = 30}) async =>
      (await repository
          .watchHabit(id, first: day - days, last: day + 1)
          .first)!;
}

extension AppTester on WidgetTester {
  Future<void> openApp(
    Bench bench, {
    Size size = const Size(390, 844),
    double textScale = 1,
    double pixelRatio = 1,
    Locale locale = const Locale('en', 'AU'),
  }) async {
    view
      ..physicalSize = size * pixelRatio
      ..devicePixelRatio = pixelRatio;
    platformDispatcher
      ..localeTestValue = locale
      ..localesTestValue = [locale]
      ..textScaleFactorTestValue = textScale;
    addTearDown(() {
      view.reset();
      platformDispatcher.clearAllTestValues();
    });
    await pumpWidget(
      DoneyardApp(repository: bench.repository, clock: () => bench.now),
    );
    await pumpAndSettle();
  }

  /// Takes the app down inside the test, so no timer outlives it.
  Future<void> closeApp() async {
    await pumpWidget(const SizedBox());
    await pump(const Duration(seconds: 1));
  }
}

/// The tick space in the row that shows [name].
Finder tickOf(String name) =>
    find.byWidgetPredicate((w) => w is TickSpace && w.habit.name == name);

Finder field(String label) => find.widgetWithText(TextField, label);

/// Runs [body] with the app open, and always closes it again.
void appTest(
  String description,
  Future<void> Function(WidgetTester tester, Bench bench) body, {
  DateTime? now,
}) => testWidgets(description, (tester) async {
  final bench = Bench(now);
  await body(tester, bench);
  await tester.closeApp();
  await bench.db.close();
});
