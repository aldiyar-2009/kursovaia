import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/database/project_dao.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/confirm_dialog.dart';
import 'package:studyplan/features/projects/presentation/widgets/project_form_sheet.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';
import 'package:uuid/uuid.dart';

/// Label above a dropdown, the same as [AppTextField] puts above its field.
class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: context.text.labelMedium!.copyWith(
        color: context.palette.textSecondary,
      ),
    ),
  );
}

/// Column title of a card status.
String cardStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'in_progress' => l10n.projects_statusInProgress,
      'review' => l10n.projects_statusReview,
      'done' => l10n.projects_statusDone,
      _ => l10n.projects_statusTodo,
    };

/// Bottom sheet of a board card: creates one in [projectId] (with
/// [initialStatus]) or edits [card]. With [canEdit] false it only shows the
/// card. [assignees] maps project member ids to names.
Future<void> showCardSheet(
  BuildContext context, {
  required AppDatabase db,
  required String userId,
  required String projectId,
  required Map<String, String> assignees,
  ProjectCard? card,
  String initialStatus = 'todo',
  int position = 0,
  bool canEdit = true,
}) {
  return showAppSheetCustom<void>(
    context,
    builder: (_) => _CardSheet(
      db: db,
      userId: userId,
      projectId: projectId,
      assignees: assignees,
      card: card,
      initialStatus: initialStatus,
      position: position,
      canEdit: canEdit,
    ),
  );
}

class _CardSheet extends StatefulWidget {
  final AppDatabase db;
  final String userId;
  final String projectId;
  final Map<String, String> assignees;
  final ProjectCard? card;
  final String initialStatus;
  final int position;
  final bool canEdit;

  const _CardSheet({
    required this.db,
    required this.userId,
    required this.projectId,
    required this.assignees,
    required this.card,
    required this.initialStatus,
    required this.position,
    required this.canEdit,
  });

  @override
  State<_CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<_CardSheet> {
  late final _title = TextEditingController(text: widget.card?.title);
  late final _description =
      TextEditingController(text: widget.card?.description);
  late String _status = widget.card?.status ?? widget.initialStatus;
  // An assignee who left the project is dropped on the next save.
  late String? _assigneeId =
      widget.assignees.containsKey(widget.card?.assigneeId)
          ? widget.card?.assigneeId
          : null;
  late DateTime? _due = widget.card?.dueDate == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(widget.card!.dueDate!.toInt());

  late final ProjectDao _dao = ProjectDao(widget.db);
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final navigator = Navigator.of(context);
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final moved = widget.card != null && widget.card!.status != _status;
    final description = _description.text.trim();
    await _dao.saveCard(
      id: widget.card?.id ?? const Uuid().v4(),
      userId: widget.userId,
      projectId: widget.projectId,
      title: _title.text.trim(),
      description: description.isEmpty ? null : description,
      status: _status,
      assigneeId: _assigneeId,
      dueDate: _due,
      position: widget.card?.position ?? widget.position,
    );
    navigator.pop();
    // The card leaves the column on screen: say where it went.
    if (moved) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(l10n.projects_movedTo(cardStatusLabel(l10n, _status))),
        ));
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.projects_deleteCardTitle,
      message: l10n.projects_deleteCardMessage,
      confirmLabel: l10n.common_delete,
      destructive: true,
    );
    if (!ok || _saving) return;
    _saving = true;
    await _dao.softDeleteCard(widget.card!.id);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final canEdit = widget.canEdit;
    return AppSheetLayout(
      title: widget.card == null
          ? l10n.projects_cardTitleNew
          : l10n.projects_cardTitleEdit,
      primaryAction: canEdit
          ? FilledButton(
              onPressed: _title.text.trim().isEmpty ? null : _save,
              child: Text(l10n.common_save),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('card_title'),
            controller: _title,
            label: l10n.projects_cardNameLabel,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            enabled: canEdit,
            autofocus: canEdit && widget.card == null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _description,
            label: l10n.projects_descriptionLabel,
            enabled: canEdit,
            maxLines: 3,
          ),
          const SizedBox(height: 12),
          _FieldLabel(l10n.projects_assigneeLabel),
          DropdownButtonFormField<String?>(
            key: const ValueKey('card_assignee'),
            initialValue: _assigneeId,
            isExpanded: true,
            style: context.text.bodyMedium,
            dropdownColor: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.projects_unassigned),
              ),
              for (final entry in widget.assignees.entries)
                DropdownMenuItem<String?>(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: canEdit
                ? (id) => setState(() => _assigneeId = id)
                : null,
          ),
          const SizedBox(height: 12),
          _FieldLabel(l10n.projects_statusLabel),
          DropdownButtonFormField<String>(
            key: const ValueKey('card_status'),
            initialValue: _status,
            isExpanded: true,
            style: context.text.bodyMedium,
            dropdownColor: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            items: [
              for (final status in kCardStatuses)
                DropdownMenuItem<String>(
                  value: status,
                  child: Text(cardStatusLabel(l10n, status)),
                ),
            ],
            onChanged: canEdit
                ? (status) => setState(() => _status = status ?? _status)
                : null,
          ),
          const SizedBox(height: 16),
          DueDateField(
            value: _due,
            onChanged: canEdit ? (due) => setState(() => _due = due) : null,
          ),
          if (canEdit && widget.card != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _delete,
                style: TextButton.styleFrom(foregroundColor: p.danger),
                child: Text(l10n.projects_deleteCard),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
