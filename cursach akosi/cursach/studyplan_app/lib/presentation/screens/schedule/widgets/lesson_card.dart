import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../data/models/lesson_model.dart';

class LessonCard extends StatelessWidget {
  final LessonModel lesson;
  final VoidCallback onToggleCancel;
  final VoidCallback onDelete;

  const LessonCard({
    super.key,
    required this.lesson,
    required this.onToggleCancel,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final subject = lesson.subject;
    final subjectColor = subject != null
        ? AppColors.parseHex(subject.colorHex)
        : AppColors.primary;

    final isCancelled = lesson.isCancelled;

    Color badgeBgColor;
    Color badgeTextColor;
    switch (lesson.lessonType) {
      case 'practice':
        badgeBgColor = Colors.orange.shade50;
        badgeTextColor = Colors.orange.shade800;
        break;
      case 'lab':
        badgeBgColor = Colors.purple.shade50;
        badgeTextColor = Colors.purple.shade800;
        break;
      case 'lecture':
      default:
        badgeBgColor = Colors.blue.shade50;
        badgeTextColor = Colors.blue.shade800;
        break;
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isCancelled ? AppColors.priorityHigh.withValues(alpha: 0.5) : AppColors.dividerLight,
          width: 1,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Цветовая полоса предмета
            Container(
              width: 6,
              decoration: BoxDecoration(
                color: isCancelled ? Colors.grey : subjectColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Верхняя строка: Время + Тип пары + Меню действий
                    Row(
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 16,
                          color: isCancelled ? Colors.grey : AppColors.textSecondaryLight,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${lesson.startTime} — ${lesson.endTime}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isCancelled ? Colors.grey : AppColors.textPrimaryLight,
                            decoration: isCancelled ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeBgColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            lesson.lessonTypeRussian,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: badgeTextColor,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (isCancelled)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.priorityHigh.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'ОТМЕНЕНА',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.priorityHigh,
                              ),
                            ),
                          ),
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert, size: 20, color: Colors.grey),
                          onSelected: (value) {
                            if (value == 'cancel') {
                              onToggleCancel();
                            } else if (value == 'delete') {
                              onDelete();
                            }
                          },
                          itemBuilder: (ctx) => [
                            PopupMenuItem(
                              value: 'cancel',
                              child: Row(
                                children: [
                                  Icon(
                                    isCancelled ? Icons.restore : Icons.cancel_outlined,
                                    size: 18,
                                    color: isCancelled ? Colors.green : Colors.orange,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(isCancelled ? 'Возобновить пару' : 'Отменить пару'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  SizedBox(width: 8),
                                  Text('Удалить из расписания', style: TextStyle(color: Colors.red)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Название предмета
                    Text(
                      subject?.title ?? 'Без предмета',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: isCancelled ? Colors.grey : AppColors.textPrimaryLight,
                        decoration: isCancelled ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Преподаватель и аудитория
                    Row(
                      children: [
                        if (lesson.classroom != null && lesson.classroom!.isNotEmpty) ...[
                          const Icon(Icons.room_outlined, size: 14, color: AppColors.textSecondaryLight),
                          const SizedBox(width: 4),
                          Text(
                            lesson.classroom!,
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 12),
                        ],
                        if (subject?.teacherName != null && subject!.teacherName!.isNotEmpty) ...[
                          const Icon(Icons.person_outline, size: 14, color: AppColors.textSecondaryLight),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              subject.teacherName!,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: AppColors.textSecondaryLight),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
