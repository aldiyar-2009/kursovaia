import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:studyplan_app/core/utils/date_utils.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ru', null);
  });

  group('AppDateUtils Tests', () {
    test('should return correct Russian day names', () {
      expect(AppDateUtils.getDayNameFull(1), 'Понедельник');
      expect(AppDateUtils.getDayNameFull(2), 'Вторник');
      expect(AppDateUtils.getDayNameFull(3), 'Среда');
      expect(AppDateUtils.getDayNameFull(4), 'Четверг');
      expect(AppDateUtils.getDayNameFull(5), 'Пятница');
      expect(AppDateUtils.getDayNameFull(6), 'Суббота');
      expect(AppDateUtils.getDayNameFull(7), 'Воскресенье');
      expect(AppDateUtils.getDayNameFull(0), '');
      expect(AppDateUtils.getDayNameFull(8), '');
    });

    test('should return correct short Russian day names', () {
      expect(AppDateUtils.getDayNameShort(1), 'Пн');
      expect(AppDateUtils.getDayNameShort(5), 'Пт');
      expect(AppDateUtils.getDayNameShort(7), 'Вс');
    });

    test('should format date to dd.MM.yyyy', () {
      final date = DateTime(2026, 10, 15, 14, 30);
      expect(AppDateUtils.formatDate(date), '15.10.2026');
    });

    test('should format time to HH:mm', () {
      final time = DateTime(2026, 10, 15, 9, 5);
      expect(AppDateUtils.formatTime(time), '09:05');
    });

    test('should identify overdue relative time', () {
      final past = DateTime.now().subtract(const Duration(hours: 3));
      final formatted = AppDateUtils.formatDueDate(past);
      expect(formatted.startsWith('Просрочено'), true);
    });
  });
}
