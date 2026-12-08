import 'package:studyplan/features/group/data/coordination_repository.dart';

/// Meeting starts are offered on the same half-hour grid the server uses for
/// free windows.
const int kMeetingGridMin = 30;

int _minutes(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return 0;
  return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
}

/// `HH:mm` of minutes since midnight.
String formatMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// A concrete meeting time inside a free window: what goes to a poll or
/// becomes the due time of a group task.
class MeetingOption {
  /// `YYYY-MM-DD`.
  final String date;
  final int startMin;
  final int endMin;

  const MeetingOption({
    required this.date,
    required this.startMin,
    required this.endMin,
  });

  String get start => formatMinutes(startMin);
  String get end => formatMinutes(endMin);

  DateTime get startsAt => DateTime.parse('${date}T$start:00');

  @override
  bool operator ==(Object other) =>
      other is MeetingOption &&
      other.date == date &&
      other.startMin == startMin &&
      other.endMin == endMin;

  @override
  int get hashCode => Object.hash(date, startMin, endMin);
}

/// Starts (minutes since midnight) at which a [durationMin] meeting fits into
/// [slot] and has not begun yet at [now]. Empty for a window that is over or
/// has too little time left.
List<int> meetingStarts(FreeSlot slot, int durationMin, DateTime now) {
  final day = DateTime.tryParse(slot.date);
  if (day == null) return const [];
  final today = DateTime(now.year, now.month, now.day);
  if (day.isBefore(today)) return const [];
  var first = _minutes(slot.start);
  final end = _minutes(slot.end);
  if (day == today) {
    final nowMin = now.hour * 60 + now.minute;
    final next = (nowMin / kMeetingGridMin).ceil() * kMeetingGridMin;
    if (next > first) first = next;
  }
  return [
    for (var t = first; t + durationMin <= end; t += kMeetingGridMin) t,
  ];
}

/// The windows of a server answer that are still usable at [now]: windows in
/// the past are dropped and today's windows start not earlier than now.
List<FreeSlot> upcomingSlots(
  List<FreeSlot> slots,
  int durationMin,
  DateTime now,
) {
  final out = <FreeSlot>[];
  for (final slot in slots) {
    final starts = meetingStarts(slot, durationMin, now);
    if (starts.isEmpty) continue;
    out.add(FreeSlot(
      date: slot.date,
      start: formatMinutes(starts.first),
      end: slot.end,
      freeCount: slot.freeCount,
      total: slot.total,
    ));
  }
  return out;
}
