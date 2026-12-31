import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:doneyard/domain/history.dart';
import 'package:doneyard/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bench.dart';

/// Test plan features 10 to 18 and 55. Dates are real: 4 January 2027 is a
/// Monday, and weeks start on Monday unless a test says otherwise.
void main() {
  late Bench bench;
  late HabitRepository repo;

  Day jan(int day) => Day.of(2027, 1, day);
  Day feb(int day) => Day.of(2027, 2, day);
  void goTo(Day day, [int hour = 10]) {
    final d = day.date;
    bench.now = DateTime(d.year, d.month, d.day, hour);
  }

  setUp(() {
    bench = Bench(DateTime(2027, 1, 4, 10));
    repo = bench.repository;
  });
  tearDown(() => bench.db.close());

  Future<void> tick(String id, Iterable<Day> days) async {
    for (final day in days) {
      if (day > bench.day) goTo(day);
      await repo.toggle(id, day);
    }
  }

  Future<DayState> stateOn(String id, Day day) async =>
      (await bench.habit(id)).stateOn(day, today: bench.day);

  Future<List<DayState>> states(String id, Day first, Day last) async {
    final habit = await bench.habit(id);
    return [
      for (var d = first; d <= last; d += 1) habit.stateOn(d, today: bench.day),
    ];
  }

  Future<String> count(String id) async {
    final c = (await bench.habit(id)).count(today: bench.day);
    return '${c.done} of ${c.of} ${c.unit.name}'
        '${c.notLogged > 0 ? ', ${c.notLogged} not logged' : ''}';
  }

  Future<String> period(String id, Day day) async {
    final p = (await bench.habit(id)).periodOn(day)!;
    return '${p.done.thousandths / 1000} of ${p.goal.thousandths ~/ 1000}'
        '${p.met ? ', met' : ''}';
  }

  final workdays = ChosenDays({1, 2, 3, 4, 5});
  const twiceAWeek = TimesAPeriod(2, GoalPeriod.week);

  Future<void> edit(
    String id, {
    HabitKind kind = HabitKind.yesNo,
    Amount goal = Amount.one,
    String unit = '',
    GoalPeriod period = GoalPeriod.day,
    Schedule schedule = const EveryDay(),
  }) => repo.editHabit(
    id,
    name: 'Habit',
    kind: kind,
    goal: goal,
    step: Amount.one,
    unit: unit,
    period: period,
    schedule: schedule,
  );

  group('10 Flexible schedules', () {
    test('10.1 the weekend is rest, with no misses', () async {
      final id = await repo.addHabit('Gym', schedule: workdays);
      await tick(id, [for (var i = 4; i <= 8; i++) jan(i)]);
      goTo(jan(11));
      expect(await states(id, jan(9), jan(10)), [DayState.rest, DayState.rest]);
      expect(await count(id), '5 of 5 days');
    });

    test('10.2 a tick on Saturday is extra and changes no count', () async {
      final id = await repo.addHabit('Gym', schedule: workdays);
      await tick(id, [jan(4), jan(5)]);
      goTo(jan(9));
      final before = await count(id);
      await repo.toggle(id, jan(9));
      expect(await stateOn(id, jan(9)), DayState.extra);
      expect(before, '2 of 5 days');
      expect(await count(id), before);
    });

    test('10.3 every 3 days keeps its dates when one is done late', () async {
      final id = await repo.addHabit(
        'Water plants',
        schedule: EveryFewDays(3, start: jan(4)),
      );
      await tick(id, [jan(4), jan(8)]);
      goTo(jan(14));
      expect(await states(id, jan(4), jan(13)), [
        DayState.done,
        DayState.rest,
        DayState.rest,
        DayState.missed,
        DayState.extra,
        DayState.rest,
        DayState.missed,
        DayState.rest,
        DayState.rest,
        DayState.missed,
      ]);
      expect(await count(id), '1 of 4 days');
    });

    test('10.4 four times a month starts again in March', () async {
      final id = await repo.addHabit(
        'Call',
        schedule: const TimesAPeriod(4, GoalPeriod.month),
      );
      await tick(id, [feb(1), feb(2), feb(20), feb(28)]);
      goTo(Day.of(2027, 3, 1));
      expect(await period(id, feb(10)), '4.0 of 4, met');
      expect(await period(id, bench.day), '0.0 of 4');
    });

    test('10.5 from the last time done, the next date moves', () async {
      final id = await repo.addHabit(
        'Water plants',
        schedule: EveryFewDays(3, start: jan(4), fromLastDone: true),
      );
      await tick(id, [jan(4)]);
      goTo(jan(8));
      final late = await bench.habit(id);
      expect(late.stateOn(jan(7), today: jan(8)), DayState.missed);
      expect(late.isTask(jan(8), today: jan(8)), isTrue);
      await repo.toggle(id, jan(8));
      expect((await bench.habit(id)).nextDue(today: jan(8)), jan(11));
      goTo(jan(11));
      expect(await stateOn(id, jan(11)), DayState.open);
      expect(await states(id, jan(8), jan(10)), [
        DayState.done,
        DayState.rest,
        DayState.rest,
      ]);
      expect(await count(id), '2 of 3 days');
      // Never doing it again is a miss every third day, not a single one.
      goTo(jan(21));
      expect(await count(id), '2 of 7 days');
    });

    test('10.5 a first time in the future is waited for', () async {
      goTo(jan(4));
      const every = 3;
      final id = await repo.addHabit(
        'Water plants',
        schedule: EveryFewDays(every, start: jan(20), fromLastDone: true),
      );
      expect((await bench.habit(id)).nextDue(today: jan(4)), jan(20));
      await tick(id, [jan(5)]);
      goTo(jan(12));
      final waiting = await bench.habit(id);
      expect(waiting.nextDue(today: jan(12)), jan(20));
      expect(waiting.isTask(jan(12), today: jan(12)), isFalse);
      expect(waiting.stateOn(jan(8), today: jan(12)), DayState.rest);
    });

    test('10.6 the 31st is the last day of short months', () async {
      final id = await repo.addHabit(
        'Pay rent',
        schedule: const DayOfMonth(31),
      );
      goTo(Day.of(2027, 5, 2));
      final habit = await bench.habit(id);
      expect(
        [
          for (var d = jan(4); d < bench.day; d += 1)
            if (habit.stateOn(d, today: bench.day) == DayState.missed) d,
        ],
        [jan(31), feb(28), Day.of(2027, 3, 31), Day.of(2027, 4, 30)],
      );
      expect(const DayOfMonth(31).isOn(Day.of(2028, 2, 29)), isTrue);
      expect(await count(id), '0 of 4 times');
    });

    test('10.7 every 90 days crosses the end of the year', () async {
      final id = await repo.addHabit(
        'Filter',
        schedule: EveryFewDays(90, start: jan(4)),
      );
      goTo(Day.of(2028, 1, 10));
      final habit = await bench.habit(id);
      expect(
        [
          for (var d = jan(4); d < bench.day; d += 1)
            if (habit.stateOn(d, today: bench.day) == DayState.missed) d,
        ],
        [
          jan(4),
          Day.of(2027, 4, 4),
          Day.of(2027, 7, 3),
          Day.of(2027, 10, 1),
          Day.of(2027, 12, 30),
        ],
      );
      expect(habit.nextDue(today: bench.day), Day.of(2028, 3, 29));
    });

    test('a start date ahead asks for nothing before it', () async {
      final id = await repo.addHabit(
        'Filter',
        schedule: EveryFewDays(3, start: jan(10)),
      );
      goTo(jan(11));
      expect(await states(id, jan(4), jan(9)), everyElement(DayState.rest));
      expect(await stateOn(id, jan(10)), DayState.missed);
    });

    test('19.3 only the days that were due are counted', () async {
      final id = await repo.addHabit('Gym', schedule: workdays);
      goTo(feb(7));
      final due = [
        for (var d = jan(9); d <= feb(7); d += 1)
          if (d.weekday <= 5) d,
      ];
      await tick(id, due.take(16));
      expect(await count(id), '16 of 20 days');
    });
  });

  group('11 Real calendar weeks', () {
    final everySixDays = [
      jan(4),
      jan(10),
      jan(16),
      jan(22),
      jan(28),
      feb(3),
      feb(9),
    ];

    Future<List<bool>> met(String id, List<Day> weeks) async {
      final habit = await bench.habit(id);
      return [for (final day in weeks) habit.periodOn(day)!.met];
    }

    test('11.1 every 6 days is not twice a week', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, everySixDays);
      goTo(feb(15));
      expect(await met(id, [for (var i = 0; i < 6; i++) jan(4) + i * 7]), [
        true,
        ...List.filled(5, false),
      ]);
      expect(await period(id, jan(13)), '1.0 of 2');
      expect(await count(id), '1 of 6 weeks');
    });

    test('11.2 the same ticks with weeks from Sunday', () async {
      await repo.setWeekStart(DateTime.sunday);
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, everySixDays);
      goTo(feb(14));
      expect(await met(id, [for (var i = 0; i < 6; i++) jan(3) + i * 7]), [
        false,
        true,
        ...List.filled(4, false),
      ]);
    });

    test('11.3 and 11.5 a week in progress, then done', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [jan(4)]);
      goTo(jan(6));
      expect(await period(id, jan(6)), '1.0 of 2');
      expect(await stateOn(id, jan(5)), DayState.rest);
      expect(await count(id), '0 of 0 weeks');
      await tick(id, [jan(6)]);
      expect(await period(id, jan(6)), '2.0 of 2, met');
      expect(await count(id), '1 of 1 weeks');
      await tick(id, [jan(8)]);
      expect(await period(id, jan(8)), '3.0 of 2, met');
    });

    test('11.4 extras do not carry over', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [for (var i = 4; i <= 8; i++) jan(i)]);
      goTo(jan(18));
      expect(await count(id), '1 of 2 weeks');
    });

    test('a week that began before the habit is never a miss', () async {
      goTo(jan(9));
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      goTo(jan(12));
      expect(await count(id), '0 of 0 weeks');
      await repo.toggle(id, jan(9));
      await repo.toggle(id, jan(10));
      expect(await count(id), '1 of 1 weeks');
    });

    test('a new week start keeps finished weeks and shortens none', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [jan(4), jan(10), jan(13)]);
      await repo.setWeekStart(DateTime.sunday);
      goTo(jan(26));
      final habit = await bench.habit(id);
      final spans = {
        for (var d = jan(4); d < jan(24); d += 1)
          if (habit.periodOn(d) case final p?) (p.first, p.last),
      };
      expect(spans, [(jan(4), jan(10)), (jan(11), jan(23))]);
      expect(habit.periodOn(jan(24))!.last, jan(30));
      expect(habit.periodOn(jan(5))!.met, isTrue);
    });

    test('daily to weekly keeps Sunday weeks', () async {
      await repo.setWeekStart(DateTime.sunday);
      final id = await repo.addHabit('Run');
      goTo(jan(13));
      await edit(id, schedule: twiceAWeek);
      final p = (await bench.habit(id)).periodOn(jan(13))!;
      expect((p.first, p.last), (jan(10), jan(16)));
      expect(p.excused, isTrue);
    });
  });

  group('12 Goals with a start date', () {
    test('12.1 weeks stay met after moving to every day', () async {
      final id = await repo.addHabit(
        'Run',
        schedule: const TimesAPeriod(3, GoalPeriod.week),
      );
      await tick(id, [4, 5, 6, 11, 12, 13, 18].map(jan));
      goTo(jan(20));
      await edit(id);
      goTo(jan(22));
      final habit = await bench.habit(id);
      final before = habit.countBefore(today: bench.day)!;
      expect(before.changed, jan(20));
      expect((before.count.done, before.count.of), (2, 2));
      expect(before.count.unit, CountUnit.weeks);
      expect(await states(id, jan(18), jan(22)), [
        DayState.done,
        DayState.rest,
        DayState.missed,
        DayState.missed,
        DayState.open,
      ]);
      expect(await count(id), '0 of 2 days');
    });

    test('12.2 and 12.4 older days keep the goal they had', () async {
      final id = await repo.addHabit(
        'Water',
        kind: HabitKind.amount,
        goal: const Amount.whole(8),
      );
      for (var i = 4; i <= 31; i++) {
        goTo(jan(i));
        await repo.addAmount(id, jan(i), const Amount.whole(8));
      }
      goTo(feb(1));
      await edit(id, kind: HabitKind.amount, goal: const Amount.whole(10));
      await repo.addAmount(id, feb(1), const Amount.whole(8));
      expect(await states(id, jan(4), jan(31)), everyElement(DayState.done));
      expect(await stateOn(id, feb(1)), DayState.partlyDone);
      final log = (await repo.watchDay(id, jan(10)).first)!.logs.single;
      await repo.removeLog(log.id);
      expect(await stateOn(id, jan(10)), DayState.missed);
      await repo.addAmount(id, jan(10), const Amount.whole(8));
      expect(await stateOn(id, jan(10)), DayState.done);
    });

    test('12.3 the last change of the day is the one that counts', () async {
      final id = await repo.addHabit('Run');
      goTo(jan(6));
      await edit(id, schedule: twiceAWeek);
      await edit(id, schedule: workdays);
      final rules = (await bench.habit(id)).habit.rules;
      expect(rules, hasLength(2));
      expect(rules.last.schedule, workdays);
    });

    test('a new number applies to the week it is changed in', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [jan(4), jan(5), jan(11), jan(12)]);
      goTo(jan(13));
      await edit(id, schedule: const TimesAPeriod(3, GoalPeriod.week));
      expect(await period(id, jan(6)), '2.0 of 2, met');
      expect(await period(id, jan(13)), '2.0 of 3');
    });
  });

  group('13 Weekly and monthly totals', () {
    Future<String> walk() => repo.addHabit(
      'Walk',
      kind: HabitKind.time,
      goal: const Amount.whole(150),
      period: GoalPeriod.week,
    );

    test('13.1 60, 50 and 40 minutes meet 150, and no day is missed', () async {
      final id = await walk();
      for (final (day, minutes) in [(4, 60), (6, 50), (8, 40)]) {
        goTo(jan(day));
        await repo.addAmount(id, jan(day), Amount.whole(minutes));
      }
      goTo(jan(11));
      expect(await period(id, jan(4)), '150.0 of 150, met');
      expect(await states(id, jan(4), jan(10)), [
        DayState.logged,
        DayState.rest,
        DayState.logged,
        DayState.rest,
        DayState.logged,
        DayState.rest,
        DayState.rest,
      ]);
      expect(await count(id), '1 of 1 weeks');
    });

    test('13.2 149 is not 150', () async {
      final id = await walk();
      goTo(jan(10), 23);
      await repo.addAmount(id, jan(10), const Amount.whole(149));
      goTo(jan(11));
      expect(await period(id, jan(10)), '149.0 of 150');
      expect(await count(id), '0 of 1 weeks');
    });

    test('13.3 an hour on 1 March counts for March', () async {
      goTo(feb(1));
      final id = await repo.addHabit(
        'Practise',
        kind: HabitKind.amount,
        unit: 'hours',
        goal: const Amount.whole(10),
        period: GoalPeriod.month,
      );
      await repo.addAmount(id, feb(1), const Amount.whole(9));
      final march = Day.of(2027, 3, 1);
      goTo(march);
      await repo.addAmount(id, march, Amount.one);
      expect(await period(id, feb(28)), '9.0 of 10');
      expect(await period(id, march), '1.0 of 10');
    });
  });

  group('14 Skip a day', () {
    test('14.1 24 done, 4 missed and 2 skipped is 24 of 28', () async {
      final id = await repo.addHabit('Read');
      goTo(feb(2), 23);
      final days = [for (var i = 0; i < 30; i++) jan(4) + i];
      await tick(id, days.take(24));
      await repo.setSkip(id, days[24], SkipReason.sick);
      await repo.setSkip(id, days[25], SkipReason.travel);
      goTo(feb(3));
      expect(await count(id), '24 of 28 days');
      expect(await stateOn(id, days[24]), DayState.skipped);
    });

    test('14.3 a tick replaces the skip', () async {
      final id = await repo.addHabit('Read');
      await repo.setSkip(id, jan(4), SkipReason.sick);
      await repo.toggle(id, jan(4));
      expect(await stateOn(id, jan(4)), DayState.done);
      await repo.toggle(id, jan(4));
      expect(await stateOn(id, jan(4)), DayState.open);
    });

    test('undoing an added amount brings the skip back', () async {
      final id = await repo.addHabit('Water', kind: HabitKind.amount);
      await repo.setNote(id, jan(4), 'Flu');
      await repo.setSkip(id, jan(4), SkipReason.sick);
      final added = await repo.addAmount(id, jan(4), Amount.one);
      expect(await stateOn(id, jan(4)), DayState.done);
      await repo.undoAdd(id, jan(4), added);
      final day = (await repo.watchDay(id, jan(4)).first)!;
      expect((day.total.skip, day.note), (SkipReason.sick, 'Flu'));
    });

    test('a week with a skipped day is not called missed', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [jan(4)]);
      await repo.setSkip(id, jan(4), SkipReason.sick);
      goTo(jan(18));
      expect(await count(id), '0 of 1 weeks');
    });
  });

  group('15 Pause', () {
    test('15.1 pausing everything until Monday', () async {
      final a = await repo.addHabit('Read');
      final b = await repo.addHabit('Run', schedule: twiceAWeek);
      goTo(jan(6));
      await repo.pauseAll(until: jan(11));
      for (final id in [a, b]) {
        final habit = await bench.habit(id);
        expect(habit.stateOn(jan(6), today: jan(6)), DayState.paused);
        expect(habit.isListed(jan(6), today: jan(6)), isFalse);
      }
      goTo(jan(11));
      expect(await stateOn(a, jan(11)), DayState.open);
      expect(await count(a), '0 of 2 days');
      expect(await count(b), '0 of 0 weeks');
    });

    test('15.2 ending a pause early makes it due today', () async {
      final a = await repo.addHabit('Read');
      final b = await repo.addHabit('Write');
      await repo.pauseHabit(a, until: jan(20));
      goTo(jan(6));
      expect(await stateOn(b, jan(5)), DayState.missed);
      await repo.endPause(a);
      expect(await states(a, jan(4), jan(6)), [
        DayState.paused,
        DayState.paused,
        DayState.open,
      ]);
    });

    test('a second pause moves the end of the first', () async {
      final id = await repo.addHabit('Read');
      await repo.pauseHabit(id, until: jan(20));
      await repo.pauseHabit(id, until: jan(8));
      expect((await bench.habit(id)).habit.pauses, hasLength(1));
      expect((await bench.habit(id)).nextDue(today: jan(4)), jan(8));
    });

    test('15.3 a part-paused week is not judged as missed', () async {
      final id = await repo.addHabit('Run', schedule: twiceAWeek);
      await tick(id, [jan(4), jan(5)]);
      goTo(jan(13));
      await repo.pauseHabit(id, until: jan(20));
      goTo(jan(25));
      expect(await count(id), '1 of 1 weeks');
      goTo(jan(31));
      expect(await count(id), '1 of 1 weeks');
      goTo(feb(1));
      expect(await count(id), '1 of 2 weeks');
    });

    test('a day already done stays in the count when paused', () async {
      final id = await repo.addHabit('Read');
      await repo.toggle(id, jan(4));
      await repo.pauseHabit(id, until: jan(6));
      expect(await count(id), '1 of 1 days');
    });
  });

  group('16 and 18 Limit habits', () {
    Future<String> coffee() => repo.addHabit(
      'Coffee',
      kind: HabitKind.limit,
      goal: const Amount.whole(2),
    );

    test('16.1 two is within the limit and three is over', () async {
      final id = await coffee();
      await repo.addAmount(id, jan(4), Amount.one);
      await repo.addAmount(id, jan(4), Amount.one);
      expect(await stateOn(id, jan(4)), DayState.done);
      // It can still be passed, so today is not a success yet.
      expect(await count(id), '0 of 0 days');
      await repo.addAmount(id, jan(4), Amount.one);
      expect(await stateOn(id, jan(4)), DayState.over);
    });

    test('16.2 logging none is within the limit', () async {
      final id = await coffee();
      await repo.addAmount(id, jan(4), Amount.zero);
      goTo(jan(5));
      expect(await stateOn(id, jan(4)), DayState.done);
      expect(await count(id), '1 of 1 days');
    });

    test('18.1 blank days stay in the total and are named', () async {
      final id = await coffee();
      goTo(feb(3));
      for (var i = 0; i < 24; i++) {
        await repo.addAmount(id, jan(4) + i, Amount.whole(i < 20 ? 2 : 3));
      }
      expect(await count(id), '20 of 30 days, 6 not logged');
    });

    test('18.2 a blank week is never a success', () async {
      final id = await coffee();
      goTo(jan(11));
      expect(await count(id), '0 of 7 days, 7 not logged');
      expect(
        await states(id, jan(4), jan(10)),
        everyElement(DayState.notLogged),
      );
    });
  });

  group('17 Quit habits', () {
    Future<SlipSummary> slips(String id) async =>
        (await bench.habit(id)).slips(today: bench.day);

    test('17.1 two days since the last slip', () async {
      final id = await repo.addHabit('Nail biting', kind: HabitKind.quit);
      goTo(jan(4), 20);
      await repo.addAmount(id, jan(4), Amount.one);
      goTo(jan(6), 20);
      expect((await slips(id)).days, 2);
    });

    test('17.2 sixty clean days stay visible after a slip', () async {
      final id = await repo.addHabit('Nail biting', kind: HabitKind.quit);
      goTo(jan(4) + 60);
      expect((await slips(id)).days, 60);
      expect((await slips(id)).last, isNull);
      await repo.addAmount(id, bench.day, Amount.one);
      final after = await slips(id);
      expect((after.days, after.before, after.longest), (0, 60, 60));
    });

    test('17.3 a slip filled in later counts from its own day', () async {
      final id = await repo.addHabit('Nail biting', kind: HabitKind.quit);
      goTo(jan(20));
      await repo.addAmount(id, jan(17), Amount.one);
      await repo.addAmount(id, jan(18), Amount.zero);
      expect((await slips(id)).days, 3);
      expect(await states(id, jan(16), jan(18)), [
        DayState.rest,
        DayState.over,
        DayState.done,
      ]);
    });
  });

  test('55.1 tracked days are never done or missed', () async {
    final id = await repo.addHabit('Weight', kind: HabitKind.track, unit: 'kg');
    await repo.addAmount(id, jan(4), const Amount(72500));
    goTo(jan(4), 20);
    await repo.addAmount(id, jan(4), const Amount(72100));
    goTo(jan(7));
    await repo.addAmount(id, jan(6), const Amount(71900));
    expect(await states(id, jan(4), jan(7)), [
      DayState.logged,
      DayState.rest,
      DayState.logged,
      DayState.rest,
    ]);
    final habit = await bench.habit(id);
    expect(
      [for (final v in habit.values()) v.value.thousandths],
      [72100, 71900],
    );
    expect(habit.isTask(jan(7), today: jan(7)), isFalse);
    expect(await count(id), '0 of 0 days');
  });

  test('the list judges a day the same way as the habit page', () async {
    await repo.setWeekStart(DateTime.sunday);
    final ids = [
      await repo.addHabit('Daily'),
      await repo.addHabit('Twice', schedule: twiceAWeek),
      await repo.addHabit(
        'Monthly',
        schedule: const TimesAPeriod(4, GoalPeriod.month),
      ),
      await repo.addHabit(
        'Plants',
        schedule: EveryFewDays(9, start: jan(4), fromLastDone: true),
      ),
    ];
    for (final (i, id) in ids.indexed) {
      await tick(id, [jan(5), jan(12 + i), jan(20 + i)]);
    }
    await repo.setWeekStart(DateTime.monday);
    goTo(jan(31));
    final list = await repo
        .watchHabits(first: bench.day - 6, last: bench.day)
        .first;
    for (final row in list) {
      final page = await bench.habit(row.habit.id);
      for (var d = bench.day - 6; d <= bench.day; d += 1) {
        expect(
          row.stateOn(d, today: bench.day),
          page.stateOn(d, today: bench.day),
        );
        expect(
          row.isTask(d, today: bench.day),
          page.isTask(d, today: bench.day),
        );
        expect(row.periodOn(d)?.done, page.periodOn(d)?.done);
      }
    }
  });
}
