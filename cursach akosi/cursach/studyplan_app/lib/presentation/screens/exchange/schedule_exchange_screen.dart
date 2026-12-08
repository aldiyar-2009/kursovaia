import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../bloc/auth/auth_bloc.dart';
import '../../../bloc/schedule/schedule_bloc.dart';
import '../../../bloc/schedule/schedule_event.dart';
import '../../../bloc/schedule/schedule_state.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/services/schedule_exchange_service.dart';

class ScheduleExchangeScreen extends StatefulWidget {
  const ScheduleExchangeScreen({super.key});

  @override
  State<ScheduleExchangeScreen> createState() => _ScheduleExchangeScreenState();
}

class _ScheduleExchangeScreenState extends State<ScheduleExchangeScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScheduleExchangeService _exchangeService = ScheduleExchangeService();

  String _exportedJson = '';
  bool _isExporting = false;

  final _importJsonController = TextEditingController();
  DateTime _validFrom = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _generateExport();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _importJsonController.dispose();
    super.dispose();
  }

  Future<void> _generateExport() async {
    setState(() => _isExporting = true);
    final group = context.read<AuthBloc>().state.group;
    final jsonStr = await _exchangeService.exportScheduleToJson(groupName: group?.name);
    if (!mounted) return;
    setState(() {
      _exportedJson = jsonStr;
      _isExporting = false;
    });
  }

  Future<void> _loadSampleJson() async {
    try {
      final sample = await rootBundle.loadString('assets/sample_schedule.json');
      if (!mounted) return;
      setState(() => _importJsonController.text = sample);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Демонстрационное расписание загружено в поле')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить образец: $e')),
      );
    }
  }

  void _submitImport() {
    final text = _importJsonController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вставьте JSON расписания')),
      );
      return;
    }

    final validFromStr = _validFrom.toIso8601String().split('T').first;
    context.read<ScheduleBloc>().add(
          ImportScheduleEvent(
            jsonContent: text,
            validFrom: validFromStr,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Импорт / Экспорт JSON'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'Экспорт'),
            Tab(text: 'Импорт'),
          ],
        ),
      ),
      body: BlocListener<ScheduleBloc, ScheduleState>(
        listener: (context, state) {
          if (state.successMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.successMessage!), backgroundColor: AppColors.primary),
            );
            Navigator.pop(context);
          }
        },
        child: TabBarView(
          controller: _tabController,
          children: [
            // Вкладка: Экспорт
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Экспорт расписания для группы',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Любой участник может экспортировать свои занятия и предметы в файл schedule.json и передать одногруппникам.',
                    style: TextStyle(color: AppColors.textSecondaryLight, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _isExporting
                          ? const Center(child: CircularProgressIndicator(color: Colors.white))
                          : SingleChildScrollView(
                              child: Text(
                                _exportedJson,
                                style: const TextStyle(
                                  color: Colors.lightGreenAccent,
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _exportedJson));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('JSON расписания скопирован в буфер!')),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Копировать JSON в буфер'),
                  ),
                ],
              ),
            ),

            // Вкладка: Импорт
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Импорт расписания из JSON',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Импорт расписания, которым поделился одногруппник. Новые пары вступают в силу с указанной даты (valid_from).',
                    style: TextStyle(color: AppColors.textSecondaryLight, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _loadSampleJson,
                        icon: const Icon(Icons.file_open_outlined, size: 18),
                        label: const Text('Загрузить демо-образец'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _importJsonController,
                    maxLines: 8,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    decoration: const InputDecoration(
                      labelText: 'Вставьте JSON структуру расписания',
                      hintText: '{\n  "version": "1.0",\n  "subjects": [...],\n  "lessons": [...]\n}',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('Дата вступления в силу:', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 10),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _validFrom,
                            firstDate: DateTime(2025),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            setState(() => _validFrom = picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text('${_validFrom.day}.${_validFrom.month}.${_validFrom.year}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _submitImport,
                    icon: const Icon(Icons.download_done),
                    label: const Text('Импортировать в базу данных'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
