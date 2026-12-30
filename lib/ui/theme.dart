import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// Every colour, size, shape and text style in the app comes from this file.
// The values are explained in the design document; see docs/design.md.

/// The colour sets on the settings page. Stored by name.
enum Palette {
  turquoise,
  peach,

  /// From the phone's wallpaper, on Android 12 and newer.
  phone;

  /// What the app looks like until someone picks a colour.
  static const standard = turquoise;
}

abstract final class Look {
  static const pageMargin = 16.0;
  static const gap = 8.0;
  static const sectionGap = 24.0;

  static const rowHeight = 76.0;
  static const rowGap = 3.0;
  static const tickWidth = 80.0;
  static const tickSize = 56.0;
  static const touchTarget = 48.0;
  static const buttonHeight = 56.0;
  static const addButton = 60.0;

  static const groupCorner = Radius.circular(24);
  static const innerCorner = Radius.circular(6);
  static const pressedCorner = 12.0;
  static const chipCorner = 14.0;
  static const fieldCorner = 16.0;
  static const addCorner = 20.0;
  static const sheetCorner = Radius.circular(32);

  static const bloomTime = Duration(milliseconds: 420);
  static const bloomCurve = Curves.easeOutBack;

  static const font = 'Google Sans Flex';

  /// The corners of row [index] in a group of [count] rows.
  static BorderRadius rowCorners(int index, int count) => BorderRadius.vertical(
    top: index == 0 ? groupCorner : innerCorner,
    bottom: index == count - 1 ? groupCorner : innerCorner,
  );
}

/// Colours that Material has no role for.
@immutable
class Marks extends ThemeExtension<Marks> {
  const Marks({
    required this.done,
    required this.onDone,
    required this.page,
    required this.card,
  });

  factory Marks.of(ColorScheme scheme, {required Palette palette}) {
    final light = scheme.brightness == Brightness.light;
    // A wallpaper's own primaryContainer can be almost white.
    final phone = palette == Palette.phone;
    return Marks(
      done: phone ? scheme.primary : scheme.primaryContainer,
      onDone: switch (palette) {
        Palette.turquoise => const Color(0xFF00201D),
        Palette.peach => const Color(0xFF370E00),
        Palette.phone => scheme.onPrimary,
      },
      page: light ? scheme.surfaceContainer : scheme.surface,
      card: light ? scheme.surfaceContainerLowest : scheme.surfaceContainerHigh,
    );
  }

  final Color done;
  final Color onDone;
  final Color page;
  final Color card;

  @override
  Marks copyWith({Color? done, Color? onDone, Color? page, Color? card}) =>
      Marks(
        done: done ?? this.done,
        onDone: onDone ?? this.onDone,
        page: page ?? this.page,
        card: card ?? this.card,
      );

  @override
  Marks lerp(Marks? other, double t) => other == null
      ? this
      : Marks(
          done: Color.lerp(done, other.done, t)!,
          onDone: Color.lerp(onDone, other.onDone, t)!,
          page: Color.lerp(page, other.page, t)!,
          card: Color.lerp(card, other.card, t)!,
        );
}

/// Google Sans Flex at [weight], with rounded ends for titles and numbers.
TextStyle _flex(
  double size,
  double weight, {
  bool rounded = false,
  double? height,
}) => TextStyle(
  fontFamily: Look.font,
  fontSize: size,
  height: height,
  letterSpacing: 0,
  // For scripts the font does not cover, which use the phone's own font.
  fontWeight: weight >= 600 ? FontWeight.w600 : FontWeight.w400,
  fontVariations: [
    FontVariation('wght', weight),
    FontVariation('ROND', rounded ? 100 : 0),
  ],
);

extension DoneyardText on TextTheme {
  /// The number inside the bloom on a habit's page.
  TextStyle get bloomNumber =>
      displayLarge!.merge(_flex(60, 650, rounded: true, height: 1));
  TextStyle get pageTitle =>
      headlineLarge!.merge(_flex(34, 600, rounded: true, height: 1.15));
  TextStyle get sheetTitle =>
      headlineSmall!.merge(_flex(24, 600, rounded: true, height: 1.2));
  TextStyle get sectionTitle =>
      titleMedium!.merge(_flex(18, 600, rounded: true));
  TextStyle get habitName => titleMedium!.merge(_flex(18, 550, height: 1.25));
  TextStyle get small => bodyMedium!.merge(_flex(15, 400));
  TextStyle get number =>
      titleLarge!.merge(_flex(19, 650, rounded: true, height: 1.1));
}

ThemeData buildTheme(
  Brightness brightness, {
  Palette palette = Palette.standard,
  ColorScheme? phoneColours,
}) {
  // Older phones have no wallpaper colours to give.
  if (palette == Palette.phone && phoneColours == null) {
    palette = Palette.standard;
  }
  final light = brightness == Brightness.light;
  final scheme = switch (palette) {
    Palette.turquoise => light ? _turquoiseLight : _turquoiseDark,
    Palette.peach => light ? _peachLight : _peachDark,
    Palette.phone => phoneColours!,
  };
  final marks = Marks.of(scheme, palette: palette);
  final base = ThemeData(colorScheme: scheme, fontFamily: Look.font);
  final label = _flex(17, 600);

  final pressShape = WidgetStateProperty.resolveWith<OutlinedBorder>(
    (states) => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        states.contains(WidgetState.pressed)
            ? Look.pressedCorner
            : Look.buttonHeight / 2,
      ),
    ),
  );
  ButtonStyle button(Color background, Color foreground) =>
      FilledButton.styleFrom(
        minimumSize: const Size(Look.touchTarget, Look.buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: label,
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        side: BorderSide.none,
      ).copyWith(shape: pressShape);

  return base.copyWith(
    extensions: [marks],
    scaffoldBackgroundColor: marks.page,
    textTheme: base.textTheme.copyWith(
      bodyLarge: base.textTheme.bodyLarge!.merge(_flex(16, 400)),
      bodyMedium: base.textTheme.bodyMedium!.merge(_flex(16, 400)),
      labelLarge: base.textTheme.labelLarge!.merge(_flex(16, 550)),
      titleLarge: base.textTheme.titleLarge!.merge(
        _flex(21, 550, rounded: true),
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: marks.page,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      systemOverlayStyle:
          (light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
              .copyWith(statusBarColor: Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: button(scheme.primary, scheme.onPrimary),
    ),
    // The quieter choice. It is filled too, because colour separates things
    // here and borders do not.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(scheme.secondaryContainer, scheme.onSecondaryContainer),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(Look.touchTarget, Look.touchTarget),
        textStyle: _flex(16, 600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: marks.page,
      selectedColor: scheme.primary,
      checkmarkColor: scheme.onPrimary,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      labelStyle: _flex(16, 550).copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurface,
        ),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BorderSide.none
            : BorderSide(color: scheme.outline),
      ),
      shape: WidgetStateOutlinedBorder.resolveWith(
        (states) => RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            states.contains(WidgetState.selected) ? 24 : Look.chipCorner,
          ),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: marks.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Look.fieldCorner),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Look.fieldCorner),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Look.fieldCorner),
        borderSide: BorderSide(color: scheme.primary, width: 3),
      ),
      errorMaxLines: 4,
      helperMaxLines: 4,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: marks.page,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Look.sheetCorner),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Look.fieldCorner),
      ),
      contentTextStyle: _flex(16, 400).copyWith(color: scheme.onInverseSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 76,
      backgroundColor: marks.card,
      indicatorColor: scheme.secondaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => _flex(14, states.contains(WidgetState.selected) ? 700 : 550)
            .copyWith(
              color: states.contains(WidgetState.selected)
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
            ),
      ),
    ),
  );
}

/// The tick outline. t = 0 is a circle, t = 1 is the six-petal bloom; animate t to morph.
Path tickPath(Rect box, double t) {
  const n = 144;
  final c = box.center, r = box.shortestSide / 2, p = Path();
  for (var i = 0; i < n; i++) {
    final a = 2 * math.pi * i / n;
    final bloom = .948 + .06 * math.cos(6 * a) - .018 * math.cos(12 * a);
    final k = .98 + (bloom - .98) * t;
    final q = Offset(c.dx + r * k * math.sin(a), c.dy - r * k * math.cos(a));
    i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
  }
  return p..close();
}

// Made with Google's Material colour utilities, fidelity variant, from the
// seeds #40E0D0 and #FFA585.

const _turquoiseLight = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF006A62),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFF40E0D0),
  onPrimaryContainer: Color(0xFF006058),
  secondary: Color(0xFF3B6D66),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFB8EDE4),
  onSecondaryContainer: Color(0xFF3B6D66),
  tertiary: Color(0xFF815600),
  tertiaryContainer: Color(0xFFFFBE59),
  onTertiaryContainer: Color(0xFF744D00),
  surface: Color(0xFFF4FBF8),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFEEF5F3),
  surfaceContainer: Color(0xFFE8EFED),
  surfaceContainerHigh: Color(0xFFE2EAE7),
  surfaceContainerHighest: Color(0xFFDDE4E2),
  onSurface: Color(0xFF161D1C),
  onSurfaceVariant: Color(0xFF3C4A47),
  outline: Color(0xFF6B7A77),
  outlineVariant: Color(0xFFBACAC6),
  error: Color(0xFFBA1A1A),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF93000A),
  inverseSurface: Color(0xFF2B3230),
  onInverseSurface: Color(0xFFEBF2F0),
  inversePrimary: Color(0xFF3ADCCC),
);

const _turquoiseDark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF66FDEC),
  onPrimary: Color(0xFF003732),
  primaryContainer: Color(0xFF40E0D0),
  onPrimaryContainer: Color(0xFF006058),
  secondary: Color(0xFF8BBFB7),
  onSecondary: Color(0xFF003732),
  secondaryContainer: Color(0xFF194F49),
  onSecondaryContainer: Color(0xFF8BBFB7),
  tertiary: Color(0xFFFFE1BB),
  tertiaryContainer: Color(0xFFFFBE59),
  onTertiaryContainer: Color(0xFF744D00),
  surface: Color(0xFF0E1514),
  surfaceContainerLowest: Color(0xFF090F0E),
  surfaceContainerLow: Color(0xFF161D1C),
  surfaceContainer: Color(0xFF1A2120),
  surfaceContainerHigh: Color(0xFF242B2A),
  surfaceContainerHighest: Color(0xFF2F3635),
  onSurface: Color(0xFFDDE4E2),
  onSurfaceVariant: Color(0xFFBACAC6),
  outline: Color(0xFF859491),
  outlineVariant: Color(0xFF3C4A47),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF690005),
  errorContainer: Color(0xFF93000A),
  onErrorContainer: Color(0xFFFFDAD6),
  inverseSurface: Color(0xFFDDE4E2),
  onInverseSurface: Color(0xFF2B3230),
  inversePrimary: Color(0xFF006A62),
);

const _peachLight = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF914B31),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFFFA585),
  onPrimaryContainer: Color(0xFF793820),
  secondary: Color(0xFF7A5447),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFFECCBB),
  onSecondaryContainer: Color(0xFF7A5447),
  tertiary: Color(0xFF006A64),
  tertiaryContainer: Color(0xFF6FCBC2),
  onTertiaryContainer: Color(0xFF00554F),
  surface: Color(0xFFFFF8F6),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFFFF1EC),
  surfaceContainer: Color(0xFFFAEBE6),
  surfaceContainerHigh: Color(0xFFF4E5E1),
  surfaceContainerHighest: Color(0xFFEEDFDB),
  onSurface: Color(0xFF211A18),
  onSurfaceVariant: Color(0xFF54433E),
  outline: Color(0xFF86736C),
  outlineVariant: Color(0xFFD9C1BA),
  error: Color(0xFFBA1A1A),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF93000A),
  inverseSurface: Color(0xFF372F2C),
  onInverseSurface: Color(0xFFFDEEE9),
  inversePrimary: Color(0xFFFFB59B),
);

const _peachDark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFFFCCBB),
  onPrimary: Color(0xFF571F08),
  primaryContainer: Color(0xFFFFA585),
  onPrimaryContainer: Color(0xFF793820),
  secondary: Color(0xFFDAAB9B),
  onSecondary: Color(0xFF571F08),
  secondaryContainer: Color(0xFF603E32),
  onSecondaryContainer: Color(0xFFDAAB9B),
  tertiary: Color(0xFF8BE7DE),
  tertiaryContainer: Color(0xFF6FCBC2),
  onTertiaryContainer: Color(0xFF00554F),
  surface: Color(0xFF191210),
  surfaceContainerLowest: Color(0xFF130D0B),
  surfaceContainerLow: Color(0xFF211A18),
  surfaceContainer: Color(0xFF251E1B),
  surfaceContainerHigh: Color(0xFF302826),
  surfaceContainerHighest: Color(0xFF3B3330),
  onSurface: Color(0xFFEEDFDB),
  onSurfaceVariant: Color(0xFFD9C1BA),
  outline: Color(0xFFA18C85),
  outlineVariant: Color(0xFF54433E),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF690005),
  errorContainer: Color(0xFF93000A),
  onErrorContainer: Color(0xFFFFDAD6),
  inverseSurface: Color(0xFFEEDFDB),
  onInverseSurface: Color(0xFF372F2C),
  inversePrimary: Color(0xFF914B31),
);
