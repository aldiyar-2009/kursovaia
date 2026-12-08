import 'package:flutter/material.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/sync_status_badge.dart';
import '../deadlines/deadlines_screen.dart';
import 'college_assignments_view.dart';

/// «Задания»: личные дедлайны (любые категории) и задания колледжа из SmartNation.
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Задания'),
          actions: const [SyncStatusBadge(), ProfileAction()],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Мои дедлайны'),
              Tab(text: 'Колледж'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            DeadlinesScreen(embedded: true),
            CollegeAssignmentsView(),
          ],
        ),
      ),
    );
  }
}
