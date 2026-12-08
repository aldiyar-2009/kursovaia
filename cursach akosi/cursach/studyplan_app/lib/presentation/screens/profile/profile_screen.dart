import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/auth/auth_bloc.dart';
import '../../../bloc/auth/auth_event.dart';
import '../../../bloc/auth/auth_state.dart';
import '../../../bloc/college/college_bloc.dart';
import '../../../bloc/sync/sync_bloc.dart';
import '../../../bloc/sync/sync_event.dart';
import '../../../bloc/sync/sync_state.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_utils.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _showEditNameDialog(BuildContext context, String? currentName) {
    final controller = TextEditingController(text: currentName ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Изменить имя'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'ФИО / Имя'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                context.read<AuthBloc>().add(UpdateProfileEvent(controller.text.trim()));
                Navigator.pop(ctx);
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  void _showServerSettingsDialog(BuildContext context) {
    final controller = TextEditingController(text: ApiConstants.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Настройка сервера'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Укажите адрес бэкенда:\n'
              '• 10.0.2.2:3001 — для Android эмулятора\n'
              '• localhost:3001 — для Windows/Web\n'
              '• 192.168.x.x:3001 — для телефона в той же Wi-Fi сети',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(labelText: 'URL сервера'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                ApiConstants.baseUrl = controller.text.trim();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Сервер установлен: ${ApiConstants.baseUrl}')),
                );
              }
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text('Данные на этом устройстве будут очищены. '
            'Дедлайны, которые успели синхронизироваться, вернутся после следующего входа.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).popUntil((r) => r.isFirst);
              context.read<AuthBloc>().add(LogoutEvent());
            },
            child: const Text('Выйти', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль и настройки')),
      body: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          final user = state.user;
          final snapshot = context.watch<CollegeBloc>().state.snapshot;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Карточка студента
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 36,
                          backgroundColor: AppColors.primaryContainer,
                          child: Icon(Icons.person, size: 40, color: AppColors.primary),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          user?.fullName ?? 'Студент',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        if (user?.login != null)
                          Text(
                            'SmartNation: ${user!.login}',
                            style: const TextStyle(color: AppColors.textSecondaryLight, fontSize: 13),
                          ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            if (user?.snGroup != null) _Badge(text: 'Группа ${user!.snGroup}'),
                            if (snapshot?.course != null) _Badge(text: '${snapshot!.course} курс'),
                          ],
                        ),
                        if (snapshot?.qualification != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            snapshot!.qualification!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                          ),
                        ],
                        if (snapshot?.curator != null)
                          Text(
                            'Куратор: ${snapshot!.curator}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Синхронизация
                BlocBuilder<SyncBloc, SyncState>(
                  builder: (context, sync) {
                    final last = sync.lastSyncAt != null ? DateTime.tryParse(sync.lastSyncAt!) : null;
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          sync.isOnline ? Icons.cloud_done_outlined : Icons.cloud_off,
                          color: sync.isOnline ? AppColors.syncSynced : AppColors.priorityHigh,
                        ),
                        title: Text(sync.isOnline ? 'Синхронизация' : 'Офлайн режим'),
                        subtitle: Text(
                          last != null
                              ? 'Последняя: ${AppDateUtils.formatDateTime(last)}'
                              : 'Ещё не выполнялась',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: sync.status == SyncStatus.syncing
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                            : IconButton(
                                icon: const Icon(Icons.sync),
                                onPressed: () => context.read<SyncBloc>().add(const TriggerSyncEvent()),
                              ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Настройки и действия
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: const Text('Изменить имя'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showEditNameDialog(context, user?.fullName),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.dns_outlined),
                        title: const Text('Адрес сервера (API URL)'),
                        subtitle: Text(ApiConstants.baseUrl, style: const TextStyle(fontSize: 11)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showServerSettingsDialog(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.logout, color: Colors.red),
                        title: const Text('Выйти из аккаунта', style: TextStyle(color: Colors.red)),
                        onTap: () => _confirmLogout(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Информация о проекте для защиты
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.dividerLight),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Курсовая работа: «StudyPlan»',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Тема: Разработка мобильного приложения для формирования персонального учебного расписания и контроля дедлайнов.',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Стек: Flutter (Dart) + BLoC + SQLite (sqflite) + Node.js (Express + Knex + PostgreSQL). '
                        'Интеграции: SmartNation (оценки, задания), расписание колледжа (Excel), DSVR News (Telegram).',
                        style: TextStyle(fontSize: 11, color: AppColors.textSecondaryLight),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  const _Badge({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: BorderRadius.circular(12)),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
      ),
    );
  }
}
