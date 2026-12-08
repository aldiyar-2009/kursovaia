import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/subject_model.dart';
import 'add_subject_dialog.dart';

class AddLessonDialog extends StatefulWidget {
  final List<SubjectModel> subjects;
  final int defaultDayOfWeek;
  final Function(SubjectModel subject) onAddSubjectRequest;
  final Function({
    required String subjectId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    String? classroom,
    required String lessonType,
    required String validFrom,
  }) onLessonCreated;

  const AddLessonDialog({
    super.key,
    required this.subjects,
    required this.defaultDayOfWeek,
    required this.onAddSubjectRequest,
    required this.onLessonCreated,
  });

  @override
  State<AddLessonDialog> createState() => _AddLessonDialogState();
}

class _AddLessonDialogState extends State<AddLessonDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedSubjectId;
  late int _selectedDay;
  final _classroomController = TextEditingController();

  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 30);
  String _lessonType = 'lecture'; // lecture, practice, lab

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.defaultDayOfWeek;
    if (widget.subjects.isNotEmpty) {
      _selectedSubjectId = widget.subjects.first.id;
    }
  }

  @override
  void dispose() {
    _classroomController.dispose();
    super.dispose();
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final h = tod.hour.toString().padLeft(2, '0');
    final m = tod.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked != null) {
      setState(() {
        _startTime = picked;
        // Автоматически ставим окончание через 1.5 часа (стандартная пара)
        final endMinutes = picked.hour * 60 + picked.minute + 90;
        _endTime = TimeOfDay(hour: (endMinutes ~/ 60) % 24, minute: endMinutes % 60);
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (picked != null) {
      setState(() => _endTime = picked);
    }
  }

  void _submit() {
    if (_selectedSubjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала добавьте и выберите предмет')),
      );
      return;
    }

    if (_formKey.currentState!.validate()) {
      widget.onLessonCreated(
        subjectId: _selectedSubjectId!,
        dayOfWeek: _selectedDay,
        startTime: _formatTimeOfDay(_startTime),
        endTime: _formatTimeOfDay(_endTime),
        classroom: _classroomController.text.trim().isEmpty ? null : _classroomController.text.trim(),
        lessonType: _lessonType,
        validFrom: DateTime.now().toIso8601String().split('T').first,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Добавить пару', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Выбор предмета
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedSubjectId,
                      decoration: const InputDecoration(
                        labelText: 'Предмет *',
                        prefixIcon: Icon(Icons.book_outlined),
                      ),
                      items: widget.subjects.map((s) {
                        return DropdownMenuItem(
                          value: s.id,
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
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
                      }).toList(),
                      onChanged: (val) => setState(() => _selectedSubjectId = val),
                      validator: (val) => val == null ? 'Выберите предмет' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.add),
                    tooltip: 'Новый предмет',
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AddSubjectDialog(
                          onSubjectCreated: (title, teacher, hex) {
                            widget.onAddSubjectRequest(
                              SubjectModel(
                                id: '',
                                userId: '',
                                title: title,
                                teacherName: teacher,
                                colorHex: hex,
                                updatedAt: DateTime.now(),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // День недели
              DropdownButtonFormField<int>(
                initialValue: _selectedDay,
                decoration: const InputDecoration(
                  labelText: 'День недели *',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
                items: List.generate(7, (index) {
                  final dayIndex = index + 1;
                  return DropdownMenuItem(
                    value: dayIndex,
                    child: Text(AppDateUtils.getDayNameFull(dayIndex)),
                  );
                }),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedDay = val);
                },
              ),
              const SizedBox(height: 16),

              // Время начала и окончания
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickStartTime,
                      icon: const Icon(Icons.access_time, size: 18),
                      label: Text('Начало: ${_formatTimeOfDay(_startTime)}'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickEndTime,
                      icon: const Icon(Icons.access_time_filled, size: 18),
                      label: Text('Конец: ${_formatTimeOfDay(_endTime)}'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Аудитория
              TextFormField(
                controller: _classroomController,
                decoration: const InputDecoration(
                  labelText: 'Аудитория / кабинет',
                  hintText: 'например: 412 или Лаб. 3',
                  prefixIcon: Icon(Icons.room_outlined),
                ),
              ),
              const SizedBox(height: 16),

              // Тип пары
              const Text('Тип занятия:', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'lecture', label: Text('Лекция')),
                  ButtonSegment(value: 'practice', label: Text('Практ.')),
                  ButtonSegment(value: 'lab', label: Text('Лаб.')),
                ],
                selected: {_lessonType},
                onSelectionChanged: (set) {
                  setState(() => _lessonType = set.first);
                },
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
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
