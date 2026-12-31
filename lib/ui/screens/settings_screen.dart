import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../app_scope.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _lastDayEndHour = 6;

  String _hour(BuildContext context, int minutes) => minutes == 0
      ? context.l10n.midnight
      : Formats.of(context).time(DateTime.utc(2000, 1, 1, 0, minutes));

  Future<void> _pickDayEnd(BuildContext context, int current) async {
    final repository = context.app.repository;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        child: RadioGroup<int>(
          groupValue: current,
          onChanged: (value) => Navigator.pop(context, value),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Look.pageMargin,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.dayEnds, style: context.text.sheetTitle),
                    Text(
                      context.l10n.dayEndNote,
                      style: context.text.bodyLarge!.copyWith(
                        color: context.colours.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              for (var hour = 0; hour <= _lastDayEndHour; hour++)
                RadioListTile<int>(
                  value: hour * 60,
                  title: Text(_hour(context, hour * 60)),
                ),
              const SizedBox(height: Look.sectionGap),
            ],
          ),
        ),
      ),
    );
    if (picked != null && picked != current && context.mounted) {
      await save(context, () => repository.setDayEnd(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (:repository, :settings, today: _) = context.app;
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Look.pageMargin,
        Look.sectionGap,
        Look.pageMargin,
        Look.gap,
      ),
      child: Text(text, style: context.text.sectionTitle),
    );
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(Look.pageMargin),
          child: Semantics(
            header: true,
            child: Text(l10n.tabSettings, style: context.text.pageTitle),
          ),
        ),
        ListTile(
          title: Text(l10n.dayEnds),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _hour(context, settings.dayEndMinutes),
                style: context.text.number.copyWith(
                  color: context.colours.primary,
                ),
              ),
              Text(l10n.dayEndsSub),
            ],
          ),
          onTap: () => unawaited(_pickDayEnd(context, settings.dayEndMinutes)),
        ),
        title(l10n.weekStarts),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Look.gap,
                children: [
                  for (final day in {
                    DateTime.monday,
                    DateTime.saturday,
                    DateTime.sunday,
                    settings.weekStart,
                  })
                    ChoiceChip(
                      label: Text(Formats.of(context).fullWeekday(day)),
                      selected: settings.weekStart == day,
                      onSelected: (_) => unawaited(
                        save(context, () => repository.setWeekStart(day)),
                      ),
                    ),
                ],
              ),
              Text(
                l10n.weekStartsSub,
                style: context.text.small.copyWith(
                  color: context.colours.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        title(l10n.theme),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
          child: Wrap(
            spacing: Look.gap,
            children: [
              for (final mode in ThemeMode.values)
                ChoiceChip(
                  label: Text(switch (mode) {
                    ThemeMode.system => l10n.themeSystem,
                    ThemeMode.light => l10n.themeLight,
                    ThemeMode.dark => l10n.themeDark,
                  }),
                  selected: settings.theme == mode,
                  onSelected: (_) => unawaited(
                    save(
                      context,
                      () => repository.setSetting(
                        AppSettings.themeKey,
                        mode.name,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        title(l10n.colour),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Look.gap,
                runSpacing: Look.gap,
                children: [
                  for (final palette in Palette.values)
                    ChoiceChip(
                      label: Text(switch (palette) {
                        Palette.turquoise => l10n.colourTurquoise,
                        Palette.peach => l10n.colourPeach,
                        Palette.phone => l10n.colourPhone,
                      }),
                      selected: settings.palette == palette,
                      onSelected: (_) => unawaited(
                        save(
                          context,
                          () => repository.setSetting(
                            AppSettings.paletteKey,
                            palette.name,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Look.gap),
              Text(
                l10n.colourPhoneNote,
                style: context.text.small.copyWith(
                  color: context.colours.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        title(l10n.about),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Look.pageMargin),
          child: Text(l10n.privacyLine, style: context.text.bodyLarge),
        ),
        ListTile(
          title: Text(l10n.licences),
          onTap: () =>
              showLicensePage(context: context, applicationName: l10n.appName),
        ),
        const _Version(),
        const SizedBox(height: Look.sectionGap),
      ],
    );
  }
}

class _Version extends StatefulWidget {
  const _Version();

  @override
  State<_Version> createState() => _VersionState();
}

class _VersionState extends State<_Version> {
  final _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _info,
    builder: (context, info) => switch (info.data) {
      final data? => ListTile(title: Text(context.l10n.version(data.version))),
      null => const SizedBox.shrink(),
    },
  );
}
