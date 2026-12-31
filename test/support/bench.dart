import 'package:doneyard/data/database.dart';
import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:doneyard/domain/history.dart';
import 'package:doneyard/domain/schedule.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';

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

  Future<HabitHistory> habit(String id) async =>
      (await repository.watchHabit(id).first)!;
}

/// One habit of every kind that is not a plain daily one, with some history.
Future<void> fillEveryKind(Bench bench) async {
  final repo = bench.repository;
  final today = bench.day;
  final gym = await repo.addHabit('Gym', schedule: ChosenDays({1, 3, 5}));
  final family = await repo.addHabit(
    'Call family',
    schedule: const TimesAPeriod(2, GoalPeriod.week),
  );
  final walk = await repo.addHabit(
    'Walk',
    kind: HabitKind.time,
    goal: const Amount.whole(150),
    step: const Amount.whole(10),
    period: GoalPeriod.week,
  );
  final coffee = await repo.addHabit(
    'Coffee',
    kind: HabitKind.limit,
    goal: const Amount.whole(2),
    unit: 'cups',
  );
  final nails = await repo.addHabit('Nail biting', kind: HabitKind.quit);
  final weight = await repo.addHabit(
    'Weight',
    kind: HabitKind.track,
    unit: 'kg',
  );
  await repo.addHabit(
    'Water the plants',
    schedule: EveryFewDays(3, start: today + 1),
  );
  for (var i = 40; i > 0; i--) {
    final day = today - i;
    if ({1, 3, 5}.contains(day.weekday) && i % 9 != 0) {
      await repo.toggle(gym, day);
    }
    if (i == 11) await repo.toggle(gym, day);
    if (day.weekday == 2 || (day.weekday == 6 && i % 4 != 0)) {
      await repo.toggle(family, day);
    }
    if (i % 2 == 0) {
      await repo.addAmount(walk, day, Amount.whole(30 + i % 5 * 10));
    }
    if (i % 6 != 0) await repo.addAmount(coffee, day, Amount.whole(i % 4));
    if (i % 4 == 0) {
      await repo.addAmount(weight, day, Amount(72000 + i * 40 - i % 3 * 300));
    }
  }
  await repo.addAmount(nails, today - 30, Amount.one);
  await repo.addAmount(nails, today - 12, Amount.one);
  await repo.setSkip(gym, today - 7, SkipReason.sick);
  await repo.addAmount(coffee, today, Amount.one);
}
