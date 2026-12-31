import 'amount.dart';

/// "What did you do?": what a habit asks after a tick. Answers are a record.
/// They never change whether a day is done.
///
/// Stored by name, so never rename a value.
enum QuestionKind { choices, number, text }

class Question {
  const Question({
    required this.id,
    required this.kind,
    required this.title,
    this.unit = '',
    this.options = const [],
    this.retired = false,
  });

  final String id;
  final QuestionKind kind;
  final String title;

  /// For numbers. Each option of a choice has its own.
  final String unit;
  final List<QuestionOption> options;

  /// No longer asked. Its old answers can still be read.
  final bool retired;
}

class QuestionOption {
  const QuestionOption({
    required this.id,
    required this.label,
    required this.unit,
    required this.position,
    this.retired = false,
  });

  final String id;
  final String label;

  /// Empty when there is no amount to record.
  final String unit;

  /// Never changes and is never reused, because the option's colour comes
  /// from it.
  final int position;
  final bool retired;
}

/// One picked option, one number or one line of text on one day.
class Answer {
  const Answer({
    required this.questionId,
    this.optionId,
    this.amount,
    this.unit = '',
    this.text,
  });

  final String questionId;
  final String? optionId;
  final Amount? amount;

  /// The unit when it was answered.
  final String unit;
  final String? text;
}
