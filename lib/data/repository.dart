import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/amount.dart';
import '../domain/day.dart';
import '../domain/habit.dart';
import '../domain/history.dart';
import '../domain/question.dart';
import '../domain/schedule.dart';
import 'database.dart';

/// The current local time. Tests pass their own.
typedef Clock = DateTime Function();

class LogEntry {
  const LogEntry({
    required this.id,
    required this.amount,
    required this.loggedAt,
  });

  final String id;
  final Amount amount;

  /// The wall-clock time where it was logged. It is marked as UTC only so that
  /// nothing shifts it to the phone's present time zone.
  final DateTime loggedAt;
}

class DayDetails {
  const DayDetails({
    required this.history,
    required this.total,
    required this.logs,
    required this.note,
    required this.questions,
    required this.answers,
  });

  final HabitHistory history;
  final DayTotal total;

  /// Oldest first.
  final List<LogEntry> logs;
  final String note;

  /// Every question the habit has or had, in order. Retired ones matter only
  /// when this day answered them.
  final List<Question> questions;
  final List<Answer> answers;

  Habit get habit => history.habit;
}

/// An added log, with the skip it replaced so that undo can bring that back.
typedef AddedLog = ({String id, SkipReason? skip});

typedef DayNote = ({Day day, String text});

class NameMissing implements Exception {}

class FutureDay implements Exception {}

/// A question or option without a name.
class LabelMissing implements Exception {}

/// Two options of one question cannot share a name.
class LabelTaken implements Exception {}

/// The only code that reads or writes the database.
class HabitRepository {
  HabitRepository(this._db, {this._clock = DateTime.now});

  final AppDatabase _db;
  final Clock _clock;
  static const _uuid = Uuid();
  static const _dayEndKey = 'day_end_minutes';
  static const _weekStartKey = 'week_start';

  int get _now => _clock().toUtc().millisecondsSinceEpoch;

  // Settings

  Future<Map<String, String>> _settings() async => {
    for (final row in await _db.select(_db.settings).get()) row.key: row.value,
  };

  Stream<Map<String, String>> watchSettings() => _watch(_settings);

  Future<void> setSetting(String key, String value) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(key: key, value: value, updatedAt: _now),
      );

  Future<void> setDayEnd(int minutes) => setSetting(_dayEndKey, '$minutes');

  static int dayEndFrom(Map<String, String> settings) =>
      int.tryParse(settings[_dayEndKey] ?? '') ?? 0;

  /// Monday is 1. Null until the app first opens and [chooseFirstWeekStart]
  /// takes the phone's own.
  static int? weekStartFrom(Map<String, String> settings) =>
      int.tryParse(settings[_weekStartKey] ?? '');

  Future<int> _weekStart() async =>
      weekStartFrom(await _settings()) ?? DateTime.monday;

  /// Saves [weekday] unless a first day of the week was already chosen, so a
  /// later change of region does not move anyone's weeks.
  Future<void> chooseFirstWeekStart(int weekday) => _db
      .into(_db.settings)
      .insert(
        SettingsCompanion.insert(
          key: _weekStartKey,
          value: '$weekday',
          updatedAt: _now,
        ),
        mode: InsertMode.insertOrIgnore,
      );

  /// Weekly habits take the new start from this week on. Finished weeks keep
  /// the start they had.
  Future<void> setWeekStart(int weekday) => _db.transaction(() async {
    await setSetting(_weekStartKey, '$weekday');
    final day = await today();
    for (final habit in await _habits()) {
      final rule = habit.currentRule;
      if (rule.judgedBy != GoalPeriod.week || rule.weekStart == weekday) {
        continue;
      }
      await _saveRule(habit.id, rule.startingOn(day, weekStart: weekday));
    }
  });

  /// The day it is now, by the person's own day end.
  Future<Day> today() async =>
      Day.at(_clock(), dayEndMinutes: dayEndFrom(await _settings()));

  // Reading

  /// Emits now and after every change to the database.
  Stream<T> _watch<T>(Future<T> Function() load) async* {
    yield await _db.transaction(load);
    yield* _db.tableUpdates().asyncMap((_) => _db.transaction(load));
  }

  /// Habits in the person's order, with what is needed to judge the days from
  /// [first] to [last].
  Stream<List<HabitHistory>> watchHabits({
    required Day first,
    required Day last,
    bool archived = false,
  }) => _watch(() async {
    final habits = await _habits(archived: archived);
    // A day can depend on the whole week or month around it.
    final monthly = habits.any(
      (h) => h.rules.any((r) => r.judgedBy == GoalPeriod.month),
    );
    // The week in which weeks change their start is up to 13 days long.
    final from = monthly && first.monthStart < first - 13
        ? first.monthStart
        : first - 13;
    final whole = [
      for (final habit in habits)
        if (_needsWholeHistory(habit)) habit.id,
    ];
    final days = await _days(first: from, last: last);
    if (whole.isNotEmpty) days.addAll(await _days(habitIds: whole));
    return [
      for (final habit in habits)
        HabitHistory(habit, days[habit.id] ?? const {}),
    ];
  });

  /// "Since the last time" can reach back any number of days.
  static bool _needsWholeHistory(Habit habit) =>
      habit.currentRule.kind == HabitKind.quit ||
      habit.currentRule.kind == HabitKind.track ||
      habit.rules.any(
        (r) => switch (r.schedule) {
          EveryFewDays(:final fromLastDone) => fromLastDone,
          _ => false,
        },
      );

  /// One habit with all of its days, or null once it is deleted.
  Stream<HabitHistory?> watchHabit(String id) => _watch(() => _history(id));

  Future<HabitHistory?> _history(String id) async {
    final habit = await _habit(id);
    if (habit == null) return null;
    return HabitHistory(habit, (await _days(habitIds: [id]))[id] ?? const {});
  }

  Stream<DayDetails?> watchDay(String habitId, Day day) => _watch(() async {
    final history = await _history(habitId);
    if (history == null) return null;
    final rows =
        await (_db.select(_db.logs)
              ..where(
                (t) =>
                    t.habitId.equals(habitId) &
                    t.day.equals(day.number) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([
                (t) => OrderingTerm(expression: t.loggedAt),
                (t) => OrderingTerm(expression: t.rowId),
              ]))
            .get();
    return DayDetails(
      history: history,
      total: history.on(day),
      logs: [
        for (final r in rows)
          LogEntry(
            id: r.id,
            amount: Amount(r.amount),
            loggedAt: DateTime.fromMillisecondsSinceEpoch(
              r.loggedAt + r.utcOffsetMinutes * Duration.millisecondsPerMinute,
              isUtc: true,
            ),
          ),
      ],
      note: (await _dayRow(habitId, day))?.note ?? '',
      questions: await _questions(habitId),
      answers: [for (final a in await _answers(habitId, day)) _toAnswer(a)],
    );
  });

  /// Every note of a habit, newest day first.
  Stream<List<DayNote>> watchNotes(String habitId) => _watch(() async {
    final rows =
        await (_db.select(_db.habitDays)
              ..where(
                (t) => t.habitId.equals(habitId) & t.note.equals('').not(),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.day)]))
            .get();
    return [for (final r in rows) (day: Day(r.day), text: r.note)];
  });

  Future<Habit?> _habit(String id) async => (await _habits(id: id)).firstOrNull;

  Future<List<Habit>> _habits({String? id, bool? archived}) async {
    final firstLog = subqueryExpression<int>(
      _db.selectOnly(_db.logs)
        ..addColumns([_db.logs.day.min()])
        ..where(
          _db.logs.habitId.equalsExp(_db.habits.id) &
              _db.logs.deletedAt.isNull(),
        ),
    );
    final query = _db.select(_db.habits).addColumns([firstLog])
      ..where(_db.habits.deletedAt.isNull())
      ..orderBy([
        OrderingTerm(expression: _db.habits.position),
        OrderingTerm(expression: _db.habits.createdAt),
      ]);
    if (id != null) query.where(_db.habits.id.equals(id));
    if (archived != null) {
      query.where(
        archived
            ? _db.habits.archivedAt.isNotNull()
            : _db.habits.archivedAt.isNull(),
      );
    }
    final rules = <String, List<HabitRule>>{};
    final ruleQuery = _db.select(_db.habitRules);
    if (id != null) ruleQuery.where((t) => t.habitId.equals(id));
    for (final r in await ruleQuery.get()) {
      rules.putIfAbsent(r.habitId, () => []).add(_toRule(r));
    }
    final pauses = <String, List<Pause>>{};
    final pauseQuery = _db.select(_db.pauses);
    if (id != null) pauseQuery.where((t) => t.habitId.equals(id));
    for (final p in await pauseQuery.get()) {
      pauses.putIfAbsent(p.habitId, () => []).add((
        from: Day(p.fromDay),
        until: Day(p.untilDay),
      ));
    }
    return [
      for (final row in await query.get())
        _toHabit(
          row.readTable(_db.habits),
          row.read(firstLog),
          rules[row.readTable(_db.habits).id]!,
          pauses[row.readTable(_db.habits).id] ?? const [],
        ),
    ];
  }

  Habit _toHabit(
    HabitRow row,
    int? firstLogDay,
    List<HabitRule> rules,
    List<Pause> pauses,
  ) => Habit(
    id: row.id,
    name: row.name,
    firstDay: Day(
      firstLogDay != null && firstLogDay < row.createdDay
          ? firstLogDay
          : row.createdDay,
    ),
    rules: rules,
    pauses: pauses,
    archived: row.archivedAt != null,
  );

  HabitRule _toRule(RuleRow r) => HabitRule(
    from: Day(r.fromDay),
    kind: HabitKind.values.byName(r.kind),
    goal: Amount(r.goal),
    step: Amount(r.step),
    unit: r.unit,
    period: GoalPeriod.values.byName(r.period),
    schedule: Schedule.decode(r.schedule, r.scheduleData),
    weekStart: r.weekStart,
  );

  /// Totals and skips by habit and day, for some days or for some habits.
  Future<Map<String, Map<Day, DayTotal>>> _days({
    Day? first,
    Day? last,
    List<String>? habitIds,
  }) async {
    final logs = _db.logs;
    final sum = logs.amount.sum();
    final count = countAll();
    final query = _db.selectOnly(logs)
      ..addColumns([logs.habitId, logs.day, sum, count])
      ..where(logs.deletedAt.isNull())
      ..groupBy([logs.habitId, logs.day]);
    final skips = _db.select(_db.habitDays)
      ..where((t) => t.skipReason.isNotNull());
    if (first != null && last != null) {
      query.where(logs.day.isBetweenValues(first.number, last.number));
      skips.where((t) => t.day.isBetweenValues(first.number, last.number));
    }
    if (habitIds != null) {
      query.where(logs.habitId.isIn(habitIds));
      skips.where((t) => t.habitId.isIn(habitIds));
    }
    final result = <String, Map<Day, DayTotal>>{};
    for (final row in await query.get()) {
      final total = Amount(row.read(sum)!);
      result.putIfAbsent(row.read(logs.habitId)!, () => {})[Day(
        row.read(logs.day)!,
      )] = DayTotal(
        total: total,
        logs: row.read(count)!,
        last: total,
      );
    }
    for (final row in await skips.get()) {
      final days = result.putIfAbsent(row.habitId, () => {});
      final log = days[Day(row.day)] ?? DayTotal.nothing;
      days[Day(row.day)] = DayTotal(
        total: log.total,
        logs: log.logs,
        last: log.last,
        skip: SkipReason.values.asNameMap()[row.skipReason] ?? SkipReason.other,
      );
    }
    if (habitIds != null) await _readLastValues(habitIds, result);
    return result;
  }

  /// Days with several logs need the newest one, for tracked numbers.
  Future<void> _readLastValues(
    List<String> habitIds,
    Map<String, Map<Day, DayTotal>> days,
  ) async {
    if (!days.values.any((d) => d.values.any((t) => t.logs > 1))) return;
    final rows =
        await (_db.select(_db.logs)
              ..where((t) => t.habitId.isIn(habitIds) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm(expression: t.loggedAt),
                (t) => OrderingTerm(expression: t.rowId),
              ]))
            .get();
    for (final row in rows) {
      final log = days[row.habitId]![Day(row.day)]!;
      days[row.habitId]![Day(row.day)] = DayTotal(
        total: log.total,
        logs: log.logs,
        last: Amount(row.amount),
        skip: log.skip,
      );
    }
  }

  Future<DayRow?> _dayRow(String habitId, Day day) =>
      (_db.select(
            _db.habitDays,
          )..where((t) => t.habitId.equals(habitId) & t.day.equals(day.number)))
          .getSingleOrNull();

  // Habits

  /// Adds a habit at the end of the list and returns its id.
  Future<String> addHabit(
    String name, {
    HabitKind kind = HabitKind.yesNo,
    Amount goal = Amount.one,
    Amount step = Amount.one,
    String unit = '',
    GoalPeriod period = GoalPeriod.day,
    Schedule schedule = const EveryDay(),
  }) => _db.transaction(() async {
    _checkName(name);
    final id = _uuid.v4();
    final now = _now;
    final day = await today();
    final last = _db.habits.position.max();
    final position = await (_db.selectOnly(
      _db.habits,
    )..addColumns([last])).map((r) => r.read(last)).getSingle();
    await _db
        .into(_db.habits)
        .insert(
          HabitsCompanion.insert(
            id: id,
            name: name,
            createdDay: day.number,
            position: (position ?? -1) + 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await _saveRule(
      id,
      HabitRule(
        from: day,
        kind: kind,
        goal: goal,
        step: step,
        unit: unit,
        period: period,
        schedule: schedule,
        weekStart: await _weekStart(),
      ),
    );
    return id;
  });

  void _checkName(String name) {
    if (name.trim().isEmpty) throw NameMissing();
  }

  /// Renames a habit and, if its goal changed, starts the new goal today.
  Future<void> editHabit(
    String id, {
    required String name,
    required HabitKind kind,
    required Amount goal,
    required Amount step,
    required String unit,
    GoalPeriod period = GoalPeriod.day,
    Schedule schedule = const EveryDay(),
  }) => _db.transaction(() async {
    _checkName(name);
    final habit = await _habit(id);
    if (habit == null) return;
    await _updateHabit(id, HabitsCompanion(name: Value(name)));
    final rule = HabitRule(
      from: await today(),
      kind: kind,
      goal: goal,
      step: step,
      unit: unit,
      period: period,
      schedule: schedule,
      weekStart: await _weekStart(),
    );
    if (!rule.sameAs(habit.currentRule)) await _saveRule(id, rule);
  });

  /// A second change on the same day replaces the first.
  Future<void> _saveRule(String habitId, HabitRule rule) async {
    final now = _now;
    final values = HabitRulesCompanion(
      kind: Value(rule.kind.name),
      goal: Value(rule.goal.thousandths),
      step: Value(rule.step.thousandths),
      unit: Value(rule.unit),
      period: Value(rule.period.name),
      schedule: Value(rule.schedule.name),
      scheduleData: Value(rule.schedule.data),
      weekStart: Value(rule.weekStart),
      updatedAt: Value(now),
    );
    final changed =
        await (_db.update(_db.habitRules)..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.fromDay.equals(rule.from.number),
            ))
            .write(values);
    if (changed > 0) return;
    await _db
        .into(_db.habitRules)
        .insert(
          values.copyWith(
            id: Value(_uuid.v4()),
            habitId: Value(habitId),
            fromDay: Value(rule.from.number),
            createdAt: Value(now),
          ),
        );
  }

  Future<void> _updateHabit(String id, HabitsCompanion changes) =>
      (_db.update(_db.habits)..where((t) => t.id.equals(id))).write(
        changes.copyWith(updatedAt: Value(_now)),
      );

  /// Puts habits in the order of [ids].
  Future<void> reorder(List<String> ids) => _db.transaction(() async {
    for (final (index, id) in ids.indexed) {
      await _updateHabit(id, HabitsCompanion(position: Value(index)));
    }
  });

  Future<void> setArchived(String id, bool archived) => _updateHabit(
    id,
    HabitsCompanion(archivedAt: Value(archived ? _now : null)),
  );

  /// Stops a habit until [until], the first day it is back.
  Future<void> pauseHabit(String id, {required Day until}) =>
      _db.transaction(() async => _pause(id, await today(), until));

  Future<void> pauseAll({required Day until}) => _db.transaction(() async {
    final day = await today();
    for (final habit in await _habits(archived: false)) {
      await _pause(habit.id, day, until);
    }
  });

  /// A pause that is already running gets the new end.
  Future<void> _pause(String id, Day from, Day until) async {
    final now = _now;
    if (await _movePauseEnd(from, until, habitId: id) > 0) return;
    await _db
        .into(_db.pauses)
        .insert(
          PausesCompanion.insert(
            id: _uuid.v4(),
            habitId: id,
            fromDay: from.number,
            untilDay: until.number,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Brings a habit back today, or every habit when [id] is null.
  Future<void> endPause([String? id]) => _db.transaction(() async {
    final day = await today();
    await _movePauseEnd(day, day, habitId: id);
  });

  Future<int> _movePauseEnd(Day running, Day until, {String? habitId}) {
    final query = _db.update(_db.pauses)
      ..where(
        (t) =>
            t.fromDay.isSmallerOrEqualValue(running.number) &
            t.untilDay.isBiggerThanValue(running.number),
      );
    if (habitId != null) query.where((t) => t.habitId.equals(habitId));
    return query.write(
      PausesCompanion(untilDay: Value(until.number), updatedAt: Value(_now)),
    );
  }

  /// Hides a habit. [restoreHabit] brings all of it back until the app next
  /// starts, when [purgeDeleted] erases it.
  Future<void> deleteHabit(String id) =>
      _updateHabit(id, HabitsCompanion(deletedAt: Value(_now)));

  Future<void> restoreHabit(String id) =>
      _updateHabit(id, const HabitsCompanion(deletedAt: Value(null)));

  /// Erases what deleted habits held. An empty record with the id stays, so a
  /// future sync knows the habit is gone and does not bring it back.
  Future<void> purgeDeleted() => _db.transaction(() async {
    final deleted =
        await (_db.select(_db.habits)
              ..where((t) => t.deletedAt.isNotNull() & t.name.equals('').not()))
            .map((h) => h.id)
            .get();
    if (deleted.isEmpty) return;
    final questions = _db.selectOnly(_db.questions)
      ..addColumns([_db.questions.id])
      ..where(_db.questions.habitId.isIn(deleted));
    await (_db.delete(_db.answers)..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.delete(
      _db.questionOptions,
    )..where((t) => t.questionId.isInQuery(questions))).go();
    await (_db.delete(
      _db.questions,
    )..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.delete(
      _db.habitDays,
    )..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.delete(_db.logs)..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.delete(_db.pauses)..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.delete(
      _db.habitRules,
    )..where((t) => t.habitId.isIn(deleted))).go();
    await (_db.update(_db.habits)..where((t) => t.id.isIn(deleted))).write(
      const HabitsCompanion(name: Value('')),
    );
  });

  // Logging

  /// Ticks a day, or takes the tick away if it has one.
  ///
  /// Reading and writing happen in one transaction, so fast taps are counted
  /// one after another. Ticking again reuses the removed record, so tapping
  /// back and forth leaves nothing behind.
  Future<void> toggle(String habitId, Day day) => _db.transaction(() async {
    await _refuseFuture(day);
    final live =
        await (_db.update(_db.logs)..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.day.equals(day.number) &
                  t.deletedAt.isNull(),
            ))
            .write(
              LogsCompanion(deletedAt: Value(_now), updatedAt: Value(_now)),
            );
    if (live > 0) return;
    await _setSkip(habitId, day, null);
    final removed =
        await (_db.select(_db.logs)
              ..where(
                (t) =>
                    t.habitId.equals(habitId) &
                    t.day.equals(day.number) &
                    t.amount.equals(Amount.one.thousandths),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (removed == null) {
      await _insertLog(habitId, day, Amount.one);
    } else {
      await (_db.update(_db.logs)..where((t) => t.id.equals(removed.id))).write(
        LogsCompanion(
          loggedAt: Value(_now),
          utcOffsetMinutes: Value(_clock().timeZoneOffset.inMinutes),
          deletedAt: const Value(null),
          updatedAt: Value(_now),
        ),
      );
    }
  });

  /// Adds an amount or a slip. It replaces a skip on that day.
  ///
  /// Zero means "none that day" on a limit or quit habit, and is a value like
  /// any other on a tracked one.
  Future<AddedLog> addAmount(String habitId, Day day, Amount amount) =>
      _db.transaction(() async {
        await _refuseFuture(day);
        final skip = await _setSkip(habitId, day, null);
        return (id: await _insertLog(habitId, day, amount), skip: skip);
      });

  Future<void> undoAdd(String habitId, Day day, AddedLog added) =>
      _db.transaction(() async {
        await removeLog(added.id);
        if (added.skip != null) await _setSkip(habitId, day, added.skip);
      });

  /// Skips a day, or takes the skip away when [reason] is null.
  Future<void> setSkip(String habitId, Day day, SkipReason? reason) =>
      _db.transaction(() async {
        await _refuseFuture(day);
        await _setSkip(habitId, day, reason);
      });

  /// Returns the reason that was there before.
  Future<SkipReason?> _setSkip(
    String habitId,
    Day day,
    SkipReason? reason,
  ) async {
    final before = (await _dayRow(habitId, day))?.skipReason;
    if (before != reason?.name) {
      await _writeDay(
        habitId,
        day,
        HabitDaysCompanion(skipReason: Value(reason?.name)),
      );
    }
    return SkipReason.values.asNameMap()[before];
  }

  Future<String> _insertLog(String habitId, Day day, Amount amount) async {
    final id = _uuid.v4();
    final now = _now;
    await _db
        .into(_db.logs)
        .insert(
          LogsCompanion.insert(
            id: id,
            habitId: habitId,
            day: day.number,
            amount: amount.thousandths,
            loggedAt: now,
            utcOffsetMinutes: _clock().timeZoneOffset.inMinutes,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> removeLog(String id) => _setLogDeleted(id, _now);

  Future<void> restoreLog(String id) => _setLogDeleted(id, null);

  Future<void> _setLogDeleted(String id, int? at) =>
      (_db.update(_db.logs)..where((t) => t.id.equals(id))).write(
        LogsCompanion(deletedAt: Value(at), updatedAt: Value(_now)),
      );

  Future<void> _refuseFuture(Day day) async {
    if (day > await today()) throw FutureDay();
  }

  /// Saves the note for a day. It never changes whether the day is done.
  Future<void> setNote(String habitId, Day day, String note) =>
      _db.transaction(() async {
        if (note.isEmpty && await _dayRow(habitId, day) == null) return;
        await _writeDay(habitId, day, HabitDaysCompanion(note: Value(note)));
      });

  Future<void> _writeDay(
    String habitId,
    Day day,
    HabitDaysCompanion changes,
  ) async {
    final now = _now;
    final row = await _dayRow(habitId, day);
    if (row == null) {
      await _db
          .into(_db.habitDays)
          .insert(
            changes.copyWith(
              id: Value(_uuid.v4()),
              habitId: Value(habitId),
              day: Value(day.number),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    } else {
      await (_db.update(_db.habitDays)..where((t) => t.id.equals(row.id)))
          .write(changes.copyWith(updatedAt: Value(now)));
    }
  }

  // What did you do?

  /// Every question of a habit in order, retired ones included.
  Stream<List<Question>> watchQuestions(String habitId) =>
      _watch(() => _questions(habitId));

  Future<List<Question>> _questions(String habitId) async {
    final questions =
        await (_db.select(_db.questions)
              ..where((t) => t.habitId.equals(habitId))
              ..orderBy([(t) => OrderingTerm(expression: t.position)]))
            .get();
    if (questions.isEmpty) return const [];
    final options = <String, List<QuestionOption>>{};
    for (final row
        in await (_db.select(_db.questionOptions)
              ..where(
                (t) => t.questionId.isIn([for (final q in questions) q.id]),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.position)]))
            .get()) {
      options
          .putIfAbsent(row.questionId, () => [])
          .add(
            QuestionOption(
              id: row.id,
              label: row.label,
              unit: row.unit,
              position: row.position,
              retired: row.retiredAt != null,
            ),
          );
    }
    return [
      for (final q in questions)
        Question(
          id: q.id,
          kind: QuestionKind.values.byName(q.kind),
          title: q.title,
          unit: q.unit,
          options: options[q.id] ?? const [],
          retired: q.retiredAt != null,
        ),
    ];
  }

  Future<String> addQuestion(
    String habitId, {
    required QuestionKind kind,
    required String title,
    String unit = '',
  }) => _db.transaction(() async {
    final id = _uuid.v4();
    final now = _now;
    final last = _db.questions.position.max();
    final position =
        await (_db.selectOnly(_db.questions)
              ..addColumns([last])
              ..where(_db.questions.habitId.equals(habitId)))
            .map((r) => r.read(last))
            .getSingle();
    await _db
        .into(_db.questions)
        .insert(
          QuestionsCompanion.insert(
            id: id,
            habitId: habitId,
            kind: kind.name,
            title: _label(title),
            unit: Value(unit.trim()),
            position: (position ?? -1) + 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  });

  String _label(String text) {
    final label = text.trim();
    if (label.isEmpty) throw LabelMissing();
    return label;
  }

  /// Old answers keep the unit they were given in.
  Future<void> editQuestion(String id, {String? title, String? unit}) =>
      _updateQuestion(
        id,
        QuestionsCompanion(
          title: title == null ? const Value.absent() : Value(_label(title)),
          unit: unit == null ? const Value.absent() : Value(unit.trim()),
        ),
      );

  /// Stops asking a question, or asks it again. Its answers stay.
  Future<void> setQuestionRetired(String id, bool retired) => _updateQuestion(
    id,
    QuestionsCompanion(retiredAt: Value(retired ? _now : null)),
  );

  Future<void> _updateQuestion(String id, QuestionsCompanion changes) async {
    await (_db.update(_db.questions)..where((t) => t.id.equals(id))).write(
      changes.copyWith(updatedAt: Value(_now)),
    );
  }

  /// Adds an option and returns its id. A retired option with the same name
  /// comes back instead, so its history stays in one piece.
  Future<String> addOption(
    String questionId,
    String label, {
    String unit = '',
  }) => _db.transaction(() async {
    final name = _label(label);
    final options = await _optionRows(questionId);
    final same = options.where((o) => _sameLabel(o.label, name)).firstOrNull;
    if (same != null) {
      if (same.retiredAt == null) throw LabelTaken();
      await _updateOption(
        same.id,
        QuestionOptionsCompanion(
          label: Value(name),
          unit: Value(unit.trim()),
          retiredAt: const Value(null),
        ),
      );
      return same.id;
    }
    final id = _uuid.v4();
    final now = _now;
    await _db
        .into(_db.questionOptions)
        .insert(
          QuestionOptionsCompanion.insert(
            id: id,
            questionId: questionId,
            label: name,
            unit: Value(unit.trim()),
            position: options.isEmpty ? 0 : options.last.position + 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  });

  static bool _sameLabel(String a, String b) =>
      a.toLowerCase() == b.toLowerCase();

  Future<List<OptionRow>> _optionRows(String questionId) =>
      (_db.select(_db.questionOptions)
            ..where((t) => t.questionId.equals(questionId))
            ..orderBy([(t) => OrderingTerm(expression: t.position)]))
          .get();

  /// Old answers show the new name and keep the unit they were given in.
  Future<void> editOption(String id, {String? label, String? unit}) =>
      _db.transaction(() async {
        final name = label == null ? null : _label(label);
        if (name != null) {
          final option = await (_db.select(
            _db.questionOptions,
          )..where((t) => t.id.equals(id))).getSingle();
          final others = await _optionRows(option.questionId);
          if (others.any((o) => o.id != id && _sameLabel(o.label, name))) {
            throw LabelTaken();
          }
        }
        await _updateOption(
          id,
          QuestionOptionsCompanion(
            label: Value.absentIfNull(name),
            unit: Value.absentIfNull(unit?.trim()),
          ),
        );
      });

  /// Stops offering an option. The days that picked it keep it.
  Future<void> retireOption(String id) =>
      _updateOption(id, QuestionOptionsCompanion(retiredAt: Value(_now)));

  Future<void> _updateOption(String id, QuestionOptionsCompanion changes) =>
      (_db.update(_db.questionOptions)..where((t) => t.id.equals(id))).write(
        changes.copyWith(updatedAt: Value(_now)),
      );

  /// Picks an option for a day, with an amount if it has one.
  Future<void> pickOption(String optionId, Day day, {Amount? amount}) =>
      _db.transaction(() async {
        final option = await (_db.select(
          _db.questionOptions,
        )..where((t) => t.id.equals(optionId))).getSingle();
        await _writeAnswer(
          day,
          option.questionId,
          optionId: optionId,
          amount: amount,
          unit: amount == null ? '' : option.unit,
        );
      });

  Future<void> unpickOption(String optionId, Day day) =>
      (_db.update(_db.answers)..where(
            (t) =>
                t.optionId.equals(optionId) &
                t.day.equals(day.number) &
                t.deletedAt.isNull(),
          ))
          .write(
            AnswersCompanion(deletedAt: Value(_now), updatedAt: Value(_now)),
          );

  /// Answers a number question, or clears the answer when [amount] is null.
  Future<void> answerNumber(String questionId, Day day, Amount? amount) =>
      _db.transaction(() async {
        final question = await _question(questionId);
        await _writeAnswer(
          day,
          questionId,
          amount: amount,
          unit: question.unit,
          clear: amount == null,
        );
      });

  /// Answers a text question. Empty text clears the answer.
  Future<void> answerText(String questionId, Day day, String text) =>
      _db.transaction(
        () => _writeAnswer(
          day,
          questionId,
          text: text,
          clear: text.trim().isEmpty,
        ),
      );

  Future<QuestionRow> _question(String id) =>
      (_db.select(_db.questions)..where((t) => t.id.equals(id))).getSingle();

  /// Keeps one record per day and question, or per day and option, so changing
  /// an answer leaves nothing behind.
  Future<void> _writeAnswer(
    Day day,
    String questionId, {
    String? optionId,
    Amount? amount,
    String unit = '',
    String? text,
    bool clear = false,
  }) async {
    await _refuseFuture(day);
    final now = _now;
    final values = AnswersCompanion(
      amount: Value(amount?.thousandths),
      unit: Value(unit),
      answerText: Value(text),
      deletedAt: Value(clear ? now : null),
      updatedAt: Value(now),
    );
    final changed =
        await (_db.update(_db.answers)..where(
              (t) =>
                  t.questionId.equals(questionId) &
                  t.day.equals(day.number) &
                  (optionId == null
                      ? t.optionId.isNull()
                      : t.optionId.equals(optionId)),
            ))
            .write(values);
    if (changed > 0 || clear) return;
    await _db
        .into(_db.answers)
        .insert(
          values.copyWith(
            id: Value(_uuid.v4()),
            habitId: Value((await _question(questionId)).habitId),
            day: Value(day.number),
            questionId: Value(questionId),
            optionId: Value(optionId),
            createdAt: Value(now),
          ),
        );
  }

  Future<List<AnswerRow>> _answers(String habitId, Day day) =>
      (_db.select(_db.answers)
            ..where(
              (t) =>
                  t.habitId.equals(habitId) &
                  t.day.equals(day.number) &
                  t.deletedAt.isNull(),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.rowId)]))
          .get();

  Answer _toAnswer(AnswerRow row) => Answer(
    questionId: row.questionId,
    optionId: row.optionId,
    amount: switch (row.amount) {
      final amount? => Amount(amount),
      null => null,
    },
    unit: row.unit,
    text: row.answerText,
  );

  /// The newest answers before [day] that can still be given, for "Same as
  /// last time". Notes are not part of it.
  Future<List<Answer>> lastAnswers(String habitId, Day day) =>
      _db.transaction(() async {
        final questions = {
          for (final q in await _questions(habitId))
            if (!q.retired) q.id: q,
        };
        final last = _db.answers.day.max();
        final before =
            await (_db.selectOnly(_db.answers)
                  ..addColumns([last])
                  ..where(
                    _db.answers.habitId.equals(habitId) &
                        _db.answers.day.isSmallerThanValue(day.number) &
                        _db.answers.deletedAt.isNull(),
                  ))
                .map((r) => r.read(last))
                .getSingle();
        if (before == null) return const [];
        final result = <Answer>[];
        for (final row in await _answers(habitId, Day(before))) {
          final question = questions[row.questionId];
          if (question == null) continue;
          final option = question.options
              .where((o) => o.id == row.optionId && !o.retired)
              .firstOrNull;
          if (row.optionId != null && option == null) continue;
          // "15 minutes" must not turn into "15 hours".
          final sameUnit = row.unit == (option?.unit ?? question.unit);
          if (row.amount != null && !sameUnit) {
            if (option == null) continue;
            result.add(Answer(questionId: question.id, optionId: option.id));
          } else {
            result.add(_toAnswer(row));
          }
        }
        return result;
      });

  /// Fills [day] with the answers from last time.
  Future<void> answerAsLastTime(String habitId, Day day) =>
      _db.transaction(() async {
        for (final a in await lastAnswers(habitId, day)) {
          await _writeAnswer(
            day,
            a.questionId,
            optionId: a.optionId,
            amount: a.amount,
            unit: a.unit,
            text: a.text,
          );
        }
      });
}
