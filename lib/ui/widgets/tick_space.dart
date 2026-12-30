import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/day.dart';
import '../../domain/habit.dart';
import '../app_scope.dart';
import '../theme.dart';

/// The mark for one day: a circle that opens into a bloom when it is done, or
/// a ring that fills as an amount grows.
class TickMark extends StatelessWidget {
  const TickMark({
    required this.size,
    required this.done,
    this.progress,
    this.outlined = true,
    this.child,
    super.key,
  });

  final double size;
  final bool done;

  /// How full the ring is, or null for a plain circle.
  final double? progress;

  /// Whether the plain circle is drawn at all.
  final bool outlined;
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
        fill: context.marks.done,
        ring: context.colours.primary,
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
    required this.fill,
    required this.ring,
    required this.outline,
    required this.emptyRing,
  });

  /// 0 is a circle and 1 is the bloom. It passes 1 briefly, as a bounce.
  final double bloom;
  final double? progress;
  final bool outlined;
  final Color fill;
  final Color ring;
  final Color outline;
  final Color emptyRing;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final shown = bloom.clamp(0.0, 1.0);
    if (shown < 1) _paintCircle(canvas, box);
    if (shown > 0) {
      canvas.drawPath(
        tickPath(box, bloom),
        Paint()..color = fill.withValues(alpha: shown),
      );
    }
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
      fill != old.fill ||
      ring != old.ring ||
      outline != old.outline ||
      emptyRing != old.emptyRing;
}

/// How a day reads aloud, such as "done, 8 of 8 glasses".
String describeDay(
  BuildContext context,
  HabitRule rule,
  DayState state,
  DayTotal log,
) {
  final l10n = context.l10n;
  if (rule.kind.hasAmount && log.logs > 0) {
    final done = Formats.of(context).amounts.format(log.total);
    final goal = rule.show(context, rule.goal);
    return state == DayState.done
        ? l10n.stateDoneAmount(done, goal)
        : l10n.statePartly(done, goal);
  }
  return switch (state) {
    DayState.done => l10n.stateDone,
    DayState.missed => l10n.stateMissed,
    DayState.notStarted => l10n.stateNotStarted,
    DayState.future => l10n.stateFuture,
    DayState.open || DayState.partlyDone => l10n.stateNotDone,
  };
}

/// The tall space at the end of a habit's row. One tap ticks it, or adds one
/// step to an amount.
class TickSpace extends StatelessWidget {
  const TickSpace({
    required this.habit,
    required this.day,
    required this.today,
    required this.log,
    required this.onTap,
    required this.onHold,
    super.key,
  });

  final Habit habit;
  final Day day;
  final Day today;
  final DayTotal log;
  final VoidCallback onTap;
  final VoidCallback onHold;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rule = habit.ruleOn(day);
    final state = judge(habit, day, log, today: today);
    final done = state == DayState.done;
    final step = rule.show(context, rule.step);
    return Semantics(
      container: true,
      button: true,
      checked: rule.kind == HabitKind.yesNo ? done : null,
      label: l10n.tickLabel(habit.name, describeDay(context, rule, state, log)),
      onTapHint: rule.kind.hasAmount
          ? l10n.actionAdd(step)
          : done
          ? l10n.actionUntick
          : l10n.actionTick,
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
            progress: rule.kind.hasAmount ? log.total.ratioOf(rule.goal) : null,
            child: done
                ? Icon(
                    Icons.check_rounded,
                    size: 34,
                    color: context.marks.onDone,
                  )
                : rule.kind.hasAmount
                ? Padding(
                    padding: const EdgeInsets.all(9),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        l10n.addStep(
                          Formats.of(context).amounts.format(rule.step),
                        ),
                        style: context.text.number,
                      ),
                    ),
                  )
                : null,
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
    required this.day,
    required this.state,
    required this.share,
    required this.isToday,
    super.key,
  });

  final Day day;
  final DayState state;
  final double share;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final colours = context.colours;
    final done = state == DayState.done;
    final quiet = state == DayState.notStarted || state == DayState.future;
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
          TickMark(
            size: 40,
            done: done,
            outlined: false,
            progress: state == DayState.partlyDone ? share : null,
            child: Padding(
              padding: const EdgeInsets.all(8),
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
                        : quiet
                        ? colours.onSurfaceVariant
                        : colours.onSurface,
                  ),
                ),
              ),
            ),
          ),
          if (state == DayState.missed)
            Positioned(
              bottom: 0,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: colours.outline, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
