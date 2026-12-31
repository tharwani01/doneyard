import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../domain/amount.dart';
import '../domain/day.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

/// The choices on the settings page.
class AppSettings {
  const AppSettings(this._values);

  final Map<String, String> _values;

  static const themeKey = 'theme';
  static const paletteKey = 'palette';

  int get dayEndMinutes => HabitRepository.dayEndFrom(_values);

  /// Monday is 1. Only missing for a moment, the first time the app opens.
  int get weekStart =>
      HabitRepository.weekStartFrom(_values) ?? DateTime.monday;
  bool get hasWeekStart => HabitRepository.weekStartFrom(_values) != null;
  ThemeMode get theme =>
      ThemeMode.values.asNameMap()[_values[themeKey]] ?? ThemeMode.system;
  Palette get palette =>
      Palette.values.asNameMap()[_values[paletteKey]] ?? Palette.standard;
}

/// Gives every screen the repository, the settings and the current day.
class AppScope extends StatefulWidget {
  const AppScope({
    required this.repository,
    required this.builder,
    this.clock = DateTime.now,
    super.key,
  });

  final HabitRepository repository;
  final Clock clock;
  final WidgetBuilder builder;

  static AppScopeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Scope>()!.data;

  @override
  State<AppScope> createState() => _AppScopeState();
}

typedef AppScopeData = ({
  HabitRepository repository,
  AppSettings settings,
  Day today,
});

class _AppScopeState extends State<AppScope> with WidgetsBindingObserver {
  late final StreamSubscription<Map<String, String>> _subscription;
  AppSettings? _settings;
  late Day _today;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = widget.repository.watchSettings().listen((values) {
      _settings = AppSettings(values);
      _refreshDay();
    });
  }

  /// Works out today again, then sleeps until the day ends. It wakes at least
  /// once a minute, because the phone's clock or time zone can change.
  void _refreshDay() {
    final settings = _settings;
    if (settings == null || !mounted) return;
    final now = widget.clock();
    setState(() => _today = Day.at(now, dayEndMinutes: settings.dayEndMinutes));
    final untilNext = nextDayStart(
      now,
      dayEndMinutes: settings.dayEndMinutes,
    ).difference(now);
    const minute = Duration(minutes: 1);
    _timer?.cancel();
    _timer = Timer(
      untilNext > Duration.zero && untilNext < minute ? untilNext : minute,
      _refreshDay,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDay();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    // The first read takes a few milliseconds, behind the launch screen.
    if (settings == null) return const SizedBox.shrink();
    return _Scope(
      data: (repository: widget.repository, settings: settings, today: _today),
      child: Builder(builder: widget.builder),
    );
  }
}

class _Scope extends InheritedWidget {
  const _Scope({required this.data, required super.child});

  final AppScopeData data;

  @override
  bool updateShouldNotify(_Scope old) =>
      data.today != old.data.today || data.settings != old.data.settings;
}

/// Writes numbers and dates the way the phone's region does, even where the
/// app's words are not translated yet.
class Formats {
  Formats._(this.amounts, this._dates, this._use24Hours);

  factory Formats.of(BuildContext context) {
    final phone = View.of(context).platformDispatcher.locale;
    final app = Localizations.localeOf(context);
    return Formats._(
      AmountFormat(phone.toLanguageTag()),
      Intl.verifiedLocale(
        phone.languageCode == app.languageCode
            ? phone.toLanguageTag()
            : app.toLanguageTag(),
        DateFormat.localeExists,
        onFailure: (_) => 'en',
      )!,
      MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  final AmountFormat amounts;
  final String _dates;
  final bool _use24Hours;

  String longDay(Day day) => DateFormat.MMMMEEEEd(_dates).format(day.date);
  String shortDay(Day day) => DateFormat.yMMMd(_dates).format(day.date);
  String weekday(Day day) => DateFormat.E(_dates).format(day.date);
  String month(Day day) => DateFormat.yMMMM(_dates).format(day.date);
  String time(DateTime time) =>
      (_use24Hours ? DateFormat.Hm(_dates) : DateFormat.jm(_dates)).format(
        time,
      );

  /// A day close to today, such as "Mon, 11 Jan".
  String nearDay(Day day) => DateFormat.MMMEd(_dates).format(day.date);
  String dayAndMonth(Day day) => DateFormat.MMMMd(_dates).format(day.date);

  // 5 January 1970 was a Monday.
  static Day _someWeekday(int weekday) => Day(3 + weekday);

  /// "Mon" for 1.
  String weekdayName(int weekday) =>
      DateFormat.E(_dates).format(_someWeekday(weekday).date);

  /// "Monday" for 1.
  String fullWeekday(int weekday) =>
      DateFormat.EEEE(_dates).format(_someWeekday(weekday).date);

  /// The seven weekdays in order, from [first].
  Iterable<int> weekFrom(int first) =>
      Iterable.generate(7, (i) => (first - 1 + i) % 7 + 1);

  /// The first day of the week where the phone is set to be. Monday is 1.
  static int phoneFirstWeekday(Locale phone) =>
      DateFormat.E(
        Intl.verifiedLocale(
          phone.toLanguageTag(),
          DateFormat.localeExists,
          onFailure: (_) => 'en',
        ),
      ).dateSymbols.FIRSTDAYOFWEEK +
      1;
}

extension ContextShortcuts on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
  AppScopeData get app => AppScope.of(this);
  ColorScheme get colours => Theme.of(this).colorScheme;
  Marks get marks => Theme.of(this).extension<Marks>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Runs a change, and says so if it could not be saved.
Future<void> save(BuildContext context, Future<void> Function() change) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = context.l10n.somethingWrong;
  try {
    await change();
  } on Exception {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Shows [message] with an Undo button for five seconds, or for thirty when a
/// screen reader needs time to reach it.
void offerUndo(
  BuildContext context,
  String message,
  Future<void> Function() undo,
) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        persist: false,
        duration: Duration(
          seconds: MediaQuery.accessibleNavigationOf(context) ? 30 : 5,
        ),
        action: SnackBarAction(
          label: context.l10n.undo,
          onPressed: () => unawaited(undo()),
        ),
      ),
    );
}
