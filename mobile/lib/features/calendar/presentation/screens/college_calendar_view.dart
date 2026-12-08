import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/features/calendar/data/college_calendar.dart';
import 'package:studyplan/features/calendar/data/models/academic_event.dart';
import 'package:studyplan/features/calendar/presentation/screens/academic_calendar_screen.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

/// «Производственная практика до 7 декабря».
String collegeGapTitle(AppLocalizations l10n, String locale, CollegeGap gap) =>
    l10n.college_calUntil(
      gap.period.kind.title(l10n),
      DateFormat.MMMMd(locale).format(gap.period.end),
    );

/// «По графику учебного процесса: 10 ноября – 7 декабря 2026.» plus the
/// note about a timetable that is not published.
String collegeGapMessage(
  AppLocalizations l10n,
  String locale,
  CollegeGap gap,
) => [
  l10n.college_calByGraph(
    formatDateRange(gap.period.start, gap.period.end, locale),
  ),
  if (gap.unpublished) l10n.college_calUnpublished,
].join(' ');

/// The college's «График учебного процесса 2026-2027»: periods of the
/// section the group studies by and the public holidays. Embedded in the
/// Schedule tab under «Календарь», like the university calendar.
class CollegeCalendarView extends StatelessWidget {
  /// Day used to mark the current periods; defaults to now.
  final DateTime? today;

  /// College group («ПО2501»); null when unknown (guest without a timetable).
  final String? group;

  /// Section chosen by hand; used only when [group] does not tell it.
  final CollegeTrack? chosenTrack;
  final ValueChanged<CollegeTrack>? onTrackChosen;

  const CollegeCalendarView({
    super.key,
    this.today,
    this.group,
    this.chosenTrack,
    this.onTrackChosen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = today ?? DateTime.now();
    final ownTrack = collegeTrackOf(group);
    final track = ownTrack ?? chosenTrack;
    final groupName = group?.trim() ?? '';

    return LayoutBuilder(
      builder: (context, constraints) {
        return ListView(
          padding: contentPadding(constraints.maxWidth, bottom: 24),
          children: [
            SectionHeader(l10n.college_calTitle),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                ownTrack != null
                    ? l10n.college_calGroupTrack(
                        groupName,
                        collegeTrackTitle(ownTrack, l10n),
                      )
                    : groupName.isEmpty
                    ? l10n.college_calChoose
                    : l10n.college_calChooseUnknown(groupName),
                key: const ValueKey('college-cal-track'),
                style: context.text.bodySmall!.copyWith(color: p.textSecondary),
              ),
            ),
            // The section is never guessed: an unknown group picks it.
            if (ownTrack == null)
              ListGroup(
                key: const ValueKey('college-cal-chooser'),
                children: [
                  for (final t in CollegeTrack.values)
                    ListRow(
                      title: collegeTrackTitle(t, l10n),
                      trailing: t == chosenTrack
                          ? Icon(Icons.check, size: 20, color: p.accent)
                          : null,
                      onTap: () => onTrackChosen?.call(t),
                    ),
                ],
              ),
            if (track != null) ...[
              if (ownTrack == null) const SizedBox(height: 16),
              ListGroup(
                key: const ValueKey('college-cal-periods'),
                children: [
                  for (final period in kCollegeCalendar2026[track]!)
                    CalendarEventRow(
                      title: period.kind.title(l10n),
                      range: formatDateRange(period.start, period.end, locale),
                      color: academicCategoryColor(period.kind.category, p),
                      isCurrent: period.contains(now),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  l10n.college_calNote,
                  style: context.text.bodySmall!.copyWith(
                    color: p.textTertiary,
                  ),
                ),
              ),
            ],
            SectionHeader(l10n.college_calHolidays),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                l10n.college_calHolidaysNote,
                style: context.text.bodySmall!.copyWith(color: p.textSecondary),
              ),
            ),
            ListGroup(
              key: const ValueKey('college-cal-holidays'),
              children: [
                for (final h in kCollegeHolidays2026)
                  CalendarEventRow(
                    title: h.title(l10n),
                    range: formatDateRange(h.start, h.end, locale),
                    categoryLabel: h.tentative
                        ? l10n.college_calTentative
                        : null,
                    color: academicCategoryColor(
                      AcademicCategory.publicHoliday,
                      p,
                    ),
                    isCurrent: h.contains(now),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
