import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/confirm_dialog.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/features/materials/data/group_material.dart';
import 'package:studyplan/features/materials/data/materials_repository.dart';
import 'package:studyplan/features/materials/presentation/widgets/upload_version_sheet.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

/// What happened in the material sheet, for the list behind it.
enum MaterialSheetResult { changed, deleted }

String formatFileSize(AppLocalizations l10n, String locale, int bytes) {
  final format = NumberFormat('0.#', locale);
  if (bytes < 1024) return l10n.group_materialsSizeB('$bytes');
  if (bytes < 1024 * 1024) {
    return l10n.group_materialsSizeKb(format.format(bytes / 1024));
  }
  return l10n.group_materialsSizeMb(format.format(bytes / (1024 * 1024)));
}

/// "стр. 5" / "слайд 3" for a search hit, null when the file has no pages.
String? locationLabel(AppLocalizations l10n, String? kind, int? location) {
  if (location == null) return null;
  return switch (kind) {
    'page' => l10n.group_materialsPage('$location'),
    'slide' => l10n.group_materialsSlide('$location'),
    _ => null,
  };
}

String _formatDate(String locale, int ms) => DateFormat(
  'd MMM y, HH:mm',
  locale,
).format(DateTime.fromMillisecondsSinceEpoch(ms));

/// Downloads a stored file and saves it; shows the outcome in a snack bar.
Future<void> saveMaterialFile(
  BuildContext context,
  MaterialsRepository repository, {
  required String filePath,
  required String fileName,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  void snack(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  try {
    final bytes = await repository.downloadFile(filePath);
    final saved = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
    // In a browser the file goes to «Downloads» and no path comes back:
    // still say that something happened.
    if (saved != null || kIsWeb) {
      snack(
        kIsWeb
            ? l10n.group_materialsDownloadStarted
            : l10n.group_materialsDownloadDone,
      );
    }
  } catch (_) {
    snack(l10n.group_materialsDownloadFailed);
  }
}

/// Material details: download, upload a new version, version history and
/// (for its creator) deletion.
Future<MaterialSheetResult?> showMaterialSheet(
  BuildContext context, {
  required MaterialsRepository repository,
  required GroupMaterial material,
  required String userId,
  PickFileFn pickFile = defaultPickFile,
}) {
  return showAppSheetCustom<MaterialSheetResult>(
    context,
    builder: (_) => _MaterialSheet(
      repository: repository,
      material: material,
      userId: userId,
      pickFile: pickFile,
    ),
  );
}

class _MaterialSheet extends StatefulWidget {
  final MaterialsRepository repository;
  final GroupMaterial material;
  final String userId;
  final PickFileFn pickFile;

  const _MaterialSheet({
    required this.repository,
    required this.material,
    required this.userId,
    required this.pickFile,
  });

  @override
  State<_MaterialSheet> createState() => _MaterialSheetState();
}

class _MaterialSheetState extends State<_MaterialSheet> {
  late GroupMaterial _material = widget.material;
  List<MaterialVersion>? _versions;
  bool _versionsFailed = false;
  bool _changed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadVersions();
  }

  Future<void> _loadVersions() async {
    try {
      final list = await widget.repository.versions(_material.id);
      if (!mounted) return;
      setState(() {
        _versions = list;
        _versionsFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _versionsFailed = true);
    }
  }

  void _close() =>
      Navigator.of(context).pop(_changed ? MaterialSheetResult.changed : null);

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _download(String filePath, String fileName) async {
    if (_busy) return;
    setState(() => _busy = true);
    await saveMaterialFile(
      context,
      widget.repository,
      filePath: filePath,
      fileName: fileName.isEmpty ? _material.title : fileName,
    );
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _uploadVersion() async {
    final l10n = context.l10n;
    final PlatformFile? file;
    try {
      file = await widget.pickFile();
    } catch (_) {
      _snack(l10n.group_materialsUploadFailed);
      return;
    }
    if (file == null || !mounted) return;
    final updated = await showUploadVersionSheet(
      context,
      repository: widget.repository,
      material: _material,
      file: file,
    );
    if (updated == null || !mounted) return;
    setState(() {
      _material = updated;
      _changed = true;
    });
    _snack(l10n.group_materialsVersionDone);
    _loadVersions();
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l10n.group_materialsDeleteConfirmTitle,
      message: l10n.group_materialsDeleteConfirmMessage(_material.title),
      confirmLabel: l10n.group_materialsDelete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await widget.repository.delete(_material.id);
      if (mounted) Navigator.of(context).pop(MaterialSheetResult.deleted);
    } on MaterialsException {
      if (mounted) _snack(l10n.group_materialsDeleteFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toString();
    final m = _material;
    final versions = _versions;
    final current = versions?.where((v) => v.isCurrent).firstOrNull;
    final updatedBy = current?.uploaderName.isNotEmpty == true
        ? current!.uploaderName
        : m.uploaderName;
    final canDelete = m.uploaderId == widget.userId;

    // Closing by a swipe returns null: the list refreshes after any close.
    return AppSheetLayout(
      title: m.title.isEmpty ? m.fileName : m.title,
      onClose: _close,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              ?m.subjectTitle,
              m.fileName,
              formatFileSize(l10n, locale, m.fileSize),
            ].join(' · '),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.group_materialsUpdatedBy(
              updatedBy,
              _formatDate(locale, current?.createdAt ?? m.updatedAt),
            ),
            style: context.text.bodySmall,
          ),
          if (m.textUnavailable) ...[
            const SizedBox(height: 4),
            Text(
              l10n.group_materialsTextUnavailable,
              style: context.text.bodySmall!.copyWith(
                color: palette.textTertiary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('material_download'),
            onPressed: _busy ? null : () => _download(m.filePath, m.fileName),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(l10n.group_materialsDownload),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('material_upload_version'),
            onPressed: _busy ? null : _uploadVersion,
            icon: const Icon(Icons.upload_file_outlined, size: 18),
            label: Text(l10n.group_materialsUploadVersion),
          ),
          SectionHeader(l10n.group_materialsVersions),
          if (versions == null && _versionsFailed)
            Text(
              l10n.group_materialsVersionsFailed,
              style: context.text.bodySmall,
            )
          else if (versions == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            ListGroup(
              children: [
                for (final v in versions)
                  ListRow(
                    key: ValueKey('version_${v.versionNo}'),
                    title: [
                      l10n.group_materialsVersionLabel('${v.versionNo}'),
                      if (v.isCurrent) l10n.group_materialsVersionCurrent,
                    ].join(' · '),
                    subtitle: [
                      [
                        if (v.uploaderName.isNotEmpty) v.uploaderName,
                        _formatDate(locale, v.createdAt),
                        formatFileSize(l10n, locale, v.fileSize),
                      ].join(' · '),
                      ?v.comment,
                    ].join('\n'),
                    trailing: IconButton(
                      tooltip: l10n.group_materialsDownload,
                      icon: const Icon(Icons.download_outlined),
                      onPressed: _busy
                          ? null
                          : () => _download(v.filePath, v.fileName),
                    ),
                  ),
              ],
            ),
          if (canDelete) ...[
            const SizedBox(height: 16),
            TextButton(
              key: const ValueKey('material_delete'),
              style: TextButton.styleFrom(foregroundColor: palette.danger),
              onPressed: _delete,
              child: Text(l10n.group_materialsDelete),
            ),
          ],
        ],
      ),
    );
  }
}
