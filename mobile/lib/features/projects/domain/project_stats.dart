import 'package:studyplan/core/database/app_database.dart';

/// What one member has on a project board.
class MemberContribution {
  final String memberId;

  /// Live cards assigned to the member.
  final int assigned;

  /// Of those, in the `done` column.
  final int done;

  /// Of those, not done and past their due date.
  final int overdue;

  const MemberContribution({
    required this.memberId,
    required this.assigned,
    required this.done,
    required this.overdue,
  });

  /// Share of assigned cards that are done (0 when nothing is assigned).
  double get share => assigned == 0 ? 0 : done / assigned;
}

bool isCardOverdue(ProjectCard card, DateTime now) {
  final due = card.dueDate;
  return card.status != 'done' &&
      due != null &&
      due.toInt() < now.millisecondsSinceEpoch;
}

/// Done and total number of live cards.
({int done, int total}) projectProgress(Iterable<ProjectCard> cards) {
  var done = 0;
  var total = 0;
  for (final card in cards) {
    if (card.isDeleted) continue;
    total++;
    if (card.status == 'done') done++;
  }
  return (done: done, total: total);
}

/// Contribution of every project member, in the order of [memberIds], then
/// of people who still hold cards but are no longer members.
List<MemberContribution> contributionOf(
  Iterable<ProjectCard> cards,
  List<String> memberIds,
  DateTime now,
) {
  final order = <String>[...memberIds];
  final assigned = <String, int>{};
  final done = <String, int>{};
  final overdue = <String, int>{};
  for (final card in cards) {
    final assignee = card.assigneeId;
    if (card.isDeleted || assignee == null) continue;
    if (!order.contains(assignee)) order.add(assignee);
    assigned[assignee] = (assigned[assignee] ?? 0) + 1;
    if (card.status == 'done') done[assignee] = (done[assignee] ?? 0) + 1;
    if (isCardOverdue(card, now)) {
      overdue[assignee] = (overdue[assignee] ?? 0) + 1;
    }
  }
  return [
    for (final id in order)
      MemberContribution(
        memberId: id,
        assigned: assigned[id] ?? 0,
        done: done[id] ?? 0,
        overdue: overdue[id] ?? 0,
      ),
  ];
}
