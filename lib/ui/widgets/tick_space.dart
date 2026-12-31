import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../../domain/history.dart';
import '../app_scope.dart';
import '../describe.dart';
import '../theme.dart';

/// The shapes a day can have besides the bloom.
enum TickShape {
  /// A plain circle, or a ring when there is progress to show.
  circle,

  /// Skipped or paused.
  hatched,

  /// Over a limit, or a slip.
  square,

  /// Done on a day it was not due: the bloom, as an outline.
  openBloom,

  /// A round button, for habits that are never ticked.
  button,
}

/// The mark for one day: a circle that opens into a bloom when it is done, or
/// a ring that fills as an amount grows.
class TickMark extends StatelessWidget {
  const TickMark({
    required this.size,
    required this.done,
    this.progress,
    this.outlined = true,
    this.shape = TickShape.circle,
    this.limit = false,
    this.child,
    super.key,
  });

  final double size;
  final bool done;

  /// How full the ring is, or null for a plain circle.
  final double? progress;

  /// Whether the plain circle is drawn at all.
  final bool outlined;
  final TickShape shape;

  /// Fills the ring in the notice colour, because full is not the aim.
  final bool limit;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: done ? 1 : 0),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Look.bloomTime,
    curve: Look.bloomCurve,
    builder: (context, bloom, child) => CustomPaint(
      painter: _TickPainter(
        bloom: bloom,
        progress: progress,
        outlined: outlined,
        shape: shape,
        fill: context.marks.done,
        ring: limit ? context.colours.tertiary : context.colours.primary,
        over: context.colours.tertiaryContainer,
        button: context.colours.secondaryContainer,
        outline: context.colours.outline,
        emptyRing: context.colours.outlineVariant,
      ),
      child: child,
    ),
    child: SizedBox.square(
      dimension: size,
      child: Center(child: child),
    ),
  );
}

class _TickPainter extends CustomPainter {
  const _TickPainter({
    required this.bloom,
    required this.progress,
    required this.outlined,
    required this.shape,
    required this.fill,
    required this.ring,
    required this.over,
    required this.button,
    required this.outline,
    required this.emptyRing,
  });

  /// 0 is a circle and 1 is the bloom. It passes 1 briefly, as a bounce.
  final double bloom;
  final double? progress;
  final bool outlined;
  final TickShape shape;
  final Color fill;
  final Color ring;
  final Color over;
  final Color button;
  final Color outline;
  final Color emptyRing;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final shown = bloom.clamp(0.0, 1.0);
    if (shown < 1) _paintShape(canvas, box);
    if (shown > 0) {
      canvas.drawPath(
        tickPath(box, bloom),
        Paint()..color = fill.withValues(alpha: shown),
      );
    }
  }

  void _paintShape(Canvas canvas, Rect box) {
    switch (shape) {
      case TickShape.circle:
        _paintCircle(canvas, box);
      case TickShape.hatched:
        _paintHatching(canvas, box);
      case TickShape.square:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            box.deflate(box.width / 20),
            Radius.circular(box.width / 4),
          ),
          Paint()..color = over,
        );
      case TickShape.openBloom:
        final width = box.width / 14;
        canvas.drawPath(
          tickPath(box.deflate(width / 2), 1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = ring,
        );
      case TickShape.button:
        canvas.drawCircle(box.center, box.width / 2, Paint()..color = button);
    }
  }

  void _paintHatching(Canvas canvas, Rect box) {
    final circle = box.deflate(box.width / 20);
    final gap = box.width / 5.5;
    final line = Paint()
      ..color = outline
      ..strokeWidth = box.width / 20;
    canvas
      ..save()
      ..clipPath(Path()..addOval(circle));
    for (var x = box.left - box.height; x < box.right; x += gap) {
      canvas.drawLine(
        Offset(x, box.bottom),
        Offset(x + box.height, box.top),
        line,
      );
    }
    canvas.restore();
  }

  void _paintCircle(Canvas canvas, Rect box) {
    final stroke = Paint()..style = PaintingStyle.stroke;
    final progress = this.progress;
    if (progress == null) {
      if (!outlined) return;
      stroke
        ..color = outline
        ..strokeWidth = 2;
      canvas.drawCircle(box.center, box.width / 2 - 1, stroke);
      return;
    }
    final width = box.width / 11;
    stroke
      ..color = emptyRing
      ..strokeWidth = width;
    canvas.drawCircle(box.center, box.width / 2 - width / 2, stroke);
    if (progress <= 0) return;
    stroke
      ..color = ring
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      box.deflate(width / 2),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      stroke,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      bloom != old.bloom ||
      progress != old.progress ||
      outlined != old.outlined ||
      shape != old.shape ||
      over != old.over ||
      button != old.button ||
      fill != old.fill ||
      ring != old.ring ||
      outline != old.outline ||
      emptyRing != old.emptyRing;
}

/// The tall space at the end of a habit's row. One tap ticks it, adds one step
/// to an amount, logs a slip, or opens the day to log a number.
class TickSpace extends StatelessWidget {
  const TickSpace({
    required this.history,
    required this.day,
    required this.today,
    required this.onTap,
    required this.onHold,
    super.key,
  });

  final HabitHistory history;
  final Day day;
  final Day today;
  final VoidCallback onTap;
  final VoidCallback onHold;

  Habit get habit => history.habit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rule = habit.ruleOn(day);
    final state = history.stateOn(day, today: today);
    final log = history.on(day);
    // A total for the week or month fills one ring across its days.
    final period = rule.countsDays || !rule.kind.isGoal
        ? null
        : history.periodOn(day);
    final done =
        rule.kind.isGoal &&
        (period?.met ?? (state == DayState.done || state == DayState.extra));
    final skipped = state == DayState.skipped;
    final step = rule.show(context, rule.step);
    final word = switch (rule.kind) {
      HabitKind.quit => l10n.slip,
      HabitKind.track => l10n.log,
      HabitKind.yesNo => null,
      _ => l10n.addStep(Formats.of(context).amounts.format(rule.step)),
    };
    final spoken = describeDay(context, history, day, today: today);
    return Semantics(
      container: true,
      button: true,
      checked: rule.kind == HabitKind.yesNo ? done : null,
      label: l10n.tickLabel(
        habit.name,
        rule.kind == HabitKind.quit || period != null
            ? describeRow(context, history, day, today: today)
            : spoken,
      ),
      onTapHint: switch (rule.kind) {
        HabitKind.quit => l10n.actionSlip,
        HabitKind.track => l10n.actionLog,
        HabitKind.yesNo => done ? l10n.actionUntick : l10n.actionTick,
        _ => l10n.actionAdd(step),
      },
      onLongPressHint: l10n.actionDetails,
      onTap: onTap,
      onLongPress: onHold,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        onLongPress: onHold,
        containedInkWell: true,
        borderRadius: const BorderRadius.all(Look.groupCorner),
        child: Center(
          child: TickMark(
            size: Look.tickSize,
            done: done,
            shape: skipped
                ? TickShape.hatched
                : rule.kind == HabitKind.quit || rule.kind == HabitKind.track
                ? TickShape.button
                : TickShape.circle,
            limit: rule.kind == HabitKind.limit,
            progress: !rule.kind.hasAmount || rule.kind == HabitKind.track
                ? null
                : period?.done.ratioOf(period.goal) ??
                      log.total.ratioOf(rule.goal),
            child: done
                ? Icon(
                    Icons.check_rounded,
                    size: 34,
                    color: context.marks.onDone,
                  )
                : word == null || skipped
                ? null
                : Padding(
                    padding: const EdgeInsets.all(9),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        word,
                        style: context.text.number.copyWith(
                          color:
                              rule.kind.hasAmount &&
                                  rule.kind != HabitKind.track
                              ? null
                              : context.colours.onSurface,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// One day in a calendar. Each state has its own shape or mark, so colour is
/// never the only clue.
class DayCell extends StatelessWidget {
  const DayCell({
    required this.state,
    this.day,
    this.share = 0.5,
    this.isToday = false,
    super.key,
  });

  /// Null for the small samples in the key under a calendar.
  final Day? day;
  final DayState state;

  /// How much of the goal was reached, when it was partly done.
  final double share;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final colours = context.colours;
    final day = this.day;
    final done = state == DayState.done;
    final quiet = switch (state) {
      DayState.notStarted || DayState.future || DayState.rest => true,
      _ => false,
    };
    final mark = TickMark(
      size: day == null ? 26 : 40,
      done: done,
      outlined: false,
      progress: state == DayState.partlyDone ? share : null,
      shape: switch (state) {
        DayState.skipped || DayState.paused => TickShape.hatched,
        DayState.over => TickShape.square,
        DayState.extra => TickShape.openBloom,
        _ => TickShape.circle,
      },
      child: day == null
          ? null
          : Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.all(2),
              alignment: Alignment.center,
              // Keeps the date readable over the hatching.
              decoration: switch (state) {
                DayState.skipped || DayState.paused => BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.marks.page,
                ),
                _ => null,
              },
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${day.date.day}',
                  style: context.text.small.copyWith(
                    fontVariations: [
                      FontVariation('wght', done ? 700 : (quiet ? 400 : 550)),
                    ],
                    color: done
                        ? context.marks.onDone
                        : state == DayState.over
                        ? colours.onTertiaryContainer
                        : quiet
                        ? colours.onSurfaceVariant
                        : colours.onSurface,
                  ),
                ),
              ),
            ),
    );
    final below = _below(context);
    if (day == null) {
      return Stack(alignment: Alignment.center, children: [mark, ?below]);
    }
    return Container(
      height: 52,
      alignment: Alignment.center,
      decoration: isToday
          ? BoxDecoration(
              border: Border.all(color: colours.primary, width: 2),
              borderRadius: BorderRadius.circular(Look.fieldCorner),
            )
          : null,
      child: Stack(
        alignment: Alignment.center,
        children: [
          mark,
          if (below != null) Positioned(bottom: 0, child: below),
        ],
      ),
    );
  }

  /// The small mark under a date that has no shape of its own.
  Widget? _below(BuildContext context) => switch (state) {
    DayState.missed => _dot(
      Border.all(color: context.colours.outline, width: 2),
    ),
    DayState.logged => _dot(null, context.colours.primary),
    DayState.notLogged => Text(
      '?',
      textScaler: TextScaler.noScaling,
      style: context.text.small.copyWith(
        fontSize: 13,
        height: 1,
        color: context.colours.onSurfaceVariant,
      ),
    ),
    _ => null,
  };

  Widget _dot(BoxBorder? border, [Color? fill]) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: border,
      color: fill,
    ),
  );
}
