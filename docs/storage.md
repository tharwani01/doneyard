# How data is stored

Everything is in one SQLite file, `files/database/doneyard.sqlite`. That folder
holds nothing else, so Android's transfer rules and a later backup feature can
name it safely. The tables are in `lib/data/database.dart`.

| Table | One row is |
| --- | --- |
| `habits` | A habit's name and place in the list |
| `habit_rules` | What a habit asks for from a given day onwards |
| `pauses` | The days a habit is stopped |
| `logs` | One tick or one amount |
| `habit_days` | What is true of a whole day: its note or skip, later a run repair |
| `questions`, `question_options`, `answers` | "What did you do?", which has no screens yet |
| `settings` | One setting |

## Choices worth knowing

**A log belongs to a day, not a moment.** `day` is fixed when the log is made.
Changing the day end, or flying to another time zone, moves nothing. The moment
and the phone's offset from UTC are kept as well, so 9 AM still reads 9 AM.

**Goals have a start date.** Changing a goal adds a row to `habit_rules`, and
each day is judged by the rule it had. The kind and unit live there too, so
turning a yes/no habit into an amount leaves its past alone. The first day of
the week is there as well, so changing it never moves a finished week.

**Amounts are whole thousandths.** 1.5 is stored as 1500. Doubles would turn
1.5 + 0.1 + 0.1 + 0.1 into 1.8000000000000003.

**A habit's first day is worked out, not stored.** It is the day it was added, or
its earliest log if that is older. Undoing an accidental tick from last year
also undoes the year of misses.

**Counts are never stored.** They are worked out from the logs each time, by the
[counting rules](counting.md), so fixing an old day fixes every number.

**Answers belong to the day, not the tick.** Unticking and ticking again brings
them back.

**An option keeps its position for good.** Its colour will come from it, so a
position is never reused. Removing an option hides it and keeps old answers, and
adding the same name again brings it back.

**Every record has a unique id and an edit time, and logs are marked as removed
instead of erased.** Sync does not exist, but it cannot be added later without
these. Deleting a habit is different: its name, logs and notes are erased the
next time the app starts, and only an empty id stays.

## Changing the tables

1. Edit `lib/data/database.dart` and raise `schemaVersion`.
2. Run `dart run build_runner build`.
3. Save the new version:
   `dart run drift_dev schema dump lib/data/database.dart drift_schemas/`.
4. Write the migration, and test it from every version in `drift_schemas`.
   `dart run drift_dev schema generate drift_schemas/ test/support/schemas/`
   makes the old versions the tests start from.
