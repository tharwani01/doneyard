import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'app_scope.dart';
import 'screens/habits_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'theme.dart';

class DoneyardApp extends StatelessWidget {
  const DoneyardApp({
    required this.repository,
    this.clock = DateTime.now,
    super.key,
  });

  final HabitRepository repository;
  final Clock clock;

  @override
  Widget build(BuildContext context) => AppScope(
    repository: repository,
    clock: clock,
    builder: (context) {
      final settings = context.app.settings;
      return DynamicColorBuilder(
        builder: (light, dark) => MaterialApp(
          onGenerateTitle: (context) => context.l10n.appName,
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          themeMode: settings.theme,
          theme: buildTheme(
            Brightness.light,
            palette: settings.palette,
            phoneColours: light,
          ),
          darkTheme: buildTheme(
            Brightness.dark,
            palette: settings.palette,
            phoneColours: dark,
          ),
          // Android 14 and older shade the status bar unless told not to.
          builder: (context, child) => AnnotatedRegion(
            value:
                (Theme.of(context).brightness == Brightness.light
                        ? SystemUiOverlayStyle.dark
                        : SystemUiOverlayStyle.light)
                    .copyWith(statusBarColor: Colors.transparent),
            child: child!,
          ),
          home: const HomeScreen(),
        ),
      );
    },
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  /// The first time the app opens, weeks start as they do where the phone is.
  /// This waits for the date formats, which load with the first screen.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final (:repository, :settings, today: _) = context.app;
    if (settings.hasWeekStart) return;
    unawaited(
      repository.chooseFirstWeekStart(
        Formats.phoneFirstWeekday(View.of(context).platformDispatcher.locale),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: switch (_tab) {
            0 => const TodayScreen(),
            1 => const HabitsScreen(),
            _ => const SettingsScreen(),
          },
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (tab) => setState(() => _tab = tab),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.check_circle_outline_rounded),
              selectedIcon: const Icon(Icons.check_circle_rounded),
              label: l10n.tabToday,
            ),
            NavigationDestination(
              icon: const Icon(Icons.view_agenda_outlined),
              selectedIcon: const Icon(Icons.view_agenda_rounded),
              label: l10n.tabHabits,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded),
              label: l10n.tabSettings,
            ),
          ],
        ),
      ),
    );
  }
}
