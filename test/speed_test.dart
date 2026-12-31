import 'package:flutter_test/flutter_test.dart';

import 'support/bench.dart';

void main() {
  test('E6 the Today list loads fast with 200 habits and 10 years', () async {
    final bench = Bench();
    for (var i = 0; i < 200; i++) {
      await bench.repository.addHabit('Habit $i');
    }
    await bench.db.customStatement(
      '''
      WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < 3649)
      INSERT INTO logs (id, habit_id, day, amount, logged_at,
                        utc_offset_minutes, created_at, updated_at)
      SELECT h.id || n.i, h.id, ? - n.i, 1000, 0, 0, 0, 0 FROM habits h, n
      ''',
      [bench.day.number],
    );
    final watch = Stopwatch()..start();
    final list = await bench.repository
        .watchHabits(first: bench.day - 6, last: bench.day)
        .first;
    watch.stop();
    expect(list, hasLength(200));
    // A week of days, and the two weeks before that they can depend on.
    expect(list.first.days, hasLength(20));
    expect(list.first.habit.firstDay, bench.day - 3649);
    // About 10 ms on a laptop. A missing index makes it many times slower.
    expect(watch.elapsedMilliseconds, lessThan(150));
    printOnFailure('${watch.elapsedMilliseconds} ms');
    await bench.db.close();
  });
}
