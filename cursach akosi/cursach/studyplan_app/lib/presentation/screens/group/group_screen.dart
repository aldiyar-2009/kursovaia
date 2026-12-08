import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import '../../../bloc/auth/auth_bloc.dart';
import '../../../bloc/auth/auth_event.dart';
import '../../../bloc/auth/auth_state.dart';
import '../../../bloc/group/group_bloc.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/group_model.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/sync_status_badge.dart';
import 'group_chat_screen.dart';
import 'group_homework_screen.dart';
import 'group_materials_screen.dart';

/// Группа: приглашение, ДЗ, чат, материалы, участники. Все участники равны — ролей нет.
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key});

  String _membersLabel(int n) {
    final mod10 = n % 10, mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return '$n участник';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return '$n участника';
    return '$n участников';
  }

  void _reload(BuildContext context) {
    context.read<AuthBloc>().add(LoadGroupInfoEvent());
    context.read<GroupBloc>().add(const LoadGroupDataEvent());
  }

  void _confirmLeave(BuildContext context, GroupModel group) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Покинуть группу?'),
        content: Text('Вы перестанете видеть ДЗ, чат и материалы группы «${group.name}». '
            'Вернуться можно по коду приглашения.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.read<AuthBloc>().add(LeaveGroupEvent());
            },
            child: const Text('Покинуть', style: TextStyle(color: AppColors.priorityHigh)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (p, c) => c.successMessage != null || c.errorMessage != null,
      listener: (context, state) {
        if (state.errorMessage != null) showSnack(context, state.errorMessage!, error: true);
        if (state.successMessage != null) showSnack(context, state.successMessage!);
      },
      builder: (context, auth) {
        final group = auth.group;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Группа'),
            actions: const [SyncStatusBadge(), ProfileAction()],
          ),
          body: group == null
              ? (auth.user?.groupId != null
                  ? const Center(child: CircularProgressIndicator())
                  : const _NoGroupView())
              : BlocConsumer<GroupBloc, GroupState>(
                  listener: (context, state) {
                    if (state.errorMessage != null && !state.fromCache) {
                      showSnack(context, state.errorMessage!, error: true);
                    }
                  },
                  builder: (context, data) {
                    final membersCount = data.members.isNotEmpty ? data.members.length : group.membersCount;
                    return RefreshIndicator(
                      onRefresh: () async => _reload(context),
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 32),
                        children: [
                          if (data.fromCache || data.status == GroupDataStatus.error)
                            OfflineBanner(onRetry: () => _reload(context)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(group.name, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text(_membersLabel(membersCount),
                                    style: const TextStyle(color: AppColors.textSecondaryLight)),
                              ],
                            ),
                          ),
                          const SectionHeader('Приглашение'),
                          _InviteCard(group: group),
                          const SizedBox(height: 8),
                          _NavTile(
                            icon: Icons.assignment_outlined,
                            title: 'Домашние задания',
                            badge: data.upcomingHomework.isEmpty ? null : '${data.upcomingHomework.length}',
                            onTap: () => Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => const GroupHomeworkScreen())),
                          ),
                          _NavTile(
                            icon: Icons.forum_outlined,
                            title: 'Чат группы',
                            onTap: () => Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => const GroupChatScreen())),
                          ),
                          _NavTile(
                            icon: Icons.folder_outlined,
                            title: 'Материалы группы',
                            badge: data.materials.isEmpty ? null : '${data.materials.length}',
                            onTap: () => Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => const GroupMaterialsScreen())),
                          ),
                          const SectionHeader('Участники'),
                          Card(
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            child: data.members.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Center(child: CircularProgressIndicator()),
                                  )
                                : Column(
                                    children: [
                                      for (var i = 0; i < data.members.length; i++) ...[
                                        if (i > 0) const Divider(height: 1, indent: 16),
                                        ListTile(
                                          leading: CircleAvatar(
                                            radius: 16,
                                            backgroundColor: AppColors.primaryContainer,
                                            child: Text(
                                              data.members[i].fullName.characters.first.toUpperCase(),
                                              style: const TextStyle(color: AppColors.primaryDark, fontSize: 13),
                                            ),
                                          ),
                                          title: Text(data.members[i].fullName),
                                          trailing: data.members[i].isMe
                                              ? const Text('вы', style: TextStyle(color: AppColors.textSecondaryLight))
                                              : null,
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                          const SizedBox(height: 20),
                          Card(
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            child: ListTile(
                              title: const Text('Покинуть группу', style: TextStyle(color: AppColors.priorityHigh)),
                              onTap: () => _confirmLeave(context, group),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _InviteCard extends StatelessWidget {
  final GroupModel group;
  const _InviteCard({required this.group});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              group.inviteCode,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 6),
            ),
            const SizedBox(height: 6),
            const Text(
              'Одногруппники из вашей группы колледжа попадают сюда автоматически. '
              'Остальные могут ввести этот код в разделе «Группа».',
              style: TextStyle(color: AppColors.textSecondaryLight, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: group.inviteCode));
                      showSnack(context, 'Код скопирован');
                    },
                    child: const Text('Копировать'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => SharePlus.instance.share(ShareParams(
                      text: 'Присоединяйся к группе «${group.name}» в StudyPlan! Код приглашения: ${group.inviteCode}',
                    )),
                    child: const Text('Пригласить'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? badge;
  final VoidCallback onTap;

  const _NavTile({required this.icon, required this.title, this.badge, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: ListTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                child: Text(badge!, style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// Студент не в группе (вышел или группа колледжа не определилась).
class _NoGroupView extends StatelessWidget {
  const _NoGroupView();

  void _ask(BuildContext context, {required bool join}) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(join ? 'Вступить в группу' : 'Создать группу'),
        content: TextField(
          controller: controller,
          textCapitalization: join ? TextCapitalization.characters : TextCapitalization.sentences,
          decoration: InputDecoration(labelText: join ? 'Код приглашения' : 'Название группы'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(ctx);
              context.read<AuthBloc>().add(join ? JoinGroupEvent(text) : CreateGroupEvent(text));
            },
            child: Text(join ? 'Вступить' : 'Создать'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 40),
        const Icon(Icons.groups_outlined, size: 64, color: AppColors.primary),
        const SizedBox(height: 16),
        const Text(
          'Вы не состоите в группе',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'В группе можно делиться домашними заданиями и материалами. '
          'Вступите по коду приглашения или создайте свою.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondaryLight),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () => _ask(context, join: true),
          icon: const Icon(Icons.login),
          label: const Text('Вступить по коду'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _ask(context, join: false),
          icon: const Icon(Icons.add),
          label: const Text('Создать группу'),
        ),
      ],
    );
  }
}
