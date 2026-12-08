import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Schedule Exchange Format Tests', () {
    const sampleJson = '''
    {
      "version": "1.0",
      "exported_at": "2026-10-11T12:00:00.000Z",
      "group_name": "ИВТ-21",
      "subjects": [
        {
          "id": "e0000000-0000-0000-0000-000000000001",
          "title": "Базы данных и СУБД",
          "teacher_name": "Иванов И.И.",
          "color_hex": "#0F766E"
        }
      ],
      "lessons": [
        {
          "id": "f0000000-0000-0000-0000-000000000001",
          "subject_id": "e0000000-0000-0000-0000-000000000001",
          "day_of_week": 1,
          "start_time": "09:00",
          "end_time": "10:30",
          "classroom": "Ауд. 412",
          "lesson_type": "lecture",
          "is_cancelled": false,
          "valid_from": "2026-09-01",
          "valid_to": null
        }
      ]
    }
    ''';

    test('should successfully decode valid schedule JSON structure', () {
      final decoded = jsonDecode(sampleJson) as Map<String, dynamic>;
      expect(decoded['version'], '1.0');
      expect(decoded['group_name'], 'ИВТ-21');

      final subjects = decoded['subjects'] as List<dynamic>;
      expect(subjects.length, 1);
      final s = subjects.first as Map<String, dynamic>;
      expect(s['title'], 'Базы данных и СУБД');
      expect(s['color_hex'], '#0F766E');

      final lessons = decoded['lessons'] as List<dynamic>;
      expect(lessons.length, 1);
      final l = lessons.first as Map<String, dynamic>;
      expect(l['day_of_week'], 1);
      expect(l['start_time'], '09:00');
      expect(l['end_time'], '10:30');
      expect(l['lesson_type'], 'lecture');
    });

    test('should validate that day_of_week is between 1 and 7', () {
      final decoded = jsonDecode(sampleJson) as Map<String, dynamic>;
      final lessons = decoded['lessons'] as List<dynamic>;
      for (var l in lessons) {
        final day = (l['day_of_week'] as num).toInt();
        expect(day >= 1 && day <= 7, true, reason: 'День недели должен быть от 1 (Пн) до 7 (Вс)');
      }
    });
  });
}
