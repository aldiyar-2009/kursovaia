import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/lesson_dao.dart';
import 'package:studyplan/core/database/subject_dao.dart';
import 'package:studyplan/core/database/task_dao.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/utils/date_util.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/status_label.dart';
import 'package:studyplan/core/utils/due_format.dart';
import 'package:studyplan/features/calendar/data/college_calendar.dart';
import 'package:studyplan/features/calendar/presentation/screens/college_calendar_view.dart'
    show collegeGapTitle;
import 'package:studyplan/features/schedule/domain/schedule_rules.dart'
    show timetableCovers;
import 'package:studyplan/features/college/data/college_models.dart';
import 'package:studyplan/features/college/data/college_repository.dart';
import 'package:studyplan/features/college/domain/college_analytics.dart';
import 'package:studyplan/features/college/presentation/college_assignments_view.dart'
    show assignmentSubtitle;
import 'package:studyplan/features/college/presentation/college_grades_screen.dart'
    show CollegeMark, collegeTone;
import 'package:studyplan/features/grades/presentation/grades_presentation.dart'
    show formatScore;
import 'package:studyplan/features/announcements/data/announcements_repository.dart';
import 'package:studyplan/features/announcements/presentation/announcements_screen.dart';
import 'package:studyplan/features/events/data/events_repository.dart';
import 'package:studyplan/features/events/presentation/events_screen.dart';
import 'package:studyplan/features/home/domain/home_agenda.dart';
import 'package:studyplan/features/home/presentation/widgets/home_rows.dart';
import 'package:studyplan/features/home/presentation/widgets/now_block.dart';
import 'package:studyplan/features/main_shell/presentation/screens/main_shell_screen.dart';

/// «Главная»: what is happening today, what is due this week and which
/// grades changed last — read reactively from drift, nothing invented.
class HomeScreen extends StatefulWidget {
  final AppDatabase db;
  final String userId;

  /// Switches the shell to another tab («Все задания», «Все оценки», steps).
  final void Function(AppTab) onOpenTab;

  /// Opens the group screen from the first-steps checklist.
  final VoidCallback? onOpenGroup;

  /// Current group; group tasks are shown and the group step is hidden
  /// when set.
  final String? groupId;

  /// Source of "now"; injectable for tests.
  final DateTime Function() clock;

  /// Whether the grades step offers the LMS import; on web it offers manual
  /// entry instead. Defaults to `!kIsWeb`; injectable for tests.
  final bool? lmsImportAvailable;

  /// Loads announcements published from the admin panel; the section is
  /// hidden without it (tests) or when there are none.
  final ApiClient? apiClient;

  /// College edition: no LMS step (grades come from SmartNation).
  final bool isCollege;

  /// College account: the Home block reads the cached SmartNation snapshot
  /// from it (no request of its own).
  final CollegeRepository? collegeRepository;

  /// College: section of the schedule of the academic year. Outside a study
  /// period Home says which period it is (practice, session, holidays).
  final CollegeTrack? collegeTrack;

  const HomeScreen({
    super.key,
    required this.db,
    required this.userId,
    required this.onOpenTab,
    this.onOpenGroup,
    this.groupId,
    this.clock = DateTime.now,
    this.lmsImportAvailable,
    this.apiClient,
    this.isCollege = false,
    this.collegeRepository,
    this.collegeTrack,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<StreamSubscription<Object?>> _subs = [];
  Timer? _ticker;

  List<Subject>? _subjects;
  List<Lesson>? _lessons;
  List<Task>? _tasks;
  List<LmsEvent>? _events;
  List<LmsCourse>? _courses;
  List<Announcement> _announcements = const [];
  List<CampusEvent> _campusEvents = const [];
  SnSnapshot? _college;

  bool get _ready =>
      _subjects != null &&
      _lessons != null &&
      _tasks != null &&
      _events != null &&
      _courses != null;

  AnnouncementsRepository? get _announcementsRepo => widget.apiClient == null
      ? null
      : AnnouncementsRepository(widget.apiClient!);

  Future<void> _loadAnnouncements() async {
    final repo = _announcementsRepo;
    if (repo == null) return;
    final result = await repo.load();
    if (mounted) setState(() => _announcements = result.items);
  }

  Future<void> _loadEvents() async {
    final api = widget.apiClient;
    if (api == null) return;
    final result = await EventsRepository(api).load(limit: 3);
    if (mounted) setState(() => _campusEvents = result.events.take(3).toList());
  }

  /// Grades and assignments already cached by the Grades / Tasks tabs.
  Future<void> _loadCollege() async {
    final repo = widget.collegeRepository;
    if (repo == null) return;
    final snapshot = await repo.cachedSnapshot();
    if (mounted) setState(() => _college = snapshot);
  }

  void _openEvents() {
    final api = widget.apiClient;
    if (api == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EventsScreen(
          db: widget.db,
          repository: EventsRepository(api),
          userId: widget.userId,
          isCollege: widget.isCollege,
        ),
      ),
    );
  }

  void _openAnnouncements() {
    final repo = _announcementsRepo;
    if (repo == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnnouncementsScreen(repository: repo),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
    _loadAnnouncements();
    _loadEvents();
    _loadCollege();
    CollegeRepository.snapshotChanges.addListener(_loadCollege);
    // Keeps «Сейчас / Далее» and the countdown current.
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.groupId != widget.groupId ||
        oldWidget.db != widget.db) {
      _cancel();
      _subjects = null;
      _lessons = null;
      _tasks = null;
      _events = null;
      _courses = null;
      _subscribe();
    }
  }

  void _subscribe() {
    final db = widget.db;
    final userId = widget.userId;
    final now = widget.clock();
    final dayStart = DateTime(now.year, now.month, now.day);

    void listen<T>(Stream<T> stream, void Function(T) assign) {
      _subs.add(
        stream.listen((value) {
          if (mounted) setState(() => assign(value));
        }),
      );
    }

    listen(SubjectDao(db).watchAllSubjects(userId), (v) => _subjects = v);
    listen(LessonDao(db).watchAllLessons(userId), (v) => _lessons = v);
    listen(
      TaskDao(db).watchTasks(userId: userId, groupId: widget.groupId),
      (v) => _tasks = v,
    );
    // Rows before today are filtered out in memory, so a lower bound fixed at
    // subscription time stays correct after midnight.
    listen(
      db.lmsDao.watchEvents(userId, fromMs: dayStart.millisecondsSinceEpoch),
      (v) => _events = v,
    );
    listen(db.lmsDao.watchCourses(userId), (v) => _courses = v);
  }

  void _cancel() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  @override
  void dispose() {
    CollegeRepository.snapshotChanges.removeListener(_loadCollege);
    _ticker?.cancel();
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    return Scaffold(
      appBar: ContentAppBar(title: _DateTitle(now: now)),
      body: _ready
          ? LayoutBuilder(
              builder: (context, constraints) =>
                  _content(context, now, constraints.maxWidth),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _content(BuildContext context, DateTime now, double width) {
    final l10n = context.l10n;

    final today = lessonsForDay(
      now: now,
      lessons: _lessons!,
      subjects: _subjects!,
      lmsEvents: _events!,
    );
    final upcoming = upcomingToday(now, today);
    final deadlines = upcomingDeadlines(
      now: now,
      tasks: _tasks!,
      lmsEvents: _events!,
    );
    final grades = recentGrades(_courses!);
    final steps = remainingFirstSteps(
      hasLessons: _lessons!.isNotEmpty,
      // College grades come from SmartNation, there is nothing to import.
      hasCourses: widget.isCollege || _courses!.isNotEmpty,
      hasGroup: widget.groupId != null && widget.groupId!.isNotEmpty,
    ).where((s) => s != FirstStep.group || widget.onOpenGroup != null).toList();

    // Reference data bundled with the app: no request.
    final collegeGap = collegeGapOn(
      widget.collegeTrack,
      now,
      covered: timetableCovers(now, _lessons!),
    );
    final locale = Localizations.localeOf(context).toLanguageTag();

    final college = _college;
    final collegeGrades = college == null
        ? const <(SnSubject, SnGrade)>[]
        : latestGrades(college.subjects);
    final collegeTasks = college == null
        ? const <SnAssignment>[]
        : college.currentAssignments
              .where((a) => !a.isDone)
              .take(3)
              .toList();
    final hasCollegeGrades =
        college != null &&
        (college.stats.gpa != null || collegeGrades.isNotEmpty);

    final hasSections =
        collegeGap != null ||
        hasCollegeGrades ||
        collegeTasks.isNotEmpty ||
        upcoming.isNotEmpty ||
        deadlines.isNotEmpty ||
        grades.isNotEmpty ||
        _campusEvents.isNotEmpty ||
        _announcements.isNotEmpty;

    if (!hasSections && steps.isEmpty) {
      return EmptyState(
        title: l10n.home_quietTitle,
        message: l10n.home_quietMessage,
        actionLabel: l10n.home_openSchedule,
        onAction: () => widget.onOpenTab(AppTab.schedule),
      );
    }

    final children = <Widget>[
      if (upcoming.isNotEmpty) ...[
        const SizedBox(height: 8),
        NowBlock(lesson: upcoming.first, now: now),
        if (upcoming.length > 1) ...[
          HomeSectionHeader(l10n.home_laterToday),
          ListGroup(
            dividerIndent: 16 + LessonRow.timeColumnWidth,
            children: [
              for (final lesson in upcoming.skip(1)) LessonRow(lesson: lesson),
            ],
          ),
        ],
      ],
      if (collegeGap != null) ...[
        const SizedBox(height: 8),
        ListGroup(
          key: const ValueKey('home_college_period'),
          children: [
            ListRow(
              title: collegeGapTitle(l10n, locale, collegeGap),
              subtitle: collegeGap.unpublished
                  ? '${l10n.college_calHomeHint}. ${l10n.college_calUnpublished}'
                  : l10n.college_calHomeHint,
              trailing: const ListRowChevron(),
              onTap: () => widget.onOpenTab(AppTab.schedule),
            ),
          ],
        ),
      ],
      // News from the admin panel go first: they are rare and time-bound.
      if (_announcements.isNotEmpty) ...[
        HomeSectionHeader(
          l10n.announcements_title,
          trailing: SectionLink(
            label: l10n.announcements_all,
            onTap: _openAnnouncements,
          ),
        ),
        ListGroup(
          children: [
            for (final a in _announcements.take(2))
              AnnouncementRow(
                announcement: a,
                maxLines: 2,
                onTap: _openAnnouncements,
              ),
          ],
        ),
      ],
      if (deadlines.isNotEmpty) ...[
        HomeSectionHeader(
          l10n.home_deadlines,
          trailing: SectionLink(
            label: l10n.home_allTasks,
            onTap: () => widget.onOpenTab(AppTab.tasks),
          ),
        ),
        ListGroup(
          children: [
            for (final d in deadlines)
              DeadlineRow(
                deadline: d,
                now: now,
                onTap: () => widget.onOpenTab(AppTab.tasks),
              ),
          ],
        ),
      ],
      if (collegeTasks.isNotEmpty) ...[
        HomeSectionHeader(
          l10n.home_collegeAssignments,
          trailing: SectionLink(
            label: l10n.home_allTasks,
            onTap: () => widget.onOpenTab(AppTab.tasks),
          ),
        ),
        ListGroup(
          key: const ValueKey('home_college_assignments'),
          children: [
            for (final a in collegeTasks)
              ListRow(
                title: a.title,
                subtitle: assignmentSubtitle(
                  subject: a.subject,
                  due: a.expiresAt == null
                      ? null
                      : formatDue(context, a.expiresAt!, now: now),
                ),
                trailing: const ListRowChevron(),
                onTap: () => widget.onOpenTab(AppTab.tasks),
              ),
          ],
        ),
      ],
      if (hasCollegeGrades) ...[
        HomeSectionHeader(
          l10n.home_collegeGrades,
          trailing: SectionLink(
            label: l10n.home_allGrades,
            onTap: () => widget.onOpenTab(AppTab.grades),
          ),
        ),
        ListGroup(
          key: const ValueKey('home_college_grades'),
          children: [
            if (college.stats.gpa != null)
              ListRow(
                title: l10n.college_average,
                subtitle: [
                  l10n.college_gradesCount(college.stats.gradesCount),
                  l10n.college_absencesCount(college.stats.absences),
                ].join(' · '),
                trailing: StatusLabel(
                  text: formatScore(college.stats.gpa!),
                  tone: collegeTone(college.stats.gpa!),
                ),
                onTap: () => widget.onOpenTab(AppTab.grades),
              ),
            for (final (subject, grade) in collegeGrades)
              ListRow(
                title: subject.name,
                subtitle: [
                  if (grade.day != null)
                    DateFormat.MMMMd(
                      Localizations.localeOf(context).toLanguageTag(),
                    ).format(grade.day!),
                  if (grade.theme != null && grade.theme!.isNotEmpty)
                    grade.theme!,
                ].join(' · '),
                trailing: CollegeMark(grade: grade),
                onTap: () => widget.onOpenTab(AppTab.grades),
              ),
          ],
        ),
      ],
      if (_campusEvents.isNotEmpty) ...[
        HomeSectionHeader(
          l10n.events_homeSection,
          trailing: SectionLink(label: l10n.events_all, onTap: _openEvents),
        ),
        EventList(db: widget.db, userId: widget.userId, events: _campusEvents),
      ],
      if (grades.isNotEmpty) ...[
        HomeSectionHeader(
          l10n.home_grades,
          trailing: SectionLink(
            label: l10n.home_allGrades,
            onTap: () => widget.onOpenTab(AppTab.grades),
          ),
        ),
        ListGroup(
          children: [
            for (final g in grades)
              GradeRow(grade: g, onTap: () => widget.onOpenTab(AppTab.grades)),
          ],
        ),
      ],
      if (steps.isNotEmpty)
        FirstSteps(
          steps: steps,
          compactTop: !hasSections,
          lmsImportAvailable: widget.lmsImportAvailable ?? !kIsWeb,
          onStep: (step) {
            switch (step) {
              case FirstStep.schedule:
                widget.onOpenTab(AppTab.schedule);
              case FirstStep.lms:
                widget.onOpenTab(AppTab.grades);
              case FirstStep.group:
                widget.onOpenGroup?.call();
            }
          },
        ),
      const SizedBox(height: 32),
    ];

    return ListView(padding: contentPadding(width), children: children);
  }
}

/// Today's weekday and date in the current locale, with week parity below.
class _DateTitle extends StatelessWidget {
  final DateTime now;

  const _DateTitle({required this.now});

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final raw = DateFormat('EEEE, d MMMM', locale).format(now);
    final title = raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
    final even = DateUtil.isEvenWeek(now);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium,
        ),
        const SizedBox(height: 2),
        Text(
          even ? context.l10n.home_weekEven : context.l10n.home_weekOdd,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelMedium,
        ),
      ],
    );
  }
}
