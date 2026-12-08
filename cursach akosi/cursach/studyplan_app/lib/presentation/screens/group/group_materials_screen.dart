import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import '../../../bloc/group/group_bloc.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../data/models/group_models.dart';
import '../../../data/repositories/group_repository.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';

/// Материалы группы: файлы, которые загрузили участники (до 25 МБ).
class GroupMaterialsScreen extends StatelessWidget {
  const GroupMaterialsScreen({super.key});

  Future<void> _upload(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;
    if (file.size > 25 * 1024 * 1024) {
      if (context.mounted) showSnack(context, 'Файл больше 25 МБ', error: true);
      return;
    }
    if (context.mounted) {
      context.read<GroupBloc>().add(UploadMaterialEvent(bytes: file.bytes!, fileName: file.name));
    }
  }

  /// Скачать и открыть через системное меню «Поделиться / Сохранить».
  Future<void> _open(BuildContext context, GroupMaterial m) async {
    showSnack(context, 'Скачиваем «${m.fileName}»…');
    try {
      final bytes = await context.read<GroupRepository>().downloadMaterial(m.id);
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, name: m.fileName, mimeType: m.mime)],
        fileNameOverrides: [m.fileName],
      ));
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  void _menu(BuildContext context, GroupMaterial m) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('Открыть / сохранить'),
              onTap: () {
                Navigator.pop(ctx);
                _open(context, m);
              },
            ),
            if (m.isMine)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.priorityHigh),
                title: const Text('Удалить', style: TextStyle(color: AppColors.priorityHigh)),
                onTap: () {
                  Navigator.pop(ctx);
                  context.read<GroupBloc>().add(DeleteMaterialEvent(m.id));
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GroupBloc, GroupState>(
      listener: (context, state) {
        if (state.errorMessage != null) showSnack(context, state.errorMessage!, error: true);
        if (state.successMessage != null) showSnack(context, state.successMessage!);
      },
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Материалы'),
            actions: [
              IconButton(
                tooltip: 'Загрузить файл',
                icon: state.uploading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.upload_file),
                onPressed: state.uploading ? null : () => _upload(context),
              ),
            ],
          ),
          body: Column(
            children: [
              if (state.fromCache)
                OfflineBanner(onRetry: () => context.read<GroupBloc>().add(const LoadGroupDataEvent())),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => context.read<GroupBloc>().add(const LoadGroupDataEvent()),
                  child: state.materials.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 60),
                          EmptyStateView(
                            icon: Icons.folder_open,
                            title: 'Материалов пока нет',
                            description: 'Загрузите конспект, презентацию или методичку — их увидит вся группа',
                            buttonText: 'Загрузить файл',
                            onButtonPressed: () => _upload(context),
                          ),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: state.materials.length,
                          itemBuilder: (context, i) {
                            final m = state.materials[i];
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                              child: ListTile(
                                leading: const Icon(Icons.insert_drive_file_outlined, color: AppColors.primary),
                                title: Text(m.fileName, maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: Text('${m.isMine ? 'Вы' : m.authorName} · ${m.sizeLabel}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.more_horiz),
                                  onPressed: () => _menu(context, m),
                                ),
                                onTap: () => _open(context, m),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
