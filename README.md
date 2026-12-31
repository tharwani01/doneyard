# Doneyard

**Do the thing, tap once, get on with your life.**

Doneyard is a habit tracker for Android. One tap marks a habit done. It works
offline, and it has no account, no ads and no internet permission.

<p>
  <img src="docs/screens/today-light.png" width="24%" alt="Today: four habits, one done">
  <img src="docs/screens/habit.png" width="24%" alt="A habit's page: 25 of the last 30 days, with a calendar">
  <img src="docs/screens/day-light.png" width="24%" alt="One day's details, with its logs and a note">
  <img src="docs/screens/today-dark.png" width="24%" alt="Today in the dark theme">
</p>

## Rules it is built on

1. A missed day is a gap, not a reset to zero.
2. Ticking a habit takes one tap and works offline.
3. Reminders fire on time, or the app says why they didn't.
4. Backup and export are free, with no account.
5. There are no ads or habit limits, and any price is shown upfront.
6. Schedules allow rest days and fixing yesterday's tick.
7. There are no feeds, coins or pets.

Rules 3 and 4 describe features that are still to come. The
[changelog](CHANGELOG.md) lists what works today.

## Not every habit is daily

<p>
  <img src="docs/screens/today-kinds.png" width="24%" alt="Today with weekday, weekly, limit, quit and tracked habits">
  <img src="docs/screens/habit-days.png" width="24%" alt="Gym on Monday, Wednesday and Friday: 11 of 12 days">
  <img src="docs/screens/habit-limit.png" width="24%" alt="Coffee, at most 2 cups a day: 18 of the last 30 days">
  <img src="docs/screens/habit-track.png" width="24%" alt="Weight with a chart and no goal">
</p>

[How days are counted](docs/counting.md) covers rest days, skips, pauses, limits
and weeks.

## Build it

You need Flutter 3.50 or newer and the Android SDK.

```sh
flutter pub get
dart run build_runner build   # after changing lib/data/database.dart
flutter test
flutter run
```

`flutter build apk --release` is signed with a debug key unless you have the
release key. It fails if any package adds a permission that is
not on the list in `android/app/build.gradle.kts`.

## Find your way around

| Folder | What is in it |
| --- | --- |
| `lib/domain` | Days, amounts and the counting rules. Plain Dart, no screens |
| `lib/data` | The database, and the one class that reads and writes it |
| `lib/ui` | Screens and widgets. `theme.dart` holds every colour and size |
| `test` | Tests, named after the numbers in the test plan |
| `docs` | [How days are counted](docs/counting.md), [how data is stored](docs/storage.md) and [design notes](docs/design.md) |

## Credits

The font is Google Sans Flex, under the
[SIL Open Font License](assets/fonts/OFL.txt). All rights to Doneyard's own code
are reserved for now.
