# How days are counted

`lib/domain/history.dart` holds every rule on this page. The numbers in
`test/counting_test.dart` are the ones in the test plan.

## The number on a habit's page

| Schedule | What is counted | Over |
| --- | --- | --- |
| Every day, chosen days, every 2 to 7 days, daily limits | Days it was due | The last 30 days |
| A day of the month, every 8 days or more | Times it was due | The last 12 times |
| Times a week, weekly amounts and limits | Weeks | The last 12 weeks |
| Times a month, monthly amounts and limits | Months | The last 12 months |

A window of 30 days says little about something that is due once a month, so
rare schedules count times instead.

**Today is never a miss.** It joins the count when it is done. A limit joins
only when the day is over, because it can still be passed.

**A new habit is not judged on days before it began.** The first day is the day
it was added, or its earliest log if that is older.

## Days that change nothing

- **Rest days.** Doing the habit on one shows as an extra, and the count stays
  the same.
- **Skipped days**, with a reason: sick, travel, rest or other.
- **Paused days.**

Doing the habit on a skipped or paused day still counts as done.

## Weeks and months

A week that is met counts at once. A week that is not met counts as a miss only
when it is over, and not when:

- it holds a skipped or paused day,
- it began before the habit did, or
- the schedule changed to another kind partway through.

Months work the same way.

**Changing the first day of the week starts now.** Finished weeks keep their
result. The present week runs on until the first new week begins, up to 13 days,
so nobody loses days they had left.

## Every few days

**On fixed dates**, the dates never move.

**From the last time done**, the next date is worked out from the last one. The
habit stays on Today until it is done. One miss is counted each time the wait
passes again, so a plant due every 3 days and left for 9 is three misses.

## Changing a goal

A goal applies from the day it is changed. Older days keep the goal they had. A
week or month in progress uses the new number.

If the change moves the count to another unit, such as from days to weeks, the
new count starts from that day and the page still shows the old one.

## Limits, quitting and just track

- **Limit.** A day at or under the limit is within it. A day with nothing logged
  is "not logged", which is not a success. Logging zero is.
- **Quit.** The page shows days since the last slip, the stretch before that and
  the longest one. A slip does not erase them.
- **Just track.** There is no goal, so there is nothing to miss. The day's value
  is the last number logged.

Neither these nor weekly and monthly goals add to "to do" on Today, or to the
week strip above it.
