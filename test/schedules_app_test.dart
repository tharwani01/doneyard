import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:doneyard/domain/history.dart';
import 'package:doneyard/domain/schedule.dart';
import 'package:doneyard/ui/screens/habit_screen.dart';
import 'package:doneyard/ui/widgets/value_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

/// Test plan features 10 to 18 and 55, on the screens. 30 December 2026 is a
/// Wednesday.
void main() {
  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openForm(WidgetTester tester, Bench bench, String name) async {
    await tester.openApp(bench);
    await press(tester, find.text('Add a habit'));
    await tester.enterText(field('Habit name'), name);
    await press(tester, find.text('More options'));
  }

  Future<HabitHistory> only(Bench bench) async {
    final row = await bench.db.select(bench.db.habits).getSingle();
    return bench.habit(row.id);
  }

  group('10 Choosing a schedule', () {
    appTest('chosen days, with none refused', (tester, bench) async {
      await openForm(tester, bench, 'Gym');
      await press(tester, find.text('Chosen days'));
      for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
        await press(tester, find.text(day));
      }
      await press(tester, find.text('Add habit'));
      expect(find.text('Pick at least one day.'), findsOneWidget);
      await press(tester, find.text('Tue'));
      await press(tester, find.text('Add habit'));
      expect((await only(bench)).habit.currentRule.schedule, ChosenDays({2}));
      // Wednesday is a rest day, so it waits under the list.
      expect(find.text('Nothing due'), findsOneWidget);
      expect(tickOf('Gym'), findsNothing);
      await press(tester, find.text('Not due today (1)'));
      expect(find.textContaining('Next on Tue'), findsOneWidget);
      await tester.tap(tickOf('Gym'));
      await tester.pumpAndSettle();
      expect(
        (await only(bench)).stateOn(bench.day, today: bench.day),
        DayState.extra,
      );
      expect(find.text('Not due today (1)'), findsNothing);
    });

    appTest('times a week explains a number it cannot use', (
      tester,
      bench,
    ) async {
      await openForm(tester, bench, 'Run');
      await press(tester, find.text('Times a week'));
      await tester.enterText(field('Times a week'), '9');
      await press(tester, find.text('Add habit'));
      expect(find.text('Use a whole number from 1 to 6.'), findsOneWidget);
      await tester.enterText(field('Times a week'), '2');
      await press(tester, find.text('Add habit'));
      expect(find.text('0 of 2 this week'), findsOneWidget);
      await tester.tap(tickOf('Run'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 this week'), findsOneWidget);
      await tester.tap(find.text('29'));
      await tester.pumpAndSettle();
      await tester.tap(tickOf('Run'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2, done this week'), findsOneWidget);
    });

    appTest('editing keeps the start date and the last-time choice', (
      tester,
      bench,
    ) async {
      final id = await bench.repository.addHabit(
        'Plants',
        schedule: EveryFewDays(3, start: bench.day - 1, fromLastDone: true),
      );
      await tester.openApp(bench);
      await press(tester, find.text('Plants'));
      await press(tester, find.text('Edit'));
      expect(find.textContaining('Starts on 29 Dec'), findsOneWidget);
      await tester.enterText(field('Habit name'), 'Ferns');
      await tester.pumpAndSettle();
      await press(tester, find.text('Save'));
      final habit = (await bench.habit(id)).habit;
      expect(habit.name, 'Ferns');
      expect(habit.rules, hasLength(1));
    });
  });

  appTest('11 the first day of the week comes from the phone, then the '
      'setting', (tester, bench) async {
    final id = await bench.repository.addHabit(
      'Run',
      schedule: const TimesAPeriod(2, GoalPeriod.week),
    );
    await tester.openApp(bench, locale: const Locale('en', 'US'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    ChoiceChip chip(String day) =>
        tester.widget(find.widgetWithText(ChoiceChip, day));
    expect(chip('Sunday').selected, isTrue);
    await press(tester, find.text('Saturday'));
    expect(chip('Saturday').selected, isTrue);
    expect((await bench.habit(id)).habit.currentRule.weekStart, 6);
  });

  appTest('12.1 the old result stays beside the new count', (
    tester,
    bench,
  ) async {
    final repo = bench.repository;
    bench.now = DateTime(2027, 1, 4, 10);
    final id = await repo.addHabit(
      'Run',
      schedule: const TimesAPeriod(3, GoalPeriod.week),
    );
    bench.now = DateTime(2027, 1, 20, 10);
    for (final day in [4, 5, 6, 11, 12, 13]) {
      await repo.toggle(id, Day.of(2027, 1, day));
    }
    await repo.editHabit(
      id,
      name: 'Run',
      kind: HabitKind.yesNo,
      goal: Amount.one,
      step: Amount.one,
      unit: '',
    );
    await tester.openApp(bench);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.text('Before 20 January: 2 of 2 weeks'), findsOneWidget);
  });

  appTest('13 a weekly total fills one ring', (tester, bench) async {
    await bench.repository.addHabit(
      'Walk',
      kind: HabitKind.time,
      goal: const Amount.whole(150),
      step: const Amount.whole(50),
      period: GoalPeriod.week,
    );
    await tester.openApp(bench);
    for (final text in [
      '50 of 150 min this week',
      '100 of 150 min this week',
      '150 of 150 min, done this week',
    ]) {
      await tester.tap(tickOf('Walk'));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  appTest('14 skipping from the day details, then ticking after all', (
    tester,
    bench,
  ) async {
    final id = await bench.repository.addHabit('Read');
    await tester.openApp(bench);
    await tester.longPress(tickOf('Read'));
    await tester.pumpAndSettle();
    await press(tester, find.text('Sick'));
    await press(tester, find.text('Close'));
    expect(find.text('Skipped, sick'), findsOneWidget);
    expect(find.text('Nothing due'), findsOneWidget);
    await tester.tap(tickOf('Read'));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsOneWidget);
    expect((await bench.habit(id)).on(bench.day).skip, isNull);
  });

  group('15 Pause', () {
    appTest('one habit, until Monday, then early', (tester, bench) async {
      final id = await bench.repository.addHabit('Read');
      await bench.repository.addHabit('Write');
      await tester.openApp(bench);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      await press(tester, find.text('Pause'));
      await press(tester, find.text('Until Monday 4 January'));
      expect(find.text('Paused until Monday 4 January'), findsOneWidget);
      expect(
        (await bench.habit(id)).habit.pauses.single.until,
        Day.of(2027, 1, 4),
      );
      await press(tester, find.text('Start again'));
      expect(find.textContaining('Paused until'), findsNothing);
      expect(
        (await bench.habit(id)).stateOn(bench.day, today: bench.day),
        DayState.open,
      );
    });

    appTest('every habit at once', (tester, bench) async {
      await bench.repository.addHabit('Read');
      await bench.repository.addHabit('Write');
      await tester.openApp(bench);
      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();
      await press(tester, find.text('Pause all habits'));
      await press(tester, find.text('Until Monday 4 January'));
      expect(find.textContaining('Paused until Mon'), findsNWidgets(2));
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Not due today (2)'), findsOneWidget);
      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();
      await press(tester, find.text('Start all habits again'));
      expect(find.textContaining('Paused until'), findsNothing);
    });
  });

  appTest('16 a limit is within, then over, and undo works', (
    tester,
    bench,
  ) async {
    await bench.repository.addHabit(
      'Coffee',
      kind: HabitKind.limit,
      goal: const Amount.whole(2),
      unit: 'cups',
    );
    await tester.openApp(bench);
    expect(find.text('Not logged, at most 2 cups'), findsOneWidget);
    await tester.longPress(tickOf('Coffee'));
    await tester.pumpAndSettle();
    await press(tester, find.text('None that day'));
    expect(find.text('0 of at most 2 cups'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(tickOf('Coffee'));
      await tester.pumpAndSettle();
    }
    expect(find.text('3 of at most 2 cups'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('2 of at most 2 cups'), findsOneWidget);
  });

  appTest('17 a slip keeps the days before it in view', (tester, bench) async {
    final id = await bench.repository.addHabit('Nails', kind: HabitKind.quit);
    bench.now = DateTime(2027, 2, 28, 10);
    await tester.openApp(bench);
    await tester.tap(find.text('Nails'));
    await tester.pumpAndSettle();
    expect(find.text('days, with no slip logged'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(tickOf('Nails'));
    await tester.pumpAndSettle();
    expect(find.text('Slip logged today'), findsOneWidget);
    await tester.tap(find.text('Nails'));
    await tester.pumpAndSettle();
    expect(find.text('Before that: 60 days'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await bench.habit(id)).slips(today: bench.day).last, isNull);
  });

  appTest('55.1 a tracked number is typed, charted and never judged', (
    tester,
    bench,
  ) async {
    await bench.repository.addHabit(
      'Weight',
      kind: HabitKind.track,
      unit: 'kg',
    );
    await tester.openApp(bench);
    expect(find.text('Nothing due'), findsOneWidget);
    await tester.tap(tickOf('Weight'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Number, in kg'), '72.1');
    await press(tester, find.text('Log').last);
    await press(tester, find.text('Close'));
    expect(find.textContaining('Last: 72.1 kg'), findsOneWidget);
    await tester.tap(find.text('Weight'));
    await tester.pumpAndSettle();
    expect(find.byType(ValueChart), findsOneWidget);
    expect(find.text('72.1'), findsOneWidget);
    expect(find.text('Missed'), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(320, 568), 2.0),
  ]) {
    appTest('E8 E9 every kind of page fits at ${scale}x on ${size.width}', (
      tester,
      bench,
    ) async {
      final semantics = tester.ensureSemantics();
      await fillEveryKind(bench);
      await tester.openApp(bench, size: size, textScale: scale);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      final home = tester.element(find.byType(NavigationBar));
      for (final habit in await bench.db.select(bench.db.habits).get()) {
        openHabit(home, habit.id);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.drag(find.byType(ListView).last, const Offset(0, 9000));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      semantics.dispose();
    });
  }
}
