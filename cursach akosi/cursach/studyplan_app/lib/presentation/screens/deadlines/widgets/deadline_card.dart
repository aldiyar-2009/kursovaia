import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/deadline_model.dart';

/// Иконка категории дедлайна.
IconData categoryIcon(String category) {
  switch (category) {
    case DeadlineCategory.course:
      return Icons.school_outlined;
    case DeadlineCategory.personal:
      return Icons.person_outline;
    case DeadlineCategory.project:
      return Icons.rocket_launch_outlined;
    case DeadlineCategory.event:
      return Icons.celebration_outlined;
    case DeadlineCategory.homework:
      return Icons.groups_outlined;
    case DeadlineCategory.study:
    default:
      return Icons.menu_book_outlined;
  }
}

class DeadlineCard extends StatelessWidget {
  final DeadlineModel deadline;
  final VoidCallback onToggleStatus;
  final VoidCallback onDelete;

  const DeadlineCard({
    super.key,
    required this.deadline,
    required this.onToggleStatus,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = deadline.isCompleted;
    final isOverdue = deadline.isOverdue;

    Color priorityColor;
    String priorityText;
    switch (deadline.priority) {
      case 3:
        priorityColor = AppColors.priorityHigh;
        priorityText = 'Высокий';
        break;
      case 1:
        priorityColor = AppColors.priorityLow;
        priorityText = 'Низкий';
        break;
      case 2:
      default:
        priorityColor = AppColors.priorityMedium;
        priorityText = 'Средний';
        break;
    }

    final subject = deadline.subject;
    final subjectColor = subject != null
        ? AppColors.parseHex(subject.colorHex)
        : AppColors.primary;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isOverdue
              ? AppColors.priorityHigh.withValues(alpha: 0.5)
              : (isCompleted ? AppColors.statusCompleted.withValues(alpha: 0.4) : AppColors.dividerLight),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Верхняя строка: Чекбокс + Заголовок + Меню
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onToggleStatus,
                  child: Container(
                    margin: const EdgeInsets.only(top: 2, right: 10),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isCompleted ? AppColors.statusCompleted : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isCompleted ? AppColors.statusCompleted : AppColors.textSecondaryLight,
                        width: 2,
                      ),
                    ),
                    child: isCompleted
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deadline.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isCompleted ? Colors.grey : AppColors.textPrimaryLight,
                          decoration: isCompleted ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (deadline.description != null && deadline.description!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          deadline.description!,
                          style: TextStyle(
                            fontSize: 13,
                            color: isCompleted ? Colors.grey : AppColors.textSecondaryLight,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                  onPressed: onDelete,
                  tooltip: 'Удалить дедлайн',
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Средняя строка: Бейджи (Предмет, Приоритет, Групповой)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                // Тег предмета
                if (subject != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: subjectColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: subjectColor.withValues(alpha: 0.3), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: subjectColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          subject.title,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: subjectColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Бейдж приоритета
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    priorityText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: priorityColor,
                    ),
                  ),
                ),

                // Бейдж категории (учёба, курсы, личное, проект, мероприятие, ДЗ группы)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(categoryIcon(deadline.category), size: 12, color: AppColors.accent),
                      const SizedBox(width: 4),
                      Text(
                        DeadlineCategory.label(deadline.category),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Список прикрепленных локальных файлов (если есть)
            if (deadline.attachments.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: deadline.attachments.map((att) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          att.fileType == 'pdf'
                              ? Icons.picture_as_pdf
                              : (att.fileType == 'image' ? Icons.image : Icons.attach_file),
                          size: 14,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          att.fileName,
                          style: const TextStyle(fontSize: 11, color: AppColors.textPrimaryLight),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
            ],

            // Нижняя строка: Срок сдачи (Due date)
            Row(
              children: [
                Icon(
                  Icons.alarm,
                  size: 14,
                  color: isOverdue ? AppColors.priorityHigh : AppColors.textSecondaryLight,
                ),
                const SizedBox(width: 4),
                Text(
                  AppDateUtils.formatDueDate(deadline.dueDate),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal,
                    color: isOverdue ? AppColors.priorityHigh : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
