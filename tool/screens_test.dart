// Draws the main screens to docs/screens. Run it after changing how the app
// looks:
//
//   flutter test tool/screens_test.dart --update-goldens
import 'dart:io';

import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/habit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/harness.dart';

Future<void> _loadFonts() async {
  final sdk = File(Platform.resolvedExecutable).parent.path;
  final icons = Directory(sdk.split('/bin/').first)
      .listSync(recursive: true)
      .whereType<File>()
      .firstWhere((f) => f.path.endsWith('MaterialIcons-Regular.otf'));
  for (final (family, file) in [
    ('Google Sans Flex', File('assets/fonts/GoogleSansFlex.ttf')),
    ('MaterialIcons', icons),
  ]) {
    final bytes = file.readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

Future<void> _fill(Bench bench) async {
  final repo = bench.repository;
  final today = bench.day;
  final stretch = await repo.addHabit('Stretch');
  final water = await repo.addHabit(
    'Drink water',
    kind: HabitKind.amount,
    goal: const Amount.whole(8),
    unit: 'glasses',
  );
  final read = await repo.addHabit(
    'Read',
    kind: HabitKind.time,
    goal: const Amount.whole(30),
    step: const Amount.whole(10),
  );
  final family = await repo.addHabit('Call family');
  for (var i = 1; i <= 45; i++) {
    if (i % 5 != 3) await repo.toggle(stretch, today - i);
    await repo.addAmount(water, today - i, Amount.whole(i % 6 == 2 ? 5 : 8));
    if (i % 7 != 4) {
      await repo.addAmount(read, today - i, const Amount.whole(30));
    }
    if (i % 4 != 2) await repo.toggle(family, today - i);
  }
  await repo.toggle(stretch, today);
  await repo.addAmount(water, today, const Amount.whole(3));
  await repo.setNote(water, today - 2, 'Forgot my bottle at work');
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shoot(WidgetTester tester, String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/screens/$name.png'),
  );

  for (final theme in ['light', 'dark']) {
    appTest('today, $theme', (tester, bench) async {
      await _fill(bench);
      await bench.repository.setSetting('theme', theme);
      await tester.openApp(bench, pixelRatio: 2);
      await shoot(tester, 'today-$theme');
      await tester.longPress(tickOf('Drink water'));
      await tester.pumpAndSettle();
      await shoot(tester, 'day-$theme');
    });
  }

  appTest('habit page', (tester, bench) async {
    await _fill(bench);
    await tester.openApp(bench, pixelRatio: 2);
    await tester.tap(find.text('Drink water'));
    await tester.pumpAndSettle();
    await shoot(tester, 'habit');
  });

  appTest('habits and settings', (tester, bench) async {
    await _fill(bench);
    await tester.openApp(bench, pixelRatio: 2);
    await tester.tap(find.text('Habits'));
    await tester.pumpAndSettle();
    await shoot(tester, 'habits');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await shoot(tester, 'settings');
  });

  appTest('large text', (tester, bench) async {
    await _fill(bench);
    await tester.openApp(bench, pixelRatio: 2, textScale: 2);
    await shoot(tester, 'today-large-text');
  });
}
