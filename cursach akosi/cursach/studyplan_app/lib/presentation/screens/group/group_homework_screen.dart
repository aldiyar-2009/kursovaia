import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/college/college_bloc.dart';
import '../../../bloc/deadline/deadline_bloc.dart';
import '../../../bloc/deadline/deadline_event.dart';
import '../../../bloc/deadline/deadline_state.dart';
import '../../../bloc/group/group_bloc.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/deadline_model.dart';
import '../../../data/models/group_models.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/empty_state_view.dart';

/// Добавить общее ДЗ группы в свои дедлайны (без дублей — по source_homework_id).
void addHomeworkToDeadlines(BuildContext context, GroupHomework hw) {
  context.read<DeadlineBloc>().add(CreateDeadlineEvent(
        title: hw.title,
        description: [
          if (hw.subjectTitle != null) hw.subjectTitle!,
          if (hw.description != null && hw.description!.isNotEmpty) hw.description!,
        ].join('\n'),
        dueDate: hw.dueDate,
        priority: 3,
        category: DeadlineCategory.homework,
        sourceHomeworkId: hw.id,
      ));
}

/// Общие домашние задания группы. Добавить ДЗ может любой участник.
class GroupHomeworkScreen extends StatelessWidget {
  const GroupHomeworkScreen({super.key});

  void _showAdd(BuildContext context) {
    // Подсказки предметов — из расписания колледжа.
    final subjects = context.read<CollegeBloc>().state.timetable.map((l) => l.subject).toSet().toList()..sort();
    showDialog(
      context: context,
      builder: (_) => AddHomeworkDialog(
        subjects: subjects,
        onSubmit: (event) => context.read<GroupBloc>().add(event),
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
        final upcoming = state.upcomingHomework;
        final past = state.homework.where((h) => !upcoming.contains(h)).toList().reversed.toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Домашние задания группы')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAdd(context),
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Добавить ДЗ'),
          ),
          body: Column(
            children: [
              if (state.fromCache)
                OfflineBanner(onRetry: () => context.read<GroupBloc>().add(const LoadGroupDataEvent())),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => context.read<GroupBloc>().add(const LoadGroupDataEvent()),
                  child: state.homework.isEmpty
                      ? ListView(children: [
                          const SizedBox(height: 60),
                          EmptyStateView(
                            icon: Icons.assignment_outlined,
                            title: 'Пока нет заданий',
                            description: 'Добавьте ДЗ — одногруппники увидят его и получат уведомление в чате',
                            buttonText: 'Добавить ДЗ',
                            onButtonPressed: () => _showAdd(context),
                          ),
                        ])
                      : BlocBuilder<DeadlineBloc, DeadlineState>(
                          buildWhen: (p, c) => p.addedHomeworkIds != c.addedHomeworkIds,
                          builder: (context, deadlines) => ListView(
                            padding: const EdgeInsets.only(bottom: 90),
                            children: [
                              if (upcoming.isNotEmpty) SectionHeader('Актуальные (${upcoming.length})'),
                              ...upcoming.map((h) => HomeworkCard(
                                    homework: h,
                                    added: deadlines.addedHomeworkIds.contains(h.id),
                                  )),
                              if (past.isNotEmpty) SectionHeader('Прошедшие (${past.length})'),
                              ...past.map((h) => HomeworkCard(homework: h, added: true, muted: true)),
                            ],
                          ),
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

class HomeworkCard extends StatelessWidget {
  final GroupHomework homework;
  final bool added;
  final bool muted;

  const HomeworkCard({super.key, required this.homework, required this.added, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final h = homework;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.dividerLight),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (h.subjectTitle != null)
                        Text(h.subjectTitle!,
                            style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600)),
                      Text(
                        h.title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: muted ? AppColors.textSecondaryLight : AppColors.textPrimaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                if (h.isMine)
                  IconButton(
                    tooltip: 'Удалить',
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.grey),
                    onPressed: () => context.read<GroupBloc>().add(DeleteGroupHomeworkEvent(h.id)),
                  ),
              ],
            ),
            if (h.description != null && h.description!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(h.description!, style: const TextStyle(fontSize: 13, color: AppColors.textSecondaryLight)),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.event, size: 14, color: AppColors.textSecondaryLight),
                const SizedBox(width: 4),
                Text(
                  muted ? 'до ${AppDateUtils.formatDateTime(h.dueDate)}' : AppDateUtils.formatDueDate(h.dueDate),
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    h.isMine ? 'добавили вы' : h.authorName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
                  ),
                ),
                if (!muted)
                  added
                      ? const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                          child: Row(children: [
                            Icon(Icons.check, size: 16, color: AppColors.statusCompleted),
                            SizedBox(width: 4),
                            Text('В дедлайнах', style: TextStyle(fontSize: 12, color: AppColors.statusCompleted)),
                          ]),
                        )
                      : TextButton.icon(
                          onPressed: () => addHomeworkToDeadlines(context, h),
                          icon: const Icon(Icons.add_task, size: 16),
                          label: const Text('В дедлайны'),
                        ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Диалог «Новое ДЗ для группы».
class AddHomeworkDialog extends StatefulWidget {
  final List<String> subjects;
  final void Function(CreateGroupHomeworkEvent event) onSubmit;

  const AddHomeworkDialog({super.key, required this.subjects, required this.onSubmit});

  @override
  State<AddHomeworkDialog> createState() => _AddHomeworkDialogState();
}

class _AddHomeworkDialogState extends State<AddHomeworkDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  String? _subject;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 23, minute: 59);

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Новое ДЗ для группы', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.subjects.isNotEmpty) ...[
                DropdownButtonFormField<String?>(
                  initialValue: _subject,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Предмет', prefixIcon: Icon(Icons.book_outlined)),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Без предмета')),
                    ...widget.subjects.map(
                      (s) => DropdownMenuItem<String?>(value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
                    ),
                  ],
                  onChanged: (v) => setState(() => _subject = v),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Задание *',
                  hintText: 'например: Практическая работа 4',
                  prefixIcon: Icon(Icons.task_alt),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Введите задание' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _desc,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Подробности', prefixIcon: Icon(Icons.notes)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(AppDateUtils.formatDate(_date)),
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime.now().subtract(const Duration(days: 1)),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (d != null) setState(() => _date = d);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.access_time, size: 16),
                      label: Text(_time.format(context)),
                      onPressed: () async {
                        final t = await showTimePicker(context: context, initialTime: _time);
                        if (t != null) setState(() => _time = t);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Все участники группы увидят задание, а в чате появится уведомление '
                'с предложением добавить его в дедлайны.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryLight),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            widget.onSubmit(CreateGroupHomeworkEvent(
              title: _title.text.trim(),
              subjectTitle: _subject,
              description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
              dueDate: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
            ));
            Navigator.pop(context);
          },
          child: const Text('Опубликовать'),
        ),
      ],
    );
  }
}
