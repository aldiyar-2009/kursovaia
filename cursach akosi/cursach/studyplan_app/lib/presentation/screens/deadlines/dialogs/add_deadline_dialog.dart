import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/storage/file_storage_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/attachment_model.dart';
import '../../../../data/models/deadline_model.dart';
import '../../../../data/models/subject_model.dart';
import '../widgets/deadline_card.dart' show categoryIcon;

class AddDeadlineDialog extends StatefulWidget {
  final List<SubjectModel> subjects;
  final Function({
    required String title,
    String? description,
    String? subjectId,
    required DateTime dueDate,
    required int priority,
    required String category,
    required List<AttachmentModel> attachments,
  }) onDeadlineCreated;

  const AddDeadlineDialog({
    super.key,
    required this.subjects,
    required this.onDeadlineCreated,
  });

  @override
  State<AddDeadlineDialog> createState() => _AddDeadlineDialogState();
}

class _AddDeadlineDialogState extends State<AddDeadlineDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final FileStorageService _storageService = FileStorageService();

  String? _selectedSubjectId;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _selectedTime = const TimeOfDay(hour: 23, minute: 59);
  int _priority = 2; // 1 Low, 2 Medium, 3 High
  String _category = DeadlineCategory.study;
  final List<AttachmentModel> _pickedAttachments = [];
  bool _isPickingFile = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _pickLocalFile() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вложения доступны в мобильной версии (в браузере нет папки приложения)')),
      );
      return;
    }
    setState(() => _isPickingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: false);
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.path != null) {
          final relativePath = await _storageService.saveLocalFile(
            sourceFilePath: file.path!,
            fileName: file.name,
          );
          final fileType = FileStorageService.detectFileType(file.name);

          setState(() {
            _pickedAttachments.add(
              AttachmentModel(
                id: '',
                fileName: file.name,
                relativePath: relativePath,
                fileType: fileType,
                createdAt: DateTime.now(),
              ),
            );
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка выбора файла: $e')),
      );
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      final dueDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      widget.onDeadlineCreated(
        title: _titleController.text.trim(),
        description: _descController.text.trim().isEmpty ? null : _descController.text.trim(),
        subjectId: _selectedSubjectId,
        dueDate: dueDateTime,
        priority: _priority,
        category: _category,
        attachments: _pickedAttachments,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Новый дедлайн', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Название задачи
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Название дедлайна *',
                  hintText: 'например: Модуль 3 на Coursera',
                  prefixIcon: Icon(Icons.task_alt),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Введите название задачи';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // Описание
              TextFormField(
                controller: _descController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Описание или требования',
                  hintText: 'Требуется сдать в системе или на паре',
                  prefixIcon: Icon(Icons.notes),
                ),
              ),
              const SizedBox(height: 14),

              // Выбор предмета
              DropdownButtonFormField<String?>(
                initialValue: _selectedSubjectId,
                decoration: const InputDecoration(
                  labelText: 'Предмет (опционально)',
                  prefixIcon: Icon(Icons.book_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Без предмета (Личное / To-Do)'),
                  ),
                  ...widget.subjects.map((s) {
                    return DropdownMenuItem<String?>(
                      value: s.id,
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppColors.parseHex(s.colorHex),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(s.title, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    );
                  }),
                ],
                onChanged: (val) => setState(() => _selectedSubjectId = val),
              ),
              const SizedBox(height: 14),

              // Дата и время сдачи
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(AppDateUtils.formatDate(_selectedDate)),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.access_time, size: 16),
                      label: Text(
                        '${_selectedTime.hour.toString().padLeft(2, '0')}:${_selectedTime.minute.toString().padLeft(2, '0')}',
                      ),
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Приоритет
              const Text('Приоритет:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('Низкий')),
                  ButtonSegment(value: 2, label: Text('Средний')),
                  ButtonSegment(value: 3, label: Text('Высокий')),
                ],
                selected: {_priority},
                onSelectionChanged: (set) => setState(() => _priority = set.first),
              ),
              const SizedBox(height: 14),

              // Категория: учёба, сторонние курсы, личные дела, проекты…
              const Text('Категория:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in DeadlineCategory.all.where((c) => c != DeadlineCategory.homework))
                    ChoiceChip(
                      avatar: Icon(categoryIcon(c), size: 16),
                      label: Text(DeadlineCategory.label(c)),
                      selected: _category == c,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Прикрепление локальных файлов
              const Text('Локальные вложения (PDF, сканы, фото):',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              if (_pickedAttachments.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _pickedAttachments.map((att) {
                    return Chip(
                      label: Text(att.fileName, style: const TextStyle(fontSize: 12)),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () => setState(() => _pickedAttachments.remove(att)),
                    );
                  }).toList(),
                ),
              OutlinedButton.icon(
                onPressed: _isPickingFile ? null : _pickLocalFile,
                icon: _isPickingFile
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.attach_file, size: 18),
                label: const Text('Прикрепить файл'),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Создать'),
        ),
      ],
    );
  }
}
