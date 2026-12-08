import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../bloc/auth/auth_bloc.dart';
import '../../bloc/auth/auth_state.dart';
import '../../bloc/college/college_bloc.dart';
import '../../bloc/college/college_event.dart';
import '../../bloc/college/college_state.dart';
import '../../bloc/deadline/deadline_bloc.dart';
import '../../bloc/deadline/deadline_event.dart';
import '../../bloc/events/events_bloc.dart';
import '../../bloc/group/group_bloc.dart';
import '../../bloc/schedule/schedule_bloc.dart';
import '../../bloc/schedule/schedule_event.dart';
import '../../bloc/sync/sync_bloc.dart';
import '../../bloc/sync/sync_event.dart';
import '../../core/constants/app_colors.dart';
import 'auth/smartnation_login_screen.dart';
import 'events/events_screen.dart';
import 'grades/grades_screen.dart';
import 'group/group_screen.dart';
import 'schedule/schedule_screen.dart';
import 'tasks/tasks_screen.dart';

/// Корень: без сессии — вход через SmartNation, после входа — основное приложение.
class AppRoot extends StatelessWidget {
  const AppRoot({super.key});

  /// После входа (или при запуске с сохранённой сессией) подтягиваем все данные.
  void _loadAll(BuildContext context) {
    context.read<ScheduleBloc>().add(const LoadScheduleEvent());
    context.read<DeadlineBloc>().add(const LoadDeadlinesEvent());
    context.read<CollegeBloc>().add(const LoadCollegeDataEvent());
    context.read<EventsBloc>().add(const LoadEventsEvent());
    context.read<GroupBloc>().add(const LoadGroupDataEvent());
    context.read<SyncBloc>().add(const TriggerSyncEvent(isSilent: true));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (prev, curr) =>
          prev.isAuthenticated != curr.isAuthenticated || prev.user?.groupId != curr.user?.groupId,
      listener: (context, state) {
        final wasAuthenticated = context.read<CollegeBloc>().state.status != CollegeStatus.initial;
        if (!state.isAuthenticated) {
          // Выход из аккаунта — очищаем данные.
          context.read<CollegeBloc>().add(const ClearCollegeDataEvent());
          context.read<GroupBloc>().add(const ClearGroupDataEvent());
          context.read<ScheduleBloc>().add(const LoadScheduleEvent());
          context.read<DeadlineBloc>().add(const LoadDeadlinesEvent());
        } else if (!wasAuthenticated) {
          _loadAll(context);
        } else {
          // Сменилась группа (вступил / покинул) — перезагружаем только данные группы.
          context.read<GroupBloc>().add(
                state.user?.groupId != null ? const LoadGroupDataEvent() : const ClearGroupDataEvent(),
              );
        }
      },
      buildWhen: (prev, curr) => prev.isAuthenticated != curr.isAuthenticated || prev.status != curr.status,
      builder: (context, state) {
        // Пока проверяется сохранённая сессия — индикатор, а не экран входа.
        if (state.status == AuthStatus.initial) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return state.isAuthenticated ? const MainShellScreen() : const SmartNationLoginScreen();
      },
    );
  }
}

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    ScheduleScreen(),
    TasksScreen(),
    GradesScreen(),
    EventsScreen(),
    GroupScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondaryLight,
        selectedFontSize: 12,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month_outlined),
            activeIcon: Icon(Icons.calendar_month),
            label: 'Расписание',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment_outlined),
            activeIcon: Icon(Icons.assignment),
            label: 'Задания',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.insights_outlined),
            activeIcon: Icon(Icons.insights),
            label: 'Оценки',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.celebration_outlined),
            activeIcon: Icon(Icons.celebration),
            label: 'События',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.groups_outlined),
            activeIcon: Icon(Icons.groups),
            label: 'Группа',
          ),
        ],
      ),
    );
  }
}
