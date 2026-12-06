import 'package:flutter/material.dart';

/// How the gallery picks between dark and light colours.
enum SnapGalleryThemeMode {
  /// Premium dark theme (default).
  dark,

  /// Light theme.
  light,

  /// Follow the platform brightness.
  system,
}

/// The colour palette of the gallery.
@immutable
class SnapGalleryColors {
  /// Creates a custom palette.
  const SnapGalleryColors({
    required this.background,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.text,
    required this.secondary,
    required this.error,
  });

  /// Default dark palette.
  static const SnapGalleryColors dark = SnapGalleryColors(
    background: Color(0xFF090D16),
    surface: Color(0xFF151D2C),
    primary: Color(0xFF3B82F6),
    accent: Color(0xFF00D6A0),
    text: Color(0xFFF8FAFC),
    secondary: Color(0xFF9CA3AF),
    error: Color(0xFFF05252),
  );

  /// Default light palette.
  static const SnapGalleryColors light = SnapGalleryColors(
    background: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    primary: Color(0xFF3B82F6),
    accent: Color(0xFF00A67E),
    text: Color(0xFF0F172A),
    secondary: Color(0xFF64748B),
    error: Color(0xFFDC2626),
  );

  /// Screen background.
  final Color background;

  /// Cards, sheets and placeholders.
  final Color surface;

  /// Primary action colour (selection, buttons).
  final Color primary;

  /// Accent colour (highlights, limited-access banner).
  final Color accent;

  /// Primary text colour.
  final Color text;

  /// Secondary text and icon colour.
  final Color secondary;

  /// Error colour.
  final Color error;

  /// Returns a copy with the given colours replaced.
  SnapGalleryColors copyWith({
    Color? background,
    Color? surface,
    Color? primary,
    Color? accent,
    Color? text,
    Color? secondary,
    Color? error,
  }) {
    return SnapGalleryColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      primary: primary ?? this.primary,
      accent: accent ?? this.accent,
      text: text ?? this.text,
      secondary: secondary ?? this.secondary,
      error: error ?? this.error,
    );
  }
}

/// Typography used by the gallery.
@immutable
class SnapGalleryTypography {
  /// Creates a typography definition.
  const SnapGalleryTypography({
    this.fontFamily,
    this.title,
    this.body,
    this.caption,
  });

  /// Font family applied to every text style.
  final String? fontFamily;

  /// Overrides the title style (header, screen titles).
  final TextStyle? title;

  /// Overrides the body style.
  final TextStyle? body;

  /// Overrides the caption style (counts, durations).
  final TextStyle? caption;
}

/// Shape of the selection indicator.
enum SelectionIndicatorShape {
  /// Numbered circle (default).
  circle,

  /// Rounded square.
  roundedSquare,
}

/// Appearance of the selection badge shown on selected thumbnails.
@immutable
class SelectionIndicatorStyle {
  /// Creates a style.
  const SelectionIndicatorStyle({
    this.shape = SelectionIndicatorShape.circle,
    this.size = 24,
    this.selectedColor,
    this.unselectedBorderColor,
    this.borderWidth = 1.5,
    this.showNumber = true,
  });

  /// Badge shape.
  final SelectionIndicatorShape shape;

  /// Badge diameter / edge length in logical pixels.
  final double size;

  /// Fill colour when selected; defaults to the theme primary colour.
  final Color? selectedColor;

  /// Border colour when not selected; defaults to white.
  final Color? unselectedBorderColor;

  /// Border width.
  final double borderWidth;

  /// Show the selection order number (otherwise a check mark is shown).
  final bool showNumber;
}

/// Header (top bar) customisation.
@immutable
class SnapGalleryHeaderStyle {
  /// Creates a header style.
  const SnapGalleryHeaderStyle({
    this.backgroundColor,
    this.foregroundColor,
    this.titleStyle,
    this.height = 52,
  });

  /// Background; defaults to the theme background.
  final Color? backgroundColor;

  /// Icon and text colour; defaults to the theme text colour.
  final Color? foregroundColor;

  /// Title text style.
  final TextStyle? titleStyle;

  /// Header height.
  final double height;
}

/// Sticky bottom action customisation.
@immutable
class SnapGalleryBottomActionStyle {
  /// Creates a bottom action style.
  const SnapGalleryBottomActionStyle({
    this.backgroundColor,
    this.buttonColor,
    this.buttonTextColor,
    this.borderRadius = 14,
    this.label = 'Next',
  });

  /// Bar background; defaults to the theme surface colour.
  final Color? backgroundColor;

  /// Button fill; defaults to the theme primary colour.
  final Color? buttonColor;

  /// Button text colour; defaults to white.
  final Color? buttonTextColor;

  /// Button corner radius.
  final double borderRadius;

  /// Button label (the selection count is appended).
  final String label;
}

/// Complete visual configuration of the custom gallery.
///
/// Styling is intentionally independent of media access and selection logic.
@immutable
class SnapGalleryTheme {
  /// Creates a theme. Defaults to the premium dark theme.
  const SnapGalleryTheme({
    this.mode = SnapGalleryThemeMode.dark,
    this.colors,
    this.typography = const SnapGalleryTypography(),
    this.selectionIndicator = const SelectionIndicatorStyle(),
    this.header = const SnapGalleryHeaderStyle(),
    this.bottomAction = const SnapGalleryBottomActionStyle(),
    this.tileSpacing = 2,
    this.tileRadius = 0,
  });

  /// Premium dark theme (default).
  const SnapGalleryTheme.dark() : this();

  /// Light theme.
  const SnapGalleryTheme.light() : this(mode: SnapGalleryThemeMode.light);

  /// Follows the platform brightness.
  const SnapGalleryTheme.system() : this(mode: SnapGalleryThemeMode.system);

  /// Dark, light or system.
  final SnapGalleryThemeMode mode;

  /// Custom palette. When null the palette is derived from [mode].
  final SnapGalleryColors? colors;

  /// Typography.
  final SnapGalleryTypography typography;

  /// Selection badge style.
  final SelectionIndicatorStyle selectionIndicator;

  /// Header style.
  final SnapGalleryHeaderStyle header;

  /// Sticky bottom action style.
  final SnapGalleryBottomActionStyle bottomAction;

  /// Gap between grid tiles.
  final double tileSpacing;

  /// Corner radius of grid tiles.
  final double tileRadius;

  /// Resolves the palette for the given platform [brightness].
  SnapGalleryColors resolveColors(Brightness brightness) {
    final custom = colors;
    if (custom != null) return custom;
    switch (mode) {
      case SnapGalleryThemeMode.dark:
        return SnapGalleryColors.dark;
      case SnapGalleryThemeMode.light:
        return SnapGalleryColors.light;
      case SnapGalleryThemeMode.system:
        return brightness == Brightness.dark
            ? SnapGalleryColors.dark
            : SnapGalleryColors.light;
    }
  }

  /// Whether the resolved palette is dark.
  bool isDark(Brightness brightness) {
    switch (mode) {
      case SnapGalleryThemeMode.dark:
        return true;
      case SnapGalleryThemeMode.light:
        return false;
      case SnapGalleryThemeMode.system:
        return brightness == Brightness.dark;
    }
  }

  /// Returns a copy with the given fields replaced.
  SnapGalleryTheme copyWith({
    SnapGalleryThemeMode? mode,
    SnapGalleryColors? colors,
    SnapGalleryTypography? typography,
    SelectionIndicatorStyle? selectionIndicator,
    SnapGalleryHeaderStyle? header,
    SnapGalleryBottomActionStyle? bottomAction,
    double? tileSpacing,
    double? tileRadius,
  }) {
    return SnapGalleryTheme(
      mode: mode ?? this.mode,
      colors: colors ?? this.colors,
      typography: typography ?? this.typography,
      selectionIndicator: selectionIndicator ?? this.selectionIndicator,
      header: header ?? this.header,
      bottomAction: bottomAction ?? this.bottomAction,
      tileSpacing: tileSpacing ?? this.tileSpacing,
      tileRadius: tileRadius ?? this.tileRadius,
    );
  }
}
