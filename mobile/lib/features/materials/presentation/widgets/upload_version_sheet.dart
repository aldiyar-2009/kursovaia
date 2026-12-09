import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/features/materials/data/group_material.dart';
import 'package:studyplan/features/materials/data/materials_repository.dart';

/// Picks a file for [PlatformFile]-based uploads; `FilePicker.pickFile` by
/// default, replaced in tests.
typedef PickFileFn = Future<PlatformFile?> Function();

Future<PlatformFile?> defaultPickFile() => FilePicker.pickFile();

/// Asks for an optional comment and uploads [file] as a new version of
/// [material]. Returns the updated material, or null when cancelled.
Future<GroupMaterial?> showUploadVersionSheet(
  BuildContext context, {
  required MaterialsRepository repository,
  required GroupMaterial material,
  required PlatformFile file,
}) {
  return showAppSheetCustom<GroupMaterial>(
    context,
    builder: (_) => _UploadVersionSheet(
      repository: repository,
      material: material,
      file: file,
    ),
  );
}

class _UploadVersionSheet extends StatefulWidget {
  final MaterialsRepository repository;
  final GroupMaterial material;
  final PlatformFile file;

  const _UploadVersionSheet({
    required this.repository,
    required this.material,
    required this.file,
  });

  @override
  State<_UploadVersionSheet> createState() => _UploadVersionSheetState();
}

class _UploadVersionSheetState extends State<_UploadVersionSheet> {
  final _comment = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await widget.file.readAsBytes();
      final updated = await widget.repository.uploadVersion(
        materialId: widget.material.id,
        bytes: bytes,
        fileName: widget.file.name,
        comment: _comment.text,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on MaterialsException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (e.failure) {
          MaterialsFailure.offline => l10n.group_errorOffline,
          MaterialsFailure.tooLarge => l10n.group_materialsFileTooLarge,
          _ => l10n.group_materialsUploadFailed,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = l10n.group_materialsUploadFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppSheetLayout(
      title: l10n.group_materialsUploadVersionTitle,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.material.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: 2),
          Text(
            widget.file.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 16),
          AppTextField(
            key: const ValueKey('version_comment'),
            controller: _comment,
            label: l10n.group_materialsVersionCommentLabel,
            enabled: !_busy,
            maxLines: 3,
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                MaterialsRepository.versionCommentMaxLength,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: context.text.bodySmall!.copyWith(color: palette.danger),
            ),
          ],
        ],
      ),
      primaryAction: FilledButton(
        key: const ValueKey('version_submit'),
        onPressed: _busy ? null : _submit,
        child: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(l10n.group_materialsUploadSubmit),
      ),
    );
  }
}
