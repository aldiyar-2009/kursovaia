import 'package:flutter/material.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';

/// Height of a filter chip.
const double kFilterChipHeight = 32;

/// Horizontally scrollable row of single-select filter chips.
///
/// Place it full width (outside the content padding): it adds
/// [horizontalPadding] (16 by default) before the first and after the last
/// chip itself, so chips scroll edge to edge. Selected chip is filled with
/// `primary` / `onPrimary`, the others are outlined.
class FilterChipsRow<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final double horizontalPadding;

  const FilterChipsRow({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kFilterChipHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (v, label) = items[i];
          return AppFilterChip(
            label: label,
            selected: v == value,
            onTap: () {
              if (v != value) onChanged(v);
            },
          );
        },
      ),
    );
  }
}

/// A single 32 px filter chip; used by [FilterChipsRow].
class AppFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Shows a check mark while selected: for chips that are independent
  /// toggles (several may be on) rather than one choice out of a row.
  final bool checkmark;

  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.checkmark = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const radius = BorderRadius.all(Radius.circular(AppRadius.md));
    // Translucent in both states: the theme's opaque surfaceMuted hover,
    // started before a click selects the chip, stays under the mouse and
    // would hide the onPrimary label.
    final overlay = selected
        ? p.onPrimary.withValues(alpha: 0.12)
        : p.textPrimary.withValues(alpha: 0.06);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.primary : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? p.primary : p.border),
        ),
        child: InkWell(
          borderRadius: radius,
          hoverColor: overlay,
          highlightColor: overlay,
          focusColor: overlay,
          onTap: onTap,
          child: Container(
            height: kFilterChipHeight,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            // Sized by its label: with an alignment the chip would stretch
            // to the full width inside a Wrap and look like a button.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (checkmark && selected) ...[
                  Icon(Icons.check, size: 16, color: p.onPrimary),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium!.copyWith(
                      color: selected ? p.onPrimary : p.textPrimary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
