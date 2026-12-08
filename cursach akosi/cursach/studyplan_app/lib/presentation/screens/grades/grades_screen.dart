import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../bloc/college/college_bloc.dart';
import '../../../bloc/college/college_event.dart';
import '../../../bloc/college/college_state.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/college_models.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';

/// Цвет оценки по 100-балльной шкале колледжа.
Color gradeColor(double? v) {
  if (v == null) return AppColors.textSecondaryLight;
  if (v >= 90) return AppColors.statusCompleted;
  if (v >= 70) return AppColors.primaryLight;
  if (v >= 50) return AppColors.priorityMedium;
  return AppColors.priorityHigh;
}

String _fmt(double? v) => v == null ? '—' : (v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1));

/// Оценки и статистика из журналов SmartNation.
class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CollegeBloc, CollegeState>(
      builder: (context, state) {
        final snapshot = state.snapshot;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Оценки'),
            actions: [
              IconButton(
                tooltip: 'Обновить из SmartNation',
                icon: state.refreshing
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
                onPressed: state.refreshing
                    ? null
                    : () => context.read<CollegeBloc>().add(const RefreshCollegeDataEvent()),
              ),
              const ProfileAction(),
            ],
          ),
          body: snapshot == null
              ? (state.status == CollegeStatus.error
                  ? EmptyStateView(
                      icon: Icons.cloud_off,
                      title: 'Не удалось загрузить оценки',
                      description: state.errorMessage ?? 'Попробуйте ещё раз',
                      buttonText: 'Повторить',
                      onButtonPressed: () => context.read<CollegeBloc>().add(const LoadCollegeDataEvent()),
                    )
                  : const Center(child: CircularProgressIndicator()))
              : Column(
                  children: [
                    if (state.fromCache)
                      OfflineBanner(onRetry: () => context.read<CollegeBloc>().add(const LoadCollegeDataEvent())),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async => context.read<CollegeBloc>().add(const RefreshCollegeDataEvent()),
                        child: ListView(
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            _StatsCard(snapshot: snapshot),
                            if (snapshot.stats.subjectsAtRisk.isNotEmpty) _RiskCard(subjects: snapshot.stats.subjectsAtRisk),
                            SectionHeader('Предметы (${snapshot.subjects.length})'),
                            ...(snapshot.subjects.toList()
                                  ..sort((a, b) => (b.grades.length).compareTo(a.grades.length)))
                                .map((s) => _SubjectCard(subject: s)),
                            if (snapshot.syncedAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  'Обновлено ${DateFormat('dd.MM.yyyy HH:mm').format(snapshot.syncedAt!.toLocal())}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondaryLight),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StatsCard extends StatelessWidget {
  final SnSnapshot snapshot;
  const _StatsCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final stats = snapshot.stats;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryLight]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [if (snapshot.group != null) snapshot.group!, if (snapshot.course != null) '${snapshot.course} курс']
                .join(' · '),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmt(stats.gpa),
                style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold, height: 1),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 6),
                child: Text('средний балл из 100', style: TextStyle(color: Colors.white70, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat(value: '${stats.gradesCount}', label: 'оценок'),
              _Stat(value: '${stats.excellentCount}', label: 'отлично (90+)'),
              _Stat(value: '${stats.retakesCount}', label: 'отработок'),
              _Stat(value: '${stats.absences}', label: 'пропусков'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }
}

class _RiskCard extends StatelessWidget {
  final List<String> subjects;
  const _RiskCard({required this.subjects});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      color: AppColors.accentContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Требуют внимания (средний ниже 70): ${subjects.join(', ')}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  final SnSubject subject;
  const _SubjectCard({required this.subject});

  @override
  Widget build(BuildContext context) {
    final avgColor = gradeColor(subject.average);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.dividerLight),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: Text(subject.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                if (subject.teacher != null) subject.teacher!,
                if (subject.kind != null) subject.kind!,
                if (subject.absences > 0) 'пропусков: ${subject.absences}',
              ].join(' · '),
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
            ),
          ),
          trailing: Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: avgColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Text(
              _fmt(subject.average),
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: avgColor),
            ),
          ),
          children: [
            if (subject.grades.isEmpty)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Оценок пока нет', style: TextStyle(color: AppColors.textSecondaryLight, fontSize: 13)),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: subject.grades.map((g) => _GradeChip(grade: g)).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GradeChip extends StatelessWidget {
  final SnGrade grade;
  const _GradeChip({required this.grade});

  @override
  Widget build(BuildContext context) {
    final color = grade.absent ? AppColors.priorityHigh : gradeColor(grade.value);
    final date = grade.date != null ? DateTime.tryParse(grade.date!) : null;
    return Tooltip(
      message: grade.theme ?? '',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            Text(grade.label, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            if (date != null)
              Text(DateFormat('dd.MM').format(date), style: const TextStyle(fontSize: 10, color: AppColors.textSecondaryLight)),
          ],
        ),
      ),
    );
  }
}
