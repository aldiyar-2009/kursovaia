import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../bloc/college/college_bloc.dart';
import '../../../bloc/college/college_event.dart';
import '../../../bloc/college/college_state.dart';
import '../../../bloc/schedule/schedule_bloc.dart';
import '../../../bloc/schedule/schedule_event.dart';
import '../../../bloc/schedule/schedule_state.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/sync_status_badge.dart';
import '../exchange/schedule_exchange_screen.dart';
import 'dialogs/add_lesson_dialog.dart';
import 'dialogs/add_subject_dialog.dart';
import 'widgets/college_lesson_card.dart';
import 'widgets/lesson_card.dart';

/// Расписание: пары группы из расписания колледжа + личные занятия студента.
class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  void _showAddLesson(BuildContext context, ScheduleState state) {
    showDialog(
      context: context,
      builder: (ctx) => AddLessonDialog(
        subjects: state.subjects,
        defaultDayOfWeek: state.selectedDay,
        onAddSubjectRequest: (subj) {
          context.read<ScheduleBloc>().add(
                CreateSubjectEvent(
                  title: subj.title,
                  teacherName: subj.teacherName,
                  colorHex: subj.colorHex,
                ),
              );
        },
        onLessonCreated: ({
          required subjectId,
          required dayOfWeek,
          required startTime,
          required endTime,
          classroom,
          required lessonType,
          required validFrom,
        }) {
          context.read<ScheduleBloc>().add(
                CreateLessonEvent(
                  subjectId: subjectId,
                  dayOfWeek: dayOfWeek,
                  startTime: startTime,
                  endTime: endTime,
                  classroom: classroom,
                  lessonType: lessonType,
                  validFrom: validFrom,
                ),
              );
        },
      ),
    );
  }

  void _showAddSubject(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AddSubjectDialog(
        onSubjectCreated: (title, teacher, hex) {
          context.read<ScheduleBloc>().add(
                CreateSubjectEvent(
                  title: title,
                  teacherName: teacher,
                  colorHex: hex,
                ),
              );
        },
      ),
    );
  }

  String _weekLabel(DateTime start) {
    final end = start.add(const Duration(days: 6));
    final f = DateFormat('d MMM', 'ru');
    return '${f.format(start)} – ${f.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return BlocConsumer<ScheduleBloc, ScheduleState>(
      listener: (context, state) {
        if (state.errorMessage != null) showSnack(context, state.errorMessage!, error: true);
        if (state.successMessage != null) showSnack(context, state.successMessage!);
      },
      builder: (context, state) {
        return BlocBuilder<CollegeBloc, CollegeState>(
          builder: (context, college) {
            final collegeLessons = college.lessonsOn(state.selectedDate);
            final personalLessons = state.lessonsForSelectedDay;
            final isEmpty = collegeLessons.isEmpty && personalLessons.isEmpty;

            return Scaffold(
              appBar: AppBar(
                title: const Text('Расписание'),
                actions: [
                  const SyncStatusBadge(),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (value) {
                      if (value == 'add_subject') {
                        _showAddSubject(context);
                      } else if (value == 'exchange') {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const ScheduleExchangeScreen()),
                        );
                      } else if (value == 'reload') {
                        context.read<CollegeBloc>().add(const LoadCollegeDataEvent());
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'reload',
                        child: Row(children: [
                          Icon(Icons.refresh, size: 20),
                          SizedBox(width: 8),
                          Text('Обновить расписание группы'),
                        ]),
                      ),
                      PopupMenuItem(
                        value: 'add_subject',
                        child: Row(children: [
                          Icon(Icons.bookmark_add_outlined, size: 20),
                          SizedBox(width: 8),
                          Text('Добавить свой предмет'),
                        ]),
                      ),
                      PopupMenuItem(
                        value: 'exchange',
                        child: Row(children: [
                          Icon(Icons.import_export, size: 20),
                          SizedBox(width: 8),
                          Text('Импорт / Экспорт JSON'),
                        ]),
                      ),
                    ],
                  ),
                  const ProfileAction(),
                ],
              ),
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _showAddLesson(context, state),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: const Text('Своя пара'),
              ),
              body: Column(
                children: [
                  if (college.fromCache)
                    OfflineBanner(onRetry: () => context.read<CollegeBloc>().add(const LoadCollegeDataEvent())),

                  // Неделя: ‹ 27 окт – 2 нояб ›
                  Container(
                    color: Theme.of(context).cardColor,
                    padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => context.read<ScheduleBloc>().add(const ChangeWeekEvent(-1)),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => context.read<ScheduleBloc>().add(const ChangeWeekEvent(0)),
                            child: Column(
                              children: [
                                Text(
                                  _weekLabel(state.weekStart),
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                ),
                                if (state.weekOffset != 0)
                                  const Text(
                                    'вернуться к текущей неделе',
                                    style: TextStyle(fontSize: 11, color: AppColors.primary),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => context.read<ScheduleBloc>().add(const ChangeWeekEvent(1)),
                        ),
                      ],
                    ),
                  ),

                  // Дни недели с датами
                  Container(
                    color: Theme.of(context).cardColor,
                    padding: const EdgeInsets.only(bottom: 10, top: 4),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: List.generate(7, (index) {
                          final day = index + 1;
                          final date = state.weekStart.add(Duration(days: index));
                          final isSelected = day == state.selectedDay;
                          final isToday = date == today;

                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              showCheckmark: false,
                              selectedColor: AppColors.primary,
                              backgroundColor:
                                  isToday ? AppColors.primaryContainer.withValues(alpha: 0.5) : Colors.transparent,
                              label: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    AppDateUtils.getDayNameShort(day),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: isSelected
                                          ? Colors.white
                                          : (isToday ? AppColors.primary : AppColors.textPrimaryLight),
                                    ),
                                  ),
                                  Text(
                                    '${date.day}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isSelected ? Colors.white70 : AppColors.textSecondaryLight,
                                    ),
                                  ),
                                ],
                              ),
                              selected: isSelected,
                              onSelected: (_) => context.read<ScheduleBloc>().add(SelectDayEvent(day)),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),

                  const Divider(height: 1),

                  // Список занятий
                  Expanded(
                    child: state.status == ScheduleStatus.loading ||
                            (college.status == CollegeStatus.loading && college.timetable.isEmpty)
                        ? const Center(child: CircularProgressIndicator())
                        : isEmpty
                            ? EmptyStateView(
                                icon: Icons.event_available,
                                title: 'Пар нет',
                                description: college.timetable.isEmpty
                                    ? 'Расписание вашей группы не найдено. Можно добавить свои занятия.'
                                    : '${AppDateUtils.getDayNameFull(state.selectedDay)}, '
                                        '${DateFormat('d MMMM', 'ru').format(state.selectedDate)} — занятий нет',
                                buttonText: 'Добавить свою пару',
                                onButtonPressed: () => _showAddLesson(context, state),
                              )
                            : RefreshIndicator(
                                onRefresh: () async =>
                                    context.read<CollegeBloc>().add(const LoadCollegeDataEvent()),
                                child: ListView(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  children: [
                                    ...collegeLessons.map((l) => CollegeLessonCard(lesson: l)),
                                    if (personalLessons.isNotEmpty && collegeLessons.isNotEmpty)
                                      const SectionHeader('Мои занятия'),
                                    ...personalLessons.map(
                                      (lesson) => LessonCard(
                                        lesson: lesson,
                                        onToggleCancel: () {
                                          context.read<ScheduleBloc>().add(
                                                ToggleCancelLessonEvent(
                                                  lessonId: lesson.id,
                                                  isCancelled: !lesson.isCancelled,
                                                ),
                                              );
                                        },
                                        onDelete: () {
                                          context.read<ScheduleBloc>().add(DeleteLessonEvent(lesson.id));
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 80),
                                  ],
                                ),
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
