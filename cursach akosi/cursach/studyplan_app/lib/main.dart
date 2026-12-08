import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show databaseFactoryFfi, sqfliteFfiInit;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'bloc/auth/auth_bloc.dart';
import 'bloc/auth/auth_event.dart';
import 'bloc/college/college_bloc.dart';
import 'bloc/deadline/deadline_bloc.dart';
import 'bloc/events/events_bloc.dart';
import 'bloc/group/group_bloc.dart';
import 'bloc/schedule/schedule_bloc.dart';
import 'bloc/sync/sync_bloc.dart';
import 'core/database/cache_store.dart';
import 'core/database/database_helper.dart';
import 'core/network/api_client.dart';
import 'core/notifications/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/college_repository.dart';
import 'data/repositories/deadline_repository.dart';
import 'data/repositories/events_repository.dart';
import 'data/repositories/group_repository.dart';
import 'data/repositories/schedule_repository.dart';
import 'data/repositories/sync_repository.dart';
import 'presentation/screens/main_shell_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru');

  // В браузере обычного sqflite нет — используем SQLite на WebAssembly (данные лежат в IndexedDB).
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux) {
    // На Windows/Linux плагина sqflite нет — SQLite через FFI.
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Инициализация локальных уведомлений
  try {
    await NotificationService.instance.init();
    await NotificationService.instance.requestPermissions();
  } catch (_) {
    // В веб/десктоп сборках пропускаем без фатальных ошибок
  }

  // Общие синглтоны инфраструктуры
  final apiClient = ApiClient();
  final dbHelper = DatabaseHelper.instance;
  final cache = CacheStore(dbHelper: dbHelper);

  runApp(
    StudyPlanApp(
      authRepository: AuthRepository(dbHelper: dbHelper, apiClient: apiClient, cache: cache),
      scheduleRepository: ScheduleRepository(dbHelper: dbHelper),
      deadlineRepository: DeadlineRepository(dbHelper: dbHelper),
      syncRepository: SyncRepository(
        dbHelper: dbHelper,
        apiClient: apiClient,
        notificationService: NotificationService.instance,
      ),
      collegeRepository: CollegeRepository(apiClient: apiClient, cache: cache),
      eventsRepository: EventsRepository(apiClient: apiClient, cache: cache),
      groupRepository: GroupRepository(apiClient: apiClient, cache: cache),
    ),
  );
}

class StudyPlanApp extends StatelessWidget {
  final AuthRepository authRepository;
  final ScheduleRepository scheduleRepository;
  final DeadlineRepository deadlineRepository;
  final SyncRepository syncRepository;
  final CollegeRepository collegeRepository;
  final EventsRepository eventsRepository;
  final GroupRepository groupRepository;

  const StudyPlanApp({
    super.key,
    required this.authRepository,
    required this.scheduleRepository,
    required this.deadlineRepository,
    required this.syncRepository,
    required this.collegeRepository,
    required this.eventsRepository,
    required this.groupRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: authRepository),
        RepositoryProvider.value(value: scheduleRepository),
        RepositoryProvider.value(value: deadlineRepository),
        RepositoryProvider.value(value: syncRepository),
        RepositoryProvider.value(value: collegeRepository),
        RepositoryProvider.value(value: eventsRepository),
        RepositoryProvider.value(value: groupRepository),
      ],
      child: MultiBlocProvider(
        providers: [
          // Данные загружаются после входа (см. AppRoot).
          BlocProvider(create: (ctx) => AuthBloc(authRepository: authRepository)..add(CheckAuthEvent())),
          BlocProvider(
            create: (ctx) => ScheduleBloc(
              scheduleRepository: scheduleRepository,
              authRepository: authRepository,
            ),
          ),
          BlocProvider(
            create: (ctx) => DeadlineBloc(
              deadlineRepository: deadlineRepository,
              authRepository: authRepository,
            ),
          ),
          BlocProvider(
            create: (ctx) => SyncBloc(
              syncRepository: syncRepository,
              authRepository: authRepository,
              groupRepository: groupRepository,
            ),
          ),
          BlocProvider(create: (ctx) => CollegeBloc(repository: collegeRepository)),
          BlocProvider(create: (ctx) => EventsBloc(repository: eventsRepository)),
          BlocProvider(create: (ctx) => GroupBloc(repository: groupRepository)),
        ],
        child: MaterialApp(
          title: 'StudyPlan',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.light,
          // Русские календарь, часы и подписи стандартных диалогов.
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const AppRoot(),
        ),
      ),
    );
  }
}
