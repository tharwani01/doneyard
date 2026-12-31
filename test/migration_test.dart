import 'package:doneyard/data/database.dart';
import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/history.dart';
import 'package:doneyard/domain/schedule.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/schemas/schema.dart';

/// E1: an update must keep everything that is already on the phone.
void main() {
  final verifier = SchemaVerifier(GeneratedHelper());

  test('version 1 becomes version 2', () async {
    final connection = await verifier.startAt(1);
    final db = AppDatabase(connection);
    await verifier.migrateAndValidate(db, 2);
    await db.close();
  });

  test('habits from 0.1.0 keep their ticks, goals and notes', () async {
    final schema = await verifier.schemaAt(1);
    final today = Day.of(2026, 12, 31);
    schema.rawDatabase
      ..execute(
        'INSERT INTO habits (id, name, created_day, position, created_at, '
        "updated_at) VALUES ('h', 'Water', ?, 0, 0, 0)",
        [today.number - 2],
      )
      ..execute(
        'INSERT INTO habit_rules (id, habit_id, from_day, kind, goal, step, '
        "unit, created_at, updated_at) VALUES ('r', 'h', ?, 'amount', 8000, "
        "1000, 'glasses', 0, 0)",
        [today.number - 2],
      )
      ..execute(
        'INSERT INTO logs (id, habit_id, day, amount, logged_at, '
        "utc_offset_minutes, created_at, updated_at) VALUES ('l', 'h', ?, "
        '8000, 0, 0, 0, 0)',
        [today.number - 1],
      )
      ..execute(
        'INSERT INTO habit_days (id, habit_id, day, note, created_at, '
        "updated_at) VALUES ('d', 'h', ?, 'Hot', 0, 0)",
        [today.number - 1],
      );
    final db = AppDatabase(schema.newConnection());
    final repo = HabitRepository(db, clock: () => DateTime(2026, 12, 31, 10));
    final habit = (await repo.watchHabit('h').first)!;
    expect(habit.habit.currentRule.goal, const Amount.whole(8));
    expect(habit.habit.currentRule.schedule, const EveryDay());
    expect(habit.stateOn(today - 1, today: today), DayState.done);
    expect(habit.stateOn(today - 2, today: today), DayState.missed);
    expect((await repo.watchDay('h', today - 1).first)!.note, 'Hot');
    await repo.pauseHabit('h', until: today + 1);
    await db.close();
  });
}
