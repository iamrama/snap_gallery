import 'package:flutter/material.dart';

import '../config/snap_gallery_theme.dart';
import 'gallery_style.dart';

/// Numbered selection badge shown on grid tiles.
class SelectionBadge extends StatelessWidget {
  /// Creates a badge. [index] is the zero-based selection order, or -1 when
  /// the item is not selected.
  const SelectionBadge({super.key, required this.index, required this.style});

  /// Zero-based selection order; negative when not selected.
  final int index;

  /// Resolved style.
  final GalleryStyle style;

  @override
  Widget build(BuildContext context) {
    final s = style.theme.selectionIndicator;
    final selected = index >= 0;
    final fill = s.selectedColor ?? style.colors.primary;
    final radius = s.shape == SelectionIndicatorShape.circle
        ? BorderRadius.circular(s.size)
        : BorderRadius.circular(s.size * 0.28);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: s.size,
      height: s.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? fill : Colors.black.withValues(alpha: 0.25),
        borderRadius: radius,
        border: Border.all(
          color: selected
              ? Colors.white
              : (s.unselectedBorderColor ?? Colors.white),
          width: s.borderWidth,
        ),
      ),
      child: selected
          ? (s.showNumber
              ? Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: s.size * 0.52,
                    fontWeight: FontWeight.w700,
                    fontFamily: style.theme.typography.fontFamily,
                  ),
                )
              : Icon(Icons.check, size: s.size * 0.65, color: Colors.white))
          : null,
    );
  }
}
