import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/theme/app_palette.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/core/widgets/ui/status_label.dart';
import 'package:studyplan/features/calendar/data/models/academic_event.dart';

/// Academic calendar 2026/2027 as a list of rows. Embedded in the Schedule
/// tab under the «Календарь» segment (no own Scaffold).
class AcademicCalendarView extends StatelessWidget {
  /// Day used to mark the current events; defaults to now.
  final DateTime? today;

  const AcademicCalendarView({super.key, this.today});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = today ?? DateTime.now();
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: contentPadding(constraints.maxWidth, bottom: 24),
        children: [
          SectionHeader(l10n.schedule_calendarYear),
          ListGroup(
            children: [
              for (final e in kAcademicEvents2026)
                CalendarEventRow(
                  title: e.title(l10n),
                  range: formatAcademicRange(
                    e,
                    Localizations.localeOf(context).toLanguageTag(),
                    l10n.schedule_calendarFrom,
                  ),
                  description: e.description(l10n),
                  categoryLabel: academicCategoryLabel(e.category, l10n),
                  color: academicCategoryColor(e.category, context.palette),
                  isCurrent: e.contains(now),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Color academicCategoryColor(AcademicCategory c, AppPalette p) => switch (c) {
  AcademicCategory.study => p.accent,
  AcademicCategory.control => p.warning,
  AcademicCategory.session => p.danger,
  AcademicCategory.holidays => p.success,
  AcademicCategory.publicHoliday => p.textSecondary,
  AcademicCategory.practice => p.textTertiary,
};

String formatAcademicRange(
  AcademicEvent e,
  String locale,
  String Function(String) from,
) {
  final end = e.end;
  if (end == null) {
    return from(DateFormat('d MMMM y', locale).format(e.start));
  }
  return formatDateRange(e.start, end, locale);
}

/// «17–23 ноября 2026», «1 сентября – 28 декабря 2026»,
/// «1 сентября 2026 – 15 февраля 2027»; one day gives just the date.
String formatDateRange(DateTime start, DateTime end, String locale) {
  final full = DateFormat('d MMMM y', locale);
  if (start.year == end.year && start.month == end.month) {
    if (start.day == end.day) return full.format(end);
    return '${start.day}–${full.format(end)}';
  }
  if (start.year == end.year) {
    return '${DateFormat('d MMMM', locale).format(start)} – ${full.format(end)}';
  }
  return '${full.format(start)} – ${full.format(end)}';
}

/// One row of a calendar list (university events, college periods and
/// holidays): colored mark, title, dates, optional description.
class CalendarEventRow extends StatelessWidget {
  final String title;
  final String range;
  final String? description;

  /// Short label on the right (category, «предположительно»).
  final String? categoryLabel;
  final Color color;
  final bool isCurrent;

  const CalendarEventRow({
    super.key,
    required this.title,
    required this.range,
    this.description,
    this.categoryLabel,
    required this.color,
    required this.isCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: context.text.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isCurrent)
                      StatusLabel(
                        text: l10n.schedule_calendarNow,
                        tone: StatusTone.neutral,
                      ),
                    if (isCurrent && categoryLabel != null)
                      const SizedBox(width: 8),
                    if (categoryLabel != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          categoryLabel!,
                          style: context.text.labelSmall!.copyWith(
                            color: p.textTertiary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  range,
                  style: context.text.bodySmall!
                      .copyWith(color: p.textSecondary)
                      .tabular,
                ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    description!,
                    style: context.text.bodySmall!.copyWith(
                      color: p.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
