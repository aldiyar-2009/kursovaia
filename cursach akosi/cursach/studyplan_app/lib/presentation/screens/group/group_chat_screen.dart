import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../bloc/deadline/deadline_bloc.dart';
import '../../../bloc/deadline/deadline_state.dart';
import '../../../bloc/group/group_bloc.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/group_models.dart';
import '../../../data/repositories/group_repository.dart';
import '../../widgets/common_widgets.dart';
import 'group_homework_screen.dart';

/// Чат группы. Когда кто-то добавляет ДЗ, здесь появляется карточка
/// с предложением добавить задание в свои дедлайны. Новые сообщения подтягиваются раз в 15 секунд.
class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({super.key});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<GroupMessage> _messages = [];
  Timer? _poll;
  bool _loading = true;
  bool _offline = false;
  bool _sending = false;

  GroupRepository get _repo => context.read<GroupRepository>();

  @override
  void initState() {
    super.initState();
    _loadInitial();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _loadNew());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final res = await _repo.getMessages();
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(res.data);
        _offline = res.fromCache;
        _loading = false;
      });
      _afterUpdate();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _offline = true;
      });
    }
  }

  Future<void> _loadNew() async {
    if (_messages.isEmpty) return _loadInitial();
    try {
      final res = await _repo.getMessages(afterId: _messages.last.id);
      if (!mounted) return;
      setState(() => _offline = false);
      if (res.data.isEmpty) return;
      setState(() => _messages.addAll(res.data));
      // Новое ДЗ в чате → обновить список ДЗ группы.
      if (res.data.any((m) => m.kind == 'homework')) {
        context.read<GroupBloc>().add(const LoadGroupDataEvent());
      }
      _afterUpdate();
    } on ApiException catch (e) {
      if (mounted && e.isNetworkError) setState(() => _offline = true);
    }
  }

  void _afterUpdate() {
    if (_messages.isNotEmpty) _repo.markSeen(_messages.last.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repo.sendMessage(text);
      _input.clear();
      await _loadNew();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.isNetworkError ? 'Нет соединения — сообщение не отправлено' : e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Чат группы')),
      body: Column(
        children: [
          if (_offline) OfflineBanner(onRetry: _loadNew),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'Сообщений пока нет. Здесь также появляются уведомления о новых ДЗ группы.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondaryLight),
                          ),
                        ),
                      )
                    : BlocBuilder<DeadlineBloc, DeadlineState>(
                        buildWhen: (p, c) => p.addedHomeworkIds != c.addedHomeworkIds,
                        builder: (context, deadlines) => ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          itemCount: _messages.length,
                          itemBuilder: (context, i) {
                            final m = _messages[i];
                            if (m.kind == 'text') return _Bubble(message: m);
                            return _SystemCard(
                              message: m,
                              added: m.homework != null && deadlines.addedHomeworkIds.contains(m.homework!.id),
                            );
                          },
                        ),
                      ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: const BoxDecoration(
                color: AppColors.surfaceLight,
                border: Border(top: BorderSide(color: AppColors.dividerLight)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: 'Сообщение…', isDense: true),
                    ),
                  ),
                  IconButton(
                    icon: _sending
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded, color: AppColors.primary),
                    onPressed: _send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final GroupMessage message;
  const _Bubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : AppColors.surfaceLight,
          border: mine ? null : Border.all(color: AppColors.dividerLight),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text(message.authorName,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary)),
            Text(message.body, style: TextStyle(color: mine ? Colors.white : AppColors.textPrimaryLight)),
            const SizedBox(height: 2),
            Text(
              DateFormat('HH:mm').format(message.createdAt.toLocal()),
              style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : AppColors.textSecondaryLight),
            ),
          ],
        ),
      ),
    );
  }
}

/// Системное сообщение: «Х добавил(а) ДЗ» (с кнопкой «Добавить в дедлайны») или «загрузил материал».
class _SystemCard extends StatelessWidget {
  final GroupMessage message;
  final bool added;
  const _SystemCard({required this.message, required this.added});

  @override
  Widget build(BuildContext context) {
    final hw = message.homework;
    final isHomework = message.isHomework;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHomework ? AppColors.primaryContainer.withValues(alpha: 0.55) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(isHomework ? Icons.assignment_outlined : Icons.attach_file, size: 16, color: AppColors.primaryDark),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isHomework ? (message.isMine ? 'Вы добавили домашнее задание' : '${message.authorName} добавил(а) ДЗ') : message.body,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
                ),
              ),
              Text(DateFormat('dd.MM HH:mm').format(message.createdAt.toLocal()),
                  style: const TextStyle(fontSize: 10, color: AppColors.textSecondaryLight)),
            ],
          ),
          if (hw != null) ...[
            const SizedBox(height: 6),
            if (hw.subjectTitle != null)
              Text(hw.subjectTitle!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight)),
            Text(
              hw.title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                decoration: hw.isDeleted ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: 2),
            Text('Срок: ${AppDateUtils.formatDateTime(hw.dueDate)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight)),
            const SizedBox(height: 6),
            if (hw.isDeleted)
              const Text('Задание удалено автором', style: TextStyle(fontSize: 12, color: AppColors.textSecondaryLight))
            else if (added)
              const Row(children: [
                Icon(Icons.check, size: 16, color: AppColors.statusCompleted),
                SizedBox(width: 4),
                Text('Добавлено в ваши дедлайны', style: TextStyle(fontSize: 12.5, color: AppColors.statusCompleted)),
              ])
            else
              FilledButton.tonalIcon(
                onPressed: () => addHomeworkToDeadlines(context, hw),
                icon: const Icon(Icons.add_task, size: 18),
                label: const Text('Добавить в мои дедлайны'),
              ),
          ],
        ],
      ),
    );
  }
}
