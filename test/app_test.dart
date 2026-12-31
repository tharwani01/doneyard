import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:doneyard/l10n/app_localizations.dart';
import 'package:doneyard/ui/app_scope.dart';
import 'package:doneyard/ui/screens/today_screen.dart';
import 'package:doneyard/ui/theme.dart';
import 'package:doneyard/ui/widgets/tick_space.dart';
import 'package:doneyard/ui/screens/habit_screen.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  Future<void> addWater(Bench bench, {int step = 250}) =>
      bench.repository.addHabit(
        'Water',
        kind: HabitKind.amount,
        goal: const Amount.whole(2000),
        step: Amount.whole(step),
        unit: 'ml',
      );

  group('Quick add', () {
    appTest('1.1 a name is enough', (tester, bench) async {
      await tester.openApp(bench);
      await tester.tap(find.text('Add a habit'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Habit name'), 'Read');
      await tester.tap(find.text('Add habit'));
      await tester.pumpAndSettle();
      expect(tickOf('Read'), findsOneWidget);
      expect(find.text('1 to do'), findsOneWidget);
    });

    appTest('1.2 an empty name is explained', (tester, bench) async {
      await tester.openApp(bench);
      await tester.tap(find.text('Add a habit'));
      await tester.pumpAndSettle();
      for (final name in ['', '   ']) {
        await tester.enterText(field('Habit name'), name);
        await tester.tap(find.text('Add habit'));
        await tester.pumpAndSettle();
        expect(find.text('Type a name first.'), findsOneWidget);
      }
      expect(await bench.db.select(bench.db.habits).get(), isEmpty);
    });

    appTest('4 more options add an amount habit', (tester, bench) async {
      await tester.openApp(bench);
      await tester.tap(find.text('Add a habit'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Habit name'), 'Water');
      await tester.tap(find.text('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amount'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Goal'), '-8');
      await tester.ensureVisible(find.text('Add habit'));
      await tester.tap(find.text('Add habit'));
      await tester.pumpAndSettle();
      expect(find.text('Use a number above zero.'), findsOneWidget);
      await tester.enterText(field('Goal'), '8');
      await tester.enterText(field('Unit'), 'glasses');
      await tester.ensureVisible(find.text('Add habit'));
      await tester.tap(find.text('Add habit'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 8 glasses'), findsOneWidget);
    });
  });

  group('Ticking', () {
    appTest('2.1 and 2.2 tap to tick, tap again to undo', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.tap(tickOf('Read'));
      await tester.pumpAndSettle();
      expect(find.text('All done'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(await bench.liveLogs(), hasLength(1));
      await tester.tap(tickOf('Read'));
      await tester.pumpAndSettle();
      expect(find.text('1 to do'), findsOneWidget);
      expect(await bench.liveLogs(), isEmpty);
    });

    appTest('2.3 holding opens the details and ticks nothing', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.longPress(tickOf('Read'));
      await tester.pumpAndSettle();
      expect(find.text('Mark done'), findsOneWidget);
      expect(await bench.liveLogs(), isEmpty);
    });

    appTest('2.5 ten fast taps end unticked', (tester, bench) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      for (var i = 0; i < 10; i++) {
        await tester.tap(tickOf('Read'));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text('1 to do'), findsOneWidget);
      expect(await bench.liveLogs(), isEmpty);
    });

    appTest('2.6 the name opens the page and logs nothing', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitScreen), findsOneWidget);
      expect(await bench.liveLogs(), isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(tickOf('Read'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitScreen), findsNothing);
      expect(await bench.liveLogs(), hasLength(1));
    });

    appTest('3 yesterday can be fixed from the week strip', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.tap(find.text('29'));
      await tester.pumpAndSettle();
      expect(find.text('Tuesday 29 December'), findsOneWidget);
      await tester.tap(tickOf('Read'));
      await tester.pumpAndSettle();
      expect((await bench.liveLogs()).single.day, (bench.day - 1).number);
      await tester.tap(find.text('Back to today'));
      await tester.pumpAndSettle();
      expect(find.text('1 to do'), findsOneWidget);
    });

    appTest('3 the calendar fixes a day and refuses tomorrow', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('31'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('31'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Mark done'), findsNothing);
      await tester.tap(find.text('15'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark done'));
      await tester.pumpAndSettle();
      expect((await bench.liveLogs()).single.day, (bench.day - 15).number);
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('of 15 days'), findsOneWidget);
    });
  });

  group('Plus button', () {
    appTest('5.1 two taps add 500 ml with no keyboard', (tester, bench) async {
      await addWater(bench);
      await tester.openApp(bench);
      await tester.tap(tickOf('Water'));
      await tester.pumpAndSettle();
      await tester.tap(tickOf('Water'));
      await tester.pumpAndSettle();
      expect(find.text('500 of 2,000 ml'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    appTest('5.2 undo removes only the last step', (tester, bench) async {
      await addWater(bench);
      await tester.openApp(bench);
      for (var i = 0; i < 2; i++) {
        await tester.tap(tickOf('Water'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('250 of 2,000 ml'), findsOneWidget);
    });

    appTest('5.3 undo shows for 5 seconds', (tester, bench) async {
      await addWater(bench);
      await tester.openApp(bench);
      await tester.tap(tickOf('Water'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 4500));
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    appTest('5.3 undo stays longer with a screen reader', (
      tester,
      bench,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await addWater(bench);
      await tester.openApp(bench);
      await tester.tap(tickOf('Water'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 20));
      expect(find.text('Undo'), findsOneWidget);
    });

    appTest('4.4 bad amounts are refused in the day details', (
      tester,
      bench,
    ) async {
      await addWater(bench);
      await tester.openApp(bench);
      await tester.longPress(tickOf('Water'));
      await tester.pumpAndSettle();
      for (final (typed, message) in [
        ('-3', 'Use a number above zero.'),
        ('abc', 'Use digits only, such as 8 or 1.5.'),
        ('12345678901234567890', 'That number is too large. '),
      ]) {
        await tester.enterText(field('Add an amount'), typed);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(find.textContaining(message), findsOneWidget);
      }
      expect(await bench.liveLogs(), isEmpty);
      await tester.enterText(field('Add an amount'), '330');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('330 ml'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove 330 ml'));
      await tester.pumpAndSettle();
      expect(await bench.liveLogs(), isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(await bench.liveLogs(), hasLength(1));
    });
  });

  group('Day end', () {
    appTest('6.3 a new day end applies without a restart', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      expect(find.text('Wednesday 30 December'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day ends at'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('3:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Tuesday 29 December'), findsOneWidget);
    }, now: DateTime(2026, 12, 30, 1));

    appTest('6.4 the list moves to the new day by itself', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      bench.now = DateTime(2026, 12, 31);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Thursday 31 December'), findsOneWidget);
    }, now: DateTime(2026, 12, 30, 23, 59, 30));
  });

  group('Manage', () {
    appTest('7 a note is saved when the sheet closes', (tester, bench) async {
      final id = await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      await tester.longPress(tickOf('Read'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Note'), 'Two chapters');
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      final day = await bench.repository.watchDay(id, bench.day).first;
      expect(day!.note, 'Two chapters');
    });

    appTest('8.2 the new order survives a restart', (tester, bench) async {
      for (final name in ['One', 'Two', 'Three']) {
        await bench.repository.addHabit(name);
      }
      await tester.openApp(bench);
      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_handle_rounded).last),
      );
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await tester.closeApp();
      await tester.openApp(bench);
      expect(
        tester.getTopLeft(find.text('Three')).dy,
        lessThan(tester.getTopLeft(find.text('One')).dy),
      );
    });

    appTest('8.4 deleting offers undo', (tester, bench) async {
      final id = await bench.repository.addHabit('Read');
      await bench.repository.toggle(id, bench.day);
      await tester.openApp(bench);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Delete'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(tickOf('Read'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tickOf('Read'), findsOneWidget);
      expect(find.text('All done'), findsOneWidget);
    });
  });

  group('Every sprint', () {
    Future<void> fill(Bench bench) async {
      await bench.repository.addHabit('Practise the guitar before dinner');
      await addWater(bench);
      final old = await bench.repository.addHabit('Read');
      await bench.repository.toggle(old, bench.day - 5);
      await bench.repository.setNote(old, bench.day - 5, 'A note to read');
      await fillEveryKind(bench);
    }

    /// Visits every screen. Any overflow fails the test by itself.
    Future<void> tour(WidgetTester tester, Bench bench) async {
      await tester.scrollUntilVisible(
        tickOf('Water'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(tickOf('Water'));
      await tester.pumpAndSettle();
      await tester.longPress(tickOf('Water'));
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsWidgets);
      Navigator.pop(tester.element(find.text('Close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      final read = tester.element(find.byType(NavigationBar));
      final habits = await bench.db.select(bench.db.habits).get();
      openHabit(read, habits.firstWhere((h) => h.name == 'Read').id);
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
    }

    for (final (name, size, scale) in [
      ('E8 200% text', const Size(390, 844), 2.0),
      ('E8 200% text on a small phone', const Size(320, 568), 2.0),
      ('a tablet', const Size(1280, 800), 1.0),
    ]) {
      appTest('$name does not overflow', (tester, bench) async {
        await fill(bench);
        await tester.openApp(bench, size: size, textScale: scale);
        await tour(tester, bench);
      });
    }

    appTest('E9 E11 tap targets, labels and contrast in both themes', (
      tester,
      bench,
    ) async {
      final semantics = tester.ensureSemantics();
      await fill(bench);
      for (final theme in ['light', 'dark']) {
        await bench.repository.setSetting('theme', theme);
        await tester.openApp(bench);
        await tester.tap(tickOf('Read'));
        await tester.pumpAndSettle();
        for (final tab in ['Today', 'Habits', 'Settings']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        await tester.closeApp();
      }
      semantics.dispose();
    });

    appTest('E7 the tick space says its habit, state and action', (
      tester,
      bench,
    ) async {
      final semantics = tester.ensureSemantics();
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      final node = tester.getSemantics(find.bySemanticsLabel('Read, not done'));
      expect(node.hintOverrides?.onTapHint, 'tick');
      node.owner!.performAction(node.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Read, done'), findsOneWidget);
      semantics.dispose();
    });

    appTest('E11 follows the phone between light and dark', (
      tester,
      bench,
    ) async {
      await bench.repository.addHabit('Read');
      await tester.openApp(bench);
      Brightness shown() =>
          Theme.of(tester.element(find.text('Read'))).brightness;
      expect(shown(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(shown(), Brightness.dark);
    });

    appTest('E12 the tick space moves to the left in right-to-left layouts', (
      tester,
      bench,
    ) async {
      final id = await bench.repository.addHabit('Read');
      final item = await bench.habit(id);
      await tester.pumpWidget(
        AppScope(
          repository: bench.repository,
          clock: () => bench.now,
          builder: (_) => MaterialApp(
            theme: buildTheme(Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: HabitRow(
                item: item,
                day: bench.day,
                today: bench.day,
                corners: BorderRadius.zero,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(tickOf('Read')).dx,
        lessThan(tester.getCenter(find.text('Read')).dx),
      );
    });

    appTest('E6 200 habits scroll and tick', (tester, bench) async {
      for (var i = 0; i < 200; i++) {
        await bench.repository.addHabit('Habit $i');
      }
      await tester.openApp(bench);
      await tester.fling(find.byType(Scrollable), const Offset(0, -4000), 6000);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TickSpace).at(2));
      await tester.pumpAndSettle();
      expect(await bench.liveLogs(), hasLength(1));
    });
  });
}
