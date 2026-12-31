import 'package:doneyard/data/repository.dart';
import 'package:doneyard/domain/amount.dart';
import 'package:doneyard/domain/day.dart';
import 'package:doneyard/domain/history.dart';
import 'package:doneyard/domain/question.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/bench.dart';

/// Test plan features 61 to 63: what is stored for "What did you do?".
void main() {
  late Bench bench;
  late HabitRepository repo;
  late Day today;
  late String habit;
  late String moves;

  setUp(() async {
    bench = Bench();
    repo = bench.repository;
    today = bench.day;
    habit = await repo.addHabit('Move');
    moves = await repo.addQuestion(
      habit,
      kind: QuestionKind.choices,
      title: 'What did you do?',
    );
  });
  tearDown(() => bench.db.close());

  /// "Walk 10000.0 steps, Gym", in the order it was answered.
  Future<String> answersOn(Day day) async {
    final details = (await repo.watchDay(habit, day).first)!;
    final options = {
      for (final q in details.questions)
        for (final o in q.options) o.id: o.label,
    };
    return [
      for (final a in details.answers)
        [
          ?options[a.optionId],
          if (a.amount case final amount?) amount.thousandths / 1000,
          if (a.unit.isNotEmpty) a.unit,
          ?a.text,
        ].join(' '),
    ].join(', ');
  }

  test('61.3 several options and a comment show on their day', () async {
    final walk = await repo.addOption(moves, 'Walk');
    final gym = await repo.addOption(moves, 'Gym');
    await repo.toggle(habit, today);
    await repo.pickOption(walk, today);
    await repo.pickOption(gym, today);
    await repo.setNote(habit, today, 'Sunny');
    expect(await answersOn(today), 'Walk, Gym');
    expect((await repo.watchDay(habit, today).first)!.note, 'Sunny');
    await repo.unpickOption(walk, today);
    expect(await answersOn(today), 'Gym');
  });

  test('61.5 same as last time copies answers but not the comment', () async {
    final walk = await repo.addOption(moves, 'Walk', unit: 'steps');
    final run = await repo.addOption(moves, 'Run', unit: 'minutes');
    final old = await repo.addOption(moves, 'Cricket');
    await repo.pickOption(walk, today - 3, amount: const Amount.whole(9000));
    await repo.pickOption(run, today - 3, amount: const Amount.whole(15));
    await repo.pickOption(old, today - 3);
    await repo.setNote(habit, today - 3, 'Rain');
    await repo.retireOption(old);
    await repo.editOption(run, unit: 'hours');
    await repo.answerAsLastTime(habit, today);
    expect(await answersOn(today), 'Walk 9000.0 steps, Run');
    expect((await repo.watchDay(habit, today).first)!.note, '');
  });

  test('61.7 a day last week can be filled in and changed', () async {
    final walk = await repo.addOption(moves, 'Walk', unit: 'steps');
    await repo.pickOption(walk, today - 7, amount: const Amount.whole(100));
    await repo.pickOption(walk, today - 7, amount: const Amount.whole(200));
    expect(await answersOn(today - 7), 'Walk 200.0 steps');
    expect(await bench.db.select(bench.db.answers).get(), hasLength(1));
    await expectLater(
      repo.pickOption(walk, today + 1),
      throwsA(isA<FutureDay>()),
    );
  });

  test('61.8 and 61.9 details never change the day, and survive '
      'unticking', () async {
    final walk = await repo.addOption(moves, 'Walk');
    await repo.pickOption(walk, today);
    Future<DayState> state() async =>
        (await bench.habit(habit)).stateOn(today, today: today);
    expect(await state(), DayState.open);
    await repo.toggle(habit, today);
    await repo.toggle(habit, today);
    expect(await state(), DayState.open);
    await repo.toggle(habit, today);
    expect(await state(), DayState.done);
    expect(await answersOn(today), 'Walk');
  });

  test('62.1 numbers and text can be answered or cleared', () async {
    final sleep = await repo.addQuestion(
      habit,
      kind: QuestionKind.number,
      title: 'How far?',
      unit: 'km',
    );
    final where = await repo.addQuestion(
      habit,
      kind: QuestionKind.text,
      title: 'Where?',
    );
    await repo.answerNumber(sleep, today, const Amount(4500));
    await repo.answerText(where, today, 'The river');
    expect(await answersOn(today), '4.5 km, The river');
    await repo.answerNumber(sleep, today, null);
    await repo.answerText(where, today, ' ');
    expect(await answersOn(today), '');
    await expectLater(
      repo.addQuestion(habit, kind: QuestionKind.text, title: ' '),
      throwsA(isA<LabelMissing>()),
    );
  });

  test('62.2 and 62.3 old answers follow a new name and outlive '
      'retiring', () async {
    final b = await repo.addOption(moves, 'Vitamin B');
    for (var i = 0; i < 20; i++) {
      await repo.pickOption(b, today - i);
    }
    await repo.editOption(b, label: 'B12');
    await repo.retireOption(b);
    for (var i = 0; i < 20; i++) {
      expect(await answersOn(today - i), 'B12');
    }
    final question = (await repo.watchQuestions(habit).first).single;
    expect(question.options.single.retired, isTrue);
  });

  test('62.4 two options cannot share a name, and positions are never '
      'reused', () async {
    final walk = await repo.addOption(moves, 'Walk');
    final run = await repo.addOption(moves, 'Run');
    await expectLater(
      repo.addOption(moves, ' walk '),
      throwsA(isA<LabelTaken>()),
    );
    await expectLater(
      repo.editOption(run, label: 'WALK'),
      throwsA(isA<LabelTaken>()),
    );
    await repo.editOption(walk, label: 'walk');
    await repo.retireOption(run);
    await repo.addOption(moves, 'Swim');
    expect(await repo.addOption(moves, 'run'), run);
    final options = (await repo.watchQuestions(habit).first).single.options;
    expect(
      [for (final o in options) (o.label, o.position, o.retired)],
      [('walk', 0, false), ('run', 1, false), ('Swim', 2, false)],
    );
  });

  test('62.5 a removed question keeps its answers', () async {
    final walk = await repo.addOption(moves, 'Walk');
    await repo.pickOption(walk, today - 1);
    await repo.setQuestionRetired(moves, true);
    expect(await answersOn(today - 1), 'Walk');
    expect(await repo.lastAnswers(habit, today), isEmpty);
  });

  test('63.1 to 63.3 each amount keeps its own unit', () async {
    final walk = await repo.addOption(moves, 'Walk', unit: 'steps');
    final jog = await repo.addOption(moves, 'Jog', unit: 'minutes');
    final gym = await repo.addOption(moves, 'Gym');
    await repo.pickOption(walk, today - 1, amount: const Amount.whole(10000));
    await repo.pickOption(jog, today - 1, amount: const Amount.whole(15));
    await repo.pickOption(gym, today - 1);
    await repo.editOption(jog, unit: 'hours');
    await repo.pickOption(jog, today, amount: Amount.one);
    expect(
      await answersOn(today - 1),
      'Walk 10000.0 steps, Jog 15.0 minutes, Gym',
    );
    expect(await answersOn(today), 'Jog 1.0 hours');
  });

  test('deleting a habit erases its questions and answers', () async {
    final walk = await repo.addOption(moves, 'Walk');
    await repo.pickOption(walk, today);
    await repo.pauseHabit(habit, until: today + 3);
    await repo.deleteHabit(habit);
    await repo.purgeDeleted();
    final db = bench.db;
    expect(await db.select(db.answers).get(), isEmpty);
    expect(await db.select(db.questionOptions).get(), isEmpty);
    expect(await db.select(db.questions).get(), isEmpty);
    expect(await db.select(db.pauses).get(), isEmpty);
  });
}
