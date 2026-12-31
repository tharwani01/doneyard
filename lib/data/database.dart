import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;

part 'database.g.dart';

// How the tables fit together is explained in docs/storage.md.
//
// Every table has a unique text id, an edit time and, where rows can be
// removed, a removal time. Sync does not exist yet, but it cannot be added
// later without them.

/// Columns every record has.
mixin Record on Table {
  TextColumn get id => text()();

  /// Milliseconds since 1970, UTC.
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('HabitRow')
class Habits extends Table with Record {
  TextColumn get name => text()();

  /// The day it was added, as days since 1970.
  IntColumn get createdDay => integer()();
  IntColumn get position => integer()();
  IntColumn get archivedAt => integer().nullable()();
  IntColumn get deletedAt => integer().nullable()();
}

/// What a habit asks for, from a given day onwards.
@DataClassName('RuleRow')
@TableIndex(name: 'rules_by_habit', columns: {#habitId, #fromDay}, unique: true)
class HabitRules extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();
  IntColumn get fromDay => integer()();
  TextColumn get kind => text()();

  /// Thousandths, as is every amount in the database.
  IntColumn get goal => integer()();
  IntColumn get step => integer()();
  TextColumn get unit => text().withDefault(const Constant(''))();

  /// The stretch of days [goal] covers, and which days are due. The values
  /// are written by lib/domain/schedule.dart.
  TextColumn get period => text().withDefault(const Constant('day'))();
  TextColumn get schedule => text().withDefault(const Constant('daily'))();
  TextColumn get scheduleData => text().nullable()();

  /// Monday is 1. Kept with the rule, so finished weeks never move.
  IntColumn get weekStart => integer().withDefault(const Constant(1))();
}

/// Days a habit is stopped. Ending a pause early moves [untilDay], and a
/// pause that ends on the day it began covers nothing.
@DataClassName('PauseRow')
@TableIndex(name: 'pauses_by_habit', columns: {#habitId, #fromDay})
class Pauses extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();
  IntColumn get fromDay => integer()();

  /// The first day it is back.
  IntColumn get untilDay => integer()();
}

/// One tick, or one amount. Several a day are normal.
@DataClassName('LogRow')
@TableIndex.sql(
  'CREATE INDEX live_logs_by_habit ON logs (habit_id, day, amount) '
  'WHERE deleted_at IS NULL',
)
@TableIndex.sql(
  'CREATE INDEX live_logs_by_day ON logs (day, habit_id, amount) '
  'WHERE deleted_at IS NULL',
)
class Logs extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();

  /// The day it counts for. Fixed when logged, whatever changes later.
  IntColumn get day => integer()();
  IntColumn get amount => integer()();

  /// The moment it was logged, and the phone's offset from UTC at that moment,
  /// so 9 AM in Perth still reads 9 AM after a flight to London.
  IntColumn get loggedAt => integer()();
  IntColumn get utcOffsetMinutes => integer()();

  /// Where it came from: the app now; reminders, widgets, health data later.
  TextColumn get source => text().withDefault(const Constant('app'))();
  IntColumn get deletedAt => integer().nullable()();
}

/// What is true of a whole day: its note or skip, and later a run repair.
@DataClassName('DayRow')
@TableIndex(name: 'days_by_habit', columns: {#habitId, #day}, unique: true)
class HabitDays extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();
  IntColumn get day => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get skipReason => text().nullable()();
  BoolColumn get runRepaired => boolean().withDefault(const Constant(false))();
}

/// "What did you do?": a question asked after a tick (features 61 to 64).
@DataClassName('QuestionRow')
@TableIndex(name: 'questions_by_habit', columns: {#habitId})
class Questions extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get unit => text().withDefault(const Constant(''))();
  IntColumn get position => integer()();

  /// Set when it is no longer asked. Old answers stay readable.
  IntColumn get retiredAt => integer().nullable()();
}

@DataClassName('OptionRow')
@TableIndex(name: 'options_by_question', columns: {#questionId})
class QuestionOptions extends Table with Record {
  TextColumn get questionId => text().references(Questions, #id)();
  TextColumn get label => text()();
  TextColumn get unit => text().withDefault(const Constant(''))();
  IntColumn get position => integer()();
  IntColumn get retiredAt => integer().nullable()();
}

/// One picked option, one number or one line of text, for one day.
///
/// Answers belong to the day and not to the tick, so removing a tick and
/// ticking again brings them back.
@DataClassName('AnswerRow')
@TableIndex(name: 'answers_by_day', columns: {#habitId, #day})
class Answers extends Table with Record {
  TextColumn get habitId => text().references(Habits, #id)();
  IntColumn get day => integer()();
  TextColumn get questionId => text().references(Questions, #id)();
  TextColumn get optionId =>
      text().nullable().references(QuestionOptions, #id)();
  IntColumn get amount => integer().nullable()();

  /// Copied when answered, so changing a unit leaves old answers alone.
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get answerText => text().nullable()();
  IntColumn get deletedAt => integer().nullable()();
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Habits,
    HabitRules,
    Pauses,
    Logs,
    HabitDays,
    Questions,
    QuestionOptions,
    Answers,
    Settings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the one file that holds everything.
  ///
  /// It has a folder to itself. Android's transfer rules in
  /// `data_extraction_rules.xml` name that folder, so move them together.
  factory AppDatabase.onDevice() => AppDatabase(
    LazyDatabase(() async {
      final support = await getApplicationSupportDirectory();
      final folder = Directory(p.join(support.path, databaseFolder));
      await folder.create(recursive: true);
      return NativeDatabase.createInBackground(
        File(p.join(folder.path, 'doneyard.sqlite')),
        setup: configure,
      );
    }),
  );

  static const databaseFolder = 'database';

  /// FULL makes each tick reach the disk before it counts as saved.
  static void configure(CommonDatabase raw) {
    raw.execute('PRAGMA journal_mode = WAL');
    raw.execute('PRAGMA synchronous = FULL');
  }

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(habitRules, habitRules.weekStart);
        await m.createTable(pauses);
        await m.create(pausesByHabit);
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
