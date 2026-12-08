import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/deadline/deadline_bloc.dart';
import '../../../bloc/deadline/deadline_event.dart';
import '../../../bloc/deadline/deadline_state.dart';
import '../../../bloc/schedule/schedule_bloc.dart';
import '../../../bloc/sync/sync_bloc.dart';
import '../../../bloc/sync/sync_event.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/deadline_model.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/sync_status_badge.dart';
import 'dialogs/add_deadline_dialog.dart';
import 'widgets/deadline_card.dart';

/// Личные дедлайны: учёба, сторонние курсы, личные дела, проекты, мероприятия и ДЗ группы.
/// embedded = true — без собственного AppBar (вкладка внутри «Задания»).
class DeadlinesScreen extends StatelessWidget {
  final bool embedded;

  const DeadlinesScreen({super.key, this.embedded = false});

  void _showAddDeadline(BuildContext context) {
    final scheduleState = context.read<ScheduleBloc>().state;

    showDialog(
      context: context,
      builder: (ctx) => AddDeadlineDialog(
        subjects: scheduleState.subjects,
        onDeadlineCreated: ({
          required title,
          description,
          subjectId,
          required dueDate,
          required priority,
          required category,
          required attachments,
        }) {
          context.read<DeadlineBloc>().add(
                CreateDeadlineEvent(
                  title: title,
                  description: description,
                  subjectId: subjectId,
                  dueDate: dueDate,
                  priority: priority,
                  category: category,
                  attachments: attachments,
                ),
              );
        },
      ),
    );
  }

  Widget _priorityMenu(BuildContext context, DeadlineState state) {
    return PopupMenuButton<int>(
      icon: Icon(Icons.flag_outlined, color: state.priorityFilter != null ? AppColors.primary : null),
      tooltip: 'Фильтр по приоритету',
      onSelected: (priority) {
        context.read<DeadlineBloc>().add(SetDeadlinePriorityFilterEvent(priority == 0 ? null : priority));
      },
      itemBuilder: (ctx) => [
        const PopupMenuItem(value: 0, child: Text('Любой приоритет')),
        for (final p in const [
          (3, 'Высокий', AppColors.priorityHigh),
          (2, 'Средний', AppColors.priorityMedium),
          (1, 'Низкий', AppColors.priorityLow),
        ])
          PopupMenuItem(
            value: p.$1,
            child: Row(children: [Icon(Icons.flag, color: p.$3, size: 18), const SizedBox(width: 8), Text(p.$2)]),
          ),
      ],
    );
  }

  Widget _categoryMenu(BuildContext context, DeadlineState state) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.category_outlined, color: state.categoryFilter != null ? AppColors.primary : null),
      tooltip: 'Категория',
      onSelected: (c) => context.read<DeadlineBloc>().add(SetDeadlineCategoryFilterEvent(c == 'all' ? null : c)),
      itemBuilder: (ctx) => [
        const PopupMenuItem(value: 'all', child: Text('Все категории')),
        for (final c in DeadlineCategory.all)
          PopupMenuItem(
            value: c,
            child: Row(children: [
              Icon(categoryIcon(c), size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(DeadlineCategory.label(c)),
            ]),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<DeadlineBloc, DeadlineState>(
      listener: (context, state) {
        if (state.errorMessage != null) showSnack(context, state.errorMessage!, error: true);
        if (state.successMessage != null) {
          showSnack(context, state.successMessage!);
          // Изменения дедлайнов сразу отправляем на сервер (если есть сеть).
          context.read<SyncBloc>().add(const TriggerSyncEvent(isSilent: true));
        }
      },
      builder: (context, state) {
        return Scaffold(
          appBar: embedded
              ? null
              : AppBar(
                  title: const Text('Мои дедлайны'),
                  actions: [const SyncStatusBadge(), _priorityMenu(context, state), _categoryMenu(context, state)],
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAddDeadline(context),
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_task),
            label: const Text('Новый дедлайн'),
            heroTag: 'add_deadline',
          ),
          body: Column(
            children: [
              // Сегментная панель фильтров статуса
              Container(
                color: Theme.of(context).cardColor,
                padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                child: Row(
                  children: [
                Expanded(
                  child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        context,
                        label: 'Все',
                        count: state.totalCount,
                        isSelected: state.statusFilter == 'all',
                        onTap: () => context.read<DeadlineBloc>().add(
                              const SetDeadlineStatusFilterEvent('all'),
                            ),
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        context,
                        label: 'В процессе',
                        count: state.inProgressCount,
                        isSelected: state.statusFilter == 'in_progress',
                        onTap: () => context.read<DeadlineBloc>().add(
                              const SetDeadlineStatusFilterEvent('in_progress'),
                            ),
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        context,
                        label: 'Просрочено',
                        count: state.overdueCount,
                        isSelected: state.statusFilter == 'overdue',
                        chipColor: AppColors.priorityHigh,
                        onTap: () => context.read<DeadlineBloc>().add(
                              const SetDeadlineStatusFilterEvent('overdue'),
                            ),
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        context,
                        label: 'Сдано',
                        count: state.completedCount,
                        isSelected: state.statusFilter == 'completed',
                        chipColor: AppColors.statusCompleted,
                        onTap: () => context.read<DeadlineBloc>().add(
                              const SetDeadlineStatusFilterEvent('completed'),
                            ),
                      ),
                    ],
                  ),
                ),
                ),
                if (embedded) ...[_categoryMenu(context, state), _priorityMenu(context, state)],
                  ],
                ),
              ),
              if (state.categoryFilter != null)
                Container(
                  color: Theme.of(context).cardColor,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    avatar: Icon(categoryIcon(state.categoryFilter!), size: 16),
                    label: Text(DeadlineCategory.label(state.categoryFilter!)),
                    onDeleted: () => context.read<DeadlineBloc>().add(const SetDeadlineCategoryFilterEvent(null)),
                  ),
                ),

              const Divider(height: 1),

              // Список дедлайнов
              Expanded(
                child: state.status == DeadlineStatus.loading
                    ? const Center(child: CircularProgressIndicator())
                    : state.deadlines.isEmpty
                        ? EmptyStateView(
                            icon: Icons.checklist_rtl_rounded,
                            title: 'Дедлайнов нет',
                            description: state.statusFilter == 'all'
                                ? 'У вас нет активных задач или дедлайнов'
                                : 'Нет дедлайнов с выбранным фильтром',
                            buttonText: 'Добавить дедлайн',
                            onButtonPressed: () => _showAddDeadline(context),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            itemCount: state.deadlines.length,
                            itemBuilder: (context, index) {
                              final deadline = state.deadlines[index];
                              return DeadlineCard(
                                deadline: deadline,
                                onToggleStatus: () {
                                  final newStatus = deadline.isCompleted ? 'in_progress' : 'completed';
                                  context.read<DeadlineBloc>().add(
                                        ToggleDeadlineStatusEvent(
                                          deadlineId: deadline.id,
                                          newStatus: newStatus,
                                        ),
                                      );
                                },
                                onDelete: () {
                                  context.read<DeadlineBloc>().add(
                                        DeleteDeadlineEvent(deadline.id),
                                      );
                                },
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool isSelected,
    Color? chipColor,
    required VoidCallback onTap,
  }) {
    final activeColor = chipColor ?? AppColors.primary;

    return ChoiceChip(
      selected: isSelected,
      showCheckmark: false,
      selectedColor: activeColor,
      backgroundColor: Colors.grey.shade100,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected ? Colors.white : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isSelected ? Colors.white.withValues(alpha: 0.25) : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppColors.textPrimaryLight,
              ),
            ),
          ),
        ],
      ),
      onSelected: (_) => onTap(),
    );
  }
}
