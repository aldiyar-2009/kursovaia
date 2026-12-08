import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Локальные уведомления есть только на Android, iOS и macOS (в браузере и на Windows — нет).
bool get _unsupported =>
    kIsWeb ||
    !const [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS].contains(defaultTargetPlatform);

class NotificationService {
  static final NotificationService instance = NotificationService._init();
  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  NotificationService._init();

  Future<void> init() async {
    if (_unsupported || _isInitialized) return;
    tzdata.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        // Обработка нажатия на уведомление
      },
    );

    _isInitialized = true;
  }

  Future<void> requestPermissions() async {
    if (_unsupported) return;
    final androidImpl = _notificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.requestNotificationsPermission();
    }
  }

  /// Запланировать уведомления для дедлайна: за 24 часа и за 1 час
  Future<void> scheduleDeadlineReminders({
    required String deadlineId,
    required String title,
    required DateTime dueDate,
  }) async {
    if (_unsupported) return;
    await init();

    final now = DateTime.now();
    final idHash = deadlineId.hashCode;

    // 1. Уведомление за 24 часа
    final rem24h = dueDate.subtract(const Duration(hours: 24));
    if (rem24h.isAfter(now)) {
      // Идентификатор уведомления 24h: idHash * 2
      _schedule(
        id: (idHash * 2).abs() % 1000000,
        title: 'Скоро дедлайн: $title',
        body: 'Осталось 24 часа до сдачи!',
        scheduledDate: rem24h,
      );
    }

    // 2. Уведомление за 1 час
    final rem1h = dueDate.subtract(const Duration(hours: 1));
    if (rem1h.isAfter(now)) {
      // Идентификатор уведомления 1h: idHash * 2 + 1
      _schedule(
        id: ((idHash * 2) + 1).abs() % 1000000,
        title: 'Срочный дедлайн: $title',
        body: 'Остался всего 1 час до срока сдачи!',
        scheduledDate: rem1h,
      );
    }
  }

  /// Отменить уведомления для дедлайна (при выполнении или удалении)
  Future<void> cancelDeadlineReminders(String deadlineId) async {
    if (_unsupported) return;
    await init();
    final idHash = deadlineId.hashCode;
    await _notificationsPlugin.cancel((idHash * 2).abs() % 1000000);
    await _notificationsPlugin.cancel(((idHash * 2) + 1).abs() % 1000000);
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'deadlines_channel',
      'Дедлайны и напоминания',
      channelDescription: 'Уведомления о приближающихся дедлайнах StudyPlan',
      importance: Importance.high,
      priority: Priority.high,
    );

    const platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    // Планирование через AlarmManager: уведомление придёт, даже если приложение закрыто.
    // Время передаём в UTC — это точный момент, часовой пояс устройства не важен.
    try {
      if (!scheduledDate.isAfter(DateTime.now())) return;
      await _notificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(scheduledDate.toUtc(), tz.UTC),
        platformDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      // Игнорируем ошибки планирования на неподдерживаемых платформах (например Desktop/Web)
    }
  }

  /// Показать мгновенное уведомление (например о новом ДЗ в группе)
  Future<void> showNotification({
    required String title,
    required String body,
    bool important = false,
  }) async {
    if (_unsupported) return;
    await init();
    final androidDetails = important
        ? const AndroidNotificationDetails(
            'group_channel',
            'Группа',
            channelDescription: 'Новые домашние задания от одногруппников',
            importance: Importance.high,
            priority: Priority.high,
          )
        : const AndroidNotificationDetails(
            'sync_channel',
            'Синхронизация',
            importance: Importance.low,
            priority: Priority.low,
          );
    final platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(),
    );
    try {
      await _notificationsPlugin.show(
        DateTime.now().millisecondsSinceEpoch % 100000,
        title,
        body,
        platformDetails,
      );
    } catch (_) {}
  }
}
