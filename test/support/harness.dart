import 'package:doneyard/ui/app.dart';
import 'package:doneyard/ui/widgets/tick_space.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'bench.dart';

export 'bench.dart';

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
