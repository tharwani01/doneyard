import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

void main() {
  late Bench bench;
  late HabitRepository repo;
  late Day today;

  setUp(() {
    bench = Bench();
    repo = bench.repository;
    today = bench.day;
  });
  tearDown(() => bench.db.close());

  Future<DayState> stateOn(String id, Day day) async {
    final item = await bench.habit(id, days: 500);
    return judge(item.habit, day, item.on(day), today: today);
  }

  Future<PlainCount> count(String id) async {
    final item = await bench.habit(id);
    return countRecent(item.habit, item.days, today: today);
  }

  group('1 Quick add', () {
    test('1.1 a name alone makes a daily yes/no habit', () async {
      final habit = (await bench.habit(await repo.addHabit('Read'))).habit;
      expect(habit.name, 'Read');
      expect(habit.currentRule.kind, HabitKind.yesNo);
    });

    test('1.2 empty names are refused', () async {
      await expectLater(repo.addHabit(''), throwsA(isA<NameMissing>()));
      await expectLater(repo.addHabit('   '), throwsA(isA<NameMissing>()));
      expect(await bench.db.select(bench.db.habits).get(), isEmpty);
    });

    test('1.3 names are saved exactly as typed', () async {
      for (final name in ['🏃‍♀️ Run', 'ध्यान करना', 'قراءة', 'a' * 200]) {
        final id = await repo.addHabit(name);
        expect((await bench.habit(id)).habit.name, name);
      }
    });

    test('1.4 two habits can share a name', () async {
      final a = await repo.addHabit('Read');
      final b = await repo.addHabit('Read');
      await repo.toggle(a, today);
      expect(await stateOn(a, today), DayState.done);
      expect(await stateOn(b, today), DayState.open);
    });
  });

  test('2.5 ten fast taps leave no logs', () async {
    final id = await repo.addHabit('Read');
    await Future.wait([for (var i = 0; i < 10; i++) repo.toggle(id, today)]);
    expect(await bench.liveLogs(), isEmpty);
    expect(await bench.db.select(bench.db.logs).get(), hasLength(1));
  });

  group('3 Fix any past day', () {
    test(
      '3.1 and 3.4 old days can be ticked, and history starts there',
      () async {
        final id = await repo.addHabit('Read');
        await repo.toggle(id, today - 1);
        expect(await stateOn(id, today - 1), DayState.done);
        expect(await count(id), (done: 1, of: 1));
        await repo.toggle(id, today - 400);
        expect(await stateOn(id, today - 400), DayState.done);
        expect(await stateOn(id, today - 399), DayState.missed);
        expect((await bench.habit(id)).habit.firstDay, today - 400);
        expect(await count(id), (done: 1, of: 30));
      },
    );

    test('undoing an accidental old tick also undoes the misses', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, today - 400);
      await repo.toggle(id, today - 400);
      expect(await stateOn(id, today - 200), DayState.notStarted);
    });

    test(
      '3.2 removing a tick shows that day as missed, nothing else',
      () async {
        final id = await repo.addHabit('Read');
        for (var i = 1; i <= 10; i++) {
          await repo.toggle(id, today - i);
        }
        await repo.toggle(id, today - 7);
        expect(await stateOn(id, today - 7), DayState.missed);
        expect(await count(id), (done: 9, of: 10));
      },
    );

    test('3.3 tomorrow is refused', () async {
      final id = await repo.addHabit('Read');
      await expectLater(repo.toggle(id, today + 1), throwsA(isA<FutureDay>()));
      await expectLater(
        repo.addAmount(id, today + 1, Amount.one),
        throwsA(isA<FutureDay>()),
      );
      expect(await bench.liveLogs(), isEmpty);
    });
  });

  group('4 Amount and time', () {
    test('4.1 5 then 3 of 8 glasses is partly done, then done', () async {
      final id = await repo.addHabit(
        'Water',
        kind: HabitKind.amount,
        goal: const Amount.whole(8),
      );
      await repo.addAmount(id, today, const Amount.whole(5));
      expect(await stateOn(id, today), DayState.partlyDone);
      await repo.addAmount(id, today, const Amount.whole(3));
      expect(await stateOn(id, today), DayState.done);
    });

    test('4.2 20 and 15 minutes of 30 is 35 and done', () async {
      final id = await repo.addHabit(
        'Read',
        kind: HabitKind.time,
        goal: const Amount.whole(30),
      );
      await repo.addAmount(id, today, const Amount.whole(20));
      await repo.addAmount(id, today, const Amount.whole(15));
      expect((await bench.habit(id)).on(today).total, const Amount.whole(35));
      expect(await stateOn(id, today), DayState.done);
    });

    test('4.3 1.5 and three times 0.1 is exactly 1.8', () async {
      final id = await repo.addHabit('Run', kind: HabitKind.amount);
      await repo.addAmount(id, today, const Amount(1500));
      for (var i = 0; i < 3; i++) {
        await repo.addAmount(id, today, const Amount(100));
      }
      final total = (await bench.habit(id)).on(today).total;
      expect(AmountFormat('en').format(total), '1.8');
    });
  });

  group('6 Day end', () {
    test('6.1 a tick at 1 AM counts for the day before', () async {
      final id = await repo.addHabit('Read');
      await repo.setDayEnd(180);
      bench.now = DateTime(2026, 12, 31, 1);
      expect(await repo.today(), today);
      // Tomorrow by the calendar is still the future.
      await expectLater(repo.toggle(id, today + 1), throwsA(isA<FutureDay>()));
    });

    test('6.3 past ticks stay on their day when the day end moves', () async {
      final id = await repo.addHabit('Read');
      bench.now = DateTime(2026, 12, 31, 1);
      await repo.toggle(id, await repo.today());
      await repo.setDayEnd(180);
      expect((await bench.liveLogs()).single.day, (today + 1).number);
    });
  });

  group('7 Notes', () {
    test('7.1 a note leaves a missed day missed', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, today - 5);
      await repo.setNote(id, today - 2, 'Sick');
      await repo.setNote(id, today - 2, 'Sick, slept early');
      expect(await stateOn(id, today - 2), DayState.missed);
      final day = await repo.watchDay(id, today - 2).first;
      expect(day!.note, 'Sick, slept early');
    });

    test('7.2 unticking keeps the note', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, today);
      await repo.setNote(id, today, 'Two chapters');
      await repo.toggle(id, today);
      expect((await repo.watchDay(id, today).first)!.note, 'Two chapters');
    });

    test('7.3 fifty notes come back in date order', () async {
      final id = await repo.addHabit('Read');
      for (var i = 0; i < 50; i++) {
        await repo.setNote(id, today - (i * 7) % 50, 'Note $i');
      }
      final days = [
        for (final n in await repo.watchNotes(id).first) n.day.number,
      ];
      expect(days, hasLength(50));
      expect(days, [...days]..sort((a, b) => b - a));
    });
  });

  group('8 Manage', () {
    test('8.1 renaming keeps 100 ticks', () async {
      final id = await repo.addHabit('Read');
      for (var i = 0; i < 100; i++) {
        await repo.toggle(id, today - i);
      }
      await repo.editHabit(
        id,
        name: 'Read a book',
        kind: HabitKind.yesNo,
        goal: Amount.one,
        step: Amount.one,
        unit: '',
      );
      expect((await bench.habit(id)).habit.name, 'Read a book');
      expect(await bench.liveLogs(), hasLength(100));
      expect(await bench.db.select(bench.db.habitRules).get(), hasLength(1));
    });

    test('8.3 archiving keeps history', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, today - 1);
      Future<int> listed({required bool archived}) async =>
          (await repo
                  .watchHabits(first: today, last: today, archived: archived)
                  .first)
              .length;
      await repo.setArchived(id, true);
      expect(await listed(archived: false), 0);
      expect(await listed(archived: true), 1);
      await repo.setArchived(id, false);
      expect(await listed(archived: false), 1);
      expect(await count(id), (done: 1, of: 1));
    });

    test('8.4 undoing a delete brings everything back', () async {
      final id = await repo.addHabit(
        'Water',
        kind: HabitKind.amount,
        goal: const Amount.whole(8),
        unit: 'glasses',
      );
      await repo.addAmount(id, today, const Amount.whole(3));
      await repo.setNote(id, today, 'Hot day');
      await repo.deleteHabit(id);
      expect(
        await repo.watchHabit(id, first: today, last: today).first,
        isNull,
      );
      await repo.restoreHabit(id);
      final item = await bench.habit(id);
      expect(item.habit.currentRule.unit, 'glasses');
      expect(item.on(today).total, const Amount.whole(3));
      expect((await repo.watchDay(id, today).first)!.note, 'Hot day');
    });

    test('purging erases a deleted habit and leaves the others', () async {
      final gone = await repo.addHabit('Secret');
      final kept = await repo.addHabit('Read');
      for (final id in [gone, kept]) {
        await repo.toggle(id, today);
        await repo.setNote(id, today, 'note');
      }
      await repo.deleteHabit(gone);
      await repo.purgeDeleted();
      final habits = await bench.db.select(bench.db.habits).get();
      expect(habits.firstWhere((h) => h.id == gone).name, '');
      expect((await bench.liveLogs()).single.habitId, kept);
      expect(await bench.db.select(bench.db.habitDays).get(), hasLength(1));
      expect(await bench.db.select(bench.db.habitRules).get(), hasLength(1));
    });

    test(
      'a new goal starts today and leaves older days as they were',
      () async {
        final id = await repo.addHabit(
          'Water',
          kind: HabitKind.amount,
          goal: const Amount.whole(6),
        );
        await repo.addAmount(id, today, const Amount.whole(6));
        bench.now = bench.now.add(const Duration(days: 1));
        final yesterday = today;
        today = bench.day;
        for (final goal in [10, 8]) {
          await repo.editHabit(
            id,
            name: 'Water',
            kind: HabitKind.amount,
            goal: Amount.whole(goal),
            step: Amount.one,
            unit: '',
          );
        }
        await repo.addAmount(id, today, const Amount.whole(6));
        expect(await stateOn(id, yesterday), DayState.done);
        expect(await stateOn(id, today), DayState.partlyDone);
        expect((await bench.habit(id)).habit.rules, hasLength(2));
      },
    );
  });

  group('9 History', () {
    test('9.1 three logs in a day keep their times and add up', () async {
      final id = await repo.addHabit('Water', kind: HabitKind.amount);
      for (final hour in [8, 12, 18]) {
        bench.now = DateTime(2026, 12, 30, hour);
        await repo.addAmount(id, today, const Amount.whole(2));
      }
      final day = (await repo.watchDay(id, today).first)!;
      expect([for (final l in day.logs) l.loggedAt.hour], [8, 12, 18]);
      expect(day.total.total, const Amount.whole(6));
    });

    test('9.2 every record has its own id and an edit time', () async {
      final id = await repo.addHabit('Water', kind: HabitKind.amount);
      final a = await repo.addAmount(id, today, Amount.one);
      final b = await repo.addAmount(id, today, Amount.one);
      bench.now = bench.now.add(const Duration(minutes: 5));
      await repo.removeLog(b);
      final logs = {
        for (final l in await bench.db.select(bench.db.logs).get()) l.id: l,
      };
      expect(a, isNot(b));
      expect(logs[b]!.updatedAt, greaterThan(logs[b]!.createdAt));
      expect(logs[a]!.updatedAt, logs[a]!.createdAt);
    });

    test('9.3 a tick keeps its day and time after a time zone change', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, today);
      final log = (await bench.liveLogs()).single;
      // Rewrite it as logged at 9 AM in Perth, eight hours ahead of UTC. The
      // machine running this test is in another zone, as the phone would be.
      await bench.db.customStatement(
        'UPDATE logs SET logged_at = ?, utc_offset_minutes = 480 WHERE id = ?',
        [DateTime.utc(2026, 12, 30, 1).millisecondsSinceEpoch, log.id],
      );
      final day = (await repo.watchDay(id, today).first)!;
      expect(day.logs.single.loggedAt.hour, 9);
      expect(log.day, today.number);
    });
  });

  group('Count', () {
    test('today is not a miss until it ends', () async {
      final id = await repo.addHabit('Read');
      expect(await count(id), (done: 0, of: 0));
      for (var i = 1; i <= 3; i++) {
        await repo.toggle(id, today - i);
      }
      expect(await count(id), (done: 3, of: 3));
      await repo.toggle(id, today);
      expect(await count(id), (done: 4, of: 4));
    });
  });
}
