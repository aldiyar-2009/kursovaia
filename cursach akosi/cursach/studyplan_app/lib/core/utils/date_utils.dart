import 'package:intl/intl.dart';

class AppDateUtils {
  static const List<String> daysOfWeekFull = [
    'Понедельник',
    'Вторник',
    'Среда',
    'Четверг',
    'Пятница',
    'Суббота',
    'Воскресенье',
  ];

  static const List<String> daysOfWeekShort = [
    'Пн',
    'Вт',
    'Ср',
    'Чт',
    'Пт',
    'Сб',
    'Вс',
  ];

  static String getDayNameFull(int dayOfWeek) {
    if (dayOfWeek >= 1 && dayOfWeek <= 7) {
      return daysOfWeekFull[dayOfWeek - 1];
    }
    return '';
  }

  static String getDayNameShort(int dayOfWeek) {
    if (dayOfWeek >= 1 && dayOfWeek <= 7) {
      return daysOfWeekShort[dayOfWeek - 1];
    }
    return '';
  }

  static String formatDateTime(DateTime dateTime) {
    return DateFormat('dd.MM.yyyy HH:mm').format(dateTime.toLocal());
  }

  static String formatDate(DateTime dateTime) {
    return DateFormat('dd.MM.yyyy').format(dateTime.toLocal());
  }

  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm').format(dateTime.toLocal());
  }

  static String formatDueDate(DateTime dueDate) {
    final now = DateTime.now();
    final localDue = dueDate.toLocal();
    final difference = localDue.difference(now);

    if (difference.isNegative) {
      final hours = difference.inHours.abs();
      if (hours < 24) {
        return 'Просрочено на $hours ч.';
      } else {
        final days = difference.inDays.abs();
        return 'Просрочено на $days дн.';
      }
    }

    if (difference.inHours < 24) {
      return 'Осталось ${difference.inHours} ч. (${DateFormat('HH:mm').format(localDue)})';
    }

    if (difference.inDays == 1) {
      return 'Завтра в ${DateFormat('HH:mm').format(localDue)}';
    }

    return 'До ${DateFormat('dd MMM, HH:mm', 'ru').format(localDue)}';
  }
}
