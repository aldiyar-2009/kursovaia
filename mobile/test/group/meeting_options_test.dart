import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan/features/group/data/coordination_repository.dart';
import 'package:studyplan/features/group/domain/meeting_options.dart';

FreeSlot _slot(String date, String start, String end) =>
    FreeSlot(date: date, start: start, end: end, freeCount: 4, total: 4);

void main() {
  // Saturday 28 November 2026, 12:45.
  final now = DateTime(2026, 11, 28, 12, 45);

  test('a future window offers every half-hour start that fits the meeting', () {
    final starts = meetingStarts(_slot('2026-11-29', '09:00', '11:30'), 90, now);
    expect(starts.map(formatMinutes), ['09:00', '09:30', '10:00']);
  });

  test('today the meeting cannot start before now (rounded up to the grid)', () {
    final starts = meetingStarts(_slot('2026-11-28', '09:00', '15:00'), 90, now);
    expect(starts.map(formatMinutes), ['13:00', '13:30']);
  });

  test('a window with too little time left, or in the past, offers nothing', () {
    // 09:00–14:00 at 12:45: only 60 minutes remain from 13:00.
    expect(meetingStarts(_slot('2026-11-28', '09:00', '14:00'), 90, now), isEmpty);
    expect(meetingStarts(_slot('2026-11-27', '09:00', '20:00'), 90, now), isEmpty);
    expect(meetingStarts(_slot('not a date', '09:00', '20:00'), 90, now), isEmpty);
  });

  test('upcomingSlots drops finished windows and trims the one in progress', () {
    final slots = upcomingSlots(
      [
        _slot('2026-11-28', '09:00', '14:00'),
        _slot('2026-11-28', '09:00', '20:00'),
        _slot('2026-11-29', '09:00', '20:00'),
      ],
      90,
      now,
    );
    expect(
      slots.map((s) => '${s.date} ${s.start}–${s.end}'),
      ['2026-11-28 13:00–20:00', '2026-11-29 09:00–20:00'],
    );
  });

  test('a meeting option knows its start moment and compares by value', () {
    const a = MeetingOption(date: '2026-11-29', startMin: 570, endMin: 660);
    const b = MeetingOption(date: '2026-11-29', startMin: 570, endMin: 660);
    expect(a, b);
    expect({a}.contains(b), isTrue);
    expect(a.start, '09:30');
    expect(a.end, '11:00');
    expect(a.startsAt, DateTime(2026, 11, 29, 9, 30));
  });
}
