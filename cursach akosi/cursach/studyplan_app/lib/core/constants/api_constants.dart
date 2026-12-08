import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

class ApiConstants {
  // Для Android эмулятора локальный хост ПК доступен как 10.0.2.2.
  // Для физического устройства укажите IP адрес вашего компьютера в локальной сети (например, http://192.168.1.100:3001).
  // Для Windows / Web приложения используется http://localhost:3001.
  static String baseUrl = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:3001'
      : 'http://localhost:3001';

  static const String healthEndpoint = '/api/health';
  static const String smartnationLoginEndpoint = '/api/auth/smartnation';
  static const String meEndpoint = '/api/auth/me';
  static const String snapshotEndpoint = '/api/smartnation/snapshot';
  static const String snapshotRefreshEndpoint = '/api/smartnation/refresh';
  static const String timetableEndpoint = '/api/timetable';
  static const String eventsEndpoint = '/api/events';
  static const String groupsEndpoint = '/api/groups';
  static const String joinGroupEndpoint = '/api/groups/join';
  static const String leaveGroupEndpoint = '/api/groups/leave';
  static const String myGroupEndpoint = '/api/groups/me';
  static const String syncEndpoint = '/api/sync';
}
