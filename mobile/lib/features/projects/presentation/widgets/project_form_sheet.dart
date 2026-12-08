import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/confirm_dialog.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:uuid/uuid.dart';

/// Optional due date with pick / clear actions, shared by the project and
/// card sheets.
class DueDateField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime?>? onChanged;

  const DueDateField({super.key, required this.value, required this.onChanged});

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    // A date-only due means "by the end of that day".
    if (picked != null) {
      onChanged?.call(DateTime(picked.year, picked.month, picked.day, 23, 59));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final date = value;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.projects_dueLabel, style: context.text.bodySmall),
              const SizedBox(height: 2),
              Text(
                date == null
                    ? l10n.projects_dueNone
                    : DateFormat.yMMMd(locale).format(date),
                style: context.text.bodyMedium,
              ),
            ],
          ),
        ),
        if (date != null && onChanged != null)
          IconButton(
            tooltip: l10n.projects_dueClear,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => onChanged!(null),
          ),
        if (onChanged != null)
          IconButton(
            tooltip: l10n.projects_dueLabel,
            icon: const Icon(Icons.event_outlined, size: 20),
            onPressed: () => _pick(context),
          ),
      ],
    );
  }
}

/// Bottom sheet that creates a project in [groupId] or edits [project].
/// Returns the project id when saved.
Future<String?> showProjectFormSheet(
  BuildContext context, {
  required AppDatabase db,
  required String userId,
  required String groupId,
  required List<GroupMember> members,
  Project? project,
}) {
  return showAppSheetCustom<String>(
    context,
    builder: (_) => _ProjectFormSheet(
      db: db,
      userId: userId,
      groupId: groupId,
      members: members,
      project: project,
    ),
  );
}

class _ProjectFormSheet extends StatefulWidget {
  final AppDatabase db;
  final String userId;
  final String groupId;
  final List<GroupMember> members;
  final Project? project;

  const _ProjectFormSheet({
    required this.db,
    required this.userId,
    required this.groupId,
    required this.members,
    required this.project,
  });

  @override
  State<_ProjectFormSheet> createState() => _ProjectFormSheetState();
}

class _ProjectFormSheetState extends State<_ProjectFormSheet> {
  late final _title = TextEditingController(text: widget.project?.title);
  late final _description =
      TextEditingController(text: widget.project?.description);
  late final Set<String> _memberIds = widget.project == null
      ? {widget.userId}
      : ProjectDao.memberIdsOf(widget.project!).toSet();
  late DateTime? _due = widget.project?.dueDate == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(widget.project!.dueDate!.toInt());

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  bool _saving = false;

  bool get _valid => _title.text.trim().isNotEmpty && _memberIds.isNotEmpty;

  /// Saving would take the user off a project they can edit now.
  bool get _leavesProject =>
      widget.project != null &&
      ProjectDao.memberIdsOf(widget.project!).contains(widget.userId) &&
      !_memberIds.contains(widget.userId);

  Future<void> _save() async {
    if (_saving) return;
    final navigator = Navigator.of(context);
    if (_leavesProject) {
      // Only members may edit, so the user cannot undo this alone.
      final l10n = context.l10n;
      final ok = await showConfirmDialog(
        context,
        title: l10n.projects_leaveConfirmTitle,
        message: l10n.projects_leaveConfirmMessage,
        confirmLabel: l10n.projects_leaveConfirm,
        destructive: true,
      );
      if (!ok || _saving) return;
    }
    _saving = true;
    final id = widget.project?.id ?? const Uuid().v4();
    final description = _description.text.trim();
    // Keep the group's member order so the list is stable between devices.
    final known = [
      for (final m in widget.members)
        if (_memberIds.contains(m.id)) m.id,
    ];
    await ProjectDao(widget.db).saveProject(
      id: id,
      userId: widget.userId,
      groupId: widget.groupId,
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      memberIds: [
        ...known,
        ..._memberIds.where((id) => !known.contains(id)),
      ],
      dueDate: _due,
    );
    navigator.pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return AppSheetLayout(
      title: widget.project == null
          ? l10n.projects_create
          : l10n.projects_formTitleEdit,
      primaryAction: FilledButton(
        onPressed: _valid ? _save : null,
        child: Text(l10n.common_save),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('project_title'),
            controller: _title,
            label: l10n.projects_nameLabel,
            inputFormatters: [LengthLimitingTextInputFormatter(160)],
            autofocus: widget.project == null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _description,
            label: l10n.projects_descriptionLabel,
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          DueDateField(
            value: _due,
            onChanged: (due) => setState(() => _due = due),
          ),
          const SizedBox(height: 16),
          Text(l10n.projects_membersLabel, style: context.text.bodySmall),
          for (final member in widget.members)
            CheckboxListTile(
              key: ValueKey('project_member_${member.id}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(member.name),
              value: _memberIds.contains(member.id),
              onChanged: (checked) => setState(() {
                checked == true
                    ? _memberIds.add(member.id)
                    : _memberIds.remove(member.id);
              }),
            ),
          if (_memberIds.isEmpty)
            Text(
              l10n.projects_membersRequired,
              style: context.text.bodySmall!.copyWith(color: p.danger),
            )
          else if (_leavesProject)
            Text(
              l10n.projects_leaveWarning,
              key: const ValueKey('project_leave_warning'),
              style: context.text.bodySmall!.copyWith(color: p.warning),
            ),
        ],
      ),
    );
  }
}
