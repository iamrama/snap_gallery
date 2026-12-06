import 'package:flutter/material.dart';

import '../config/snap_gallery_theme.dart';

/// Resolved, concrete styling derived from a [SnapGalleryTheme] and the
/// platform brightness. Purely presentational.
class GalleryStyle {
  /// Resolves [theme] for [brightness].
  GalleryStyle(this.theme, Brightness brightness)
      : colors = theme.resolveColors(brightness),
        isDark = theme.isDark(brightness);

  /// Source theme.
  final SnapGalleryTheme theme;

  /// Resolved palette.
  final SnapGalleryColors colors;

  /// Whether the palette is dark.
  final bool isDark;

  String? get _family => theme.typography.fontFamily;

  /// Header foreground colour.
  Color get headerForeground => theme.header.foregroundColor ?? colors.text;

  /// Header background colour.
  Color get headerBackground =>
      theme.header.backgroundColor ?? colors.background;

  /// Title text style.
  TextStyle get title =>
      theme.header.titleStyle ??
      theme.typography.title ??
      TextStyle(
        color: headerForeground,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        fontFamily: _family,
      );

  /// Body text style.
  TextStyle get body =>
      theme.typography.body ??
      TextStyle(
        color: colors.text,
        fontSize: 15,
        fontFamily: _family,
      );

  /// Caption text style.
  TextStyle get caption =>
      theme.typography.caption ??
      TextStyle(
        color: colors.secondary,
        fontSize: 12,
        fontFamily: _family,
      );

  /// Sticky bar background.
  Color get barBackground =>
      theme.bottomAction.backgroundColor ?? colors.surface;

  /// Action button fill.
  Color get buttonColor => theme.bottomAction.buttonColor ?? colors.primary;

  /// Action button text colour.
  Color get buttonTextColor =>
      theme.bottomAction.buttonTextColor ?? Colors.white;
}
