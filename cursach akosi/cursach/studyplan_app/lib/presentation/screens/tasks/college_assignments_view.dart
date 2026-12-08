import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/college/college_bloc.dart';
import '../../../bloc/college/college_event.dart';
import '../../../bloc/college/college_state.dart';
import '../../../bloc/deadline/deadline_bloc.dart';
import '../../../bloc/deadline/deadline_event.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/college_models.dart';
import '../../../data/models/deadline_model.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';

/// Задания из SmartNation: текущие (нужно сдать) и прошлые (с результатом).
class CollegeAssignmentsView extends StatefulWidget {
  const CollegeAssignmentsView({super.key});

  @override
  State<CollegeAssignmentsView> createState() => _CollegeAssignmentsViewState();
}

class _CollegeAssignmentsViewState extends State<CollegeAssignmentsView> {
  bool _showCurrent = true;

  void _addToDeadlines(SnAssignment a) {
    context.read<DeadlineBloc>().add(CreateDeadlineEvent(
          title: a.title,
          description: [a.subject, if (a.url != null) a.url!].join('\n'),
          dueDate: a.expiresAt ?? DateTime.now().add(const Duration(days: 1)),
          priority: 3,
          category: DeadlineCategory.study,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CollegeBloc, CollegeState>(
      builder: (context, state) {
        final snapshot = state.snapshot;
        if (snapshot == null) {
          if (state.status == CollegeStatus.error) {
            return EmptyStateView(
              icon: Icons.cloud_off,
              title: 'Не удалось загрузить задания',
              description: state.errorMessage ?? 'Попробуйте ещё раз',
              buttonText: 'Повторить',
              onButtonPressed: () => context.read<CollegeBloc>().add(const LoadCollegeDataEvent()),
            );
          }
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Загружаем задания из SmartNation…', style: TextStyle(color: AppColors.textSecondaryLight)),
              ],
            ),
          );
        }

        final list = _showCurrent ? snapshot.currentAssignments : snapshot.pastAssignments;
        return Column(
          children: [
            if (state.fromCache)
              OfflineBanner(onRetry: () => context.read<CollegeBloc>().add(const LoadCollegeDataEvent())),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text('Текущие (${snapshot.currentAssignments.length})')),
                  ButtonSegment(value: false, label: Text('Прошлые (${snapshot.pastAssignments.length})')),
                ],
                selected: {_showCurrent},
                onSelectionChanged: (v) => setState(() => _showCurrent = v.first),
              ),
            ),
            if (state.refreshing) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => context.read<CollegeBloc>().add(const RefreshCollegeDataEvent()),
                child: list.isEmpty
                    ? ListView(children: [
                        const SizedBox(height: 60),
                        EmptyStateView(
                          icon: _showCurrent ? Icons.task_alt : Icons.history,
                          title: _showCurrent ? 'Всё сдано!' : 'Прошлых заданий нет',
                          description: _showCurrent
                              ? 'Открытых заданий в SmartNation сейчас нет'
                              : 'Здесь появятся закрытые и проверенные задания',
                        ),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: list.length,
                        itemBuilder: (context, i) => _AssignmentCard(
                          assignment: list[i],
                          onAddToDeadlines: _showCurrent ? () => _addToDeadlines(list[i]) : null,
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final SnAssignment assignment;
  final VoidCallback? onAddToDeadlines;

  const _AssignmentCard({required this.assignment, this.onAddToDeadlines});

  Color get _statusColor {
    switch (assignment.status) {
      case 'Проверено':
        return AppColors.statusCompleted;
      case 'На проверке':
        return AppColors.statusInProgress;
      default:
        return assignment.expiresAt != null && assignment.expiresAt!.isBefore(DateTime.now())
            ? AppColors.priorityHigh
            : AppColors.priorityMedium;
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = assignment;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.dividerLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(a.subject, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondaryLight)),
                    ],
                  ),
                ),
                if (a.result != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.statusCompleted.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${a.result}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.statusCompleted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (a.status != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      a.status!,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor),
                    ),
                  ),
                if (a.expiresAt != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.event, size: 14, color: AppColors.textSecondaryLight),
                      const SizedBox(width: 4),
                      Text(
                        a.isCurrent ? AppDateUtils.formatDueDate(a.expiresAt!) : 'до ${AppDateUtils.formatDateTime(a.expiresAt!)}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                      ),
                    ],
                  ),
              ],
            ),
            if (a.url != null || onAddToDeadlines != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  if (a.url != null)
                    TextButton.icon(
                      onPressed: () => openLink(context, a.url),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Открыть в SmartNation'),
                    ),
                  const Spacer(),
                  if (onAddToDeadlines != null)
                    TextButton.icon(
                      onPressed: onAddToDeadlines,
                      icon: const Icon(Icons.add_task, size: 16),
                      label: const Text('В дедлайны'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
