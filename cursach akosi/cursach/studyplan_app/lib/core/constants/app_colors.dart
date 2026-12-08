import 'package:flutter/material.dart';

class AppColors {
  // Новая современная палитра: Глубокий океанический бирюзовый (Teal) + Теплый янтарный акцент (Amber)
  static const Color primary = Color(0xFF0F766E); // Deep Teal
  static const Color primaryLight = Color(0xFF14B8A6); // Teal 500
  static const Color primaryDark = Color(0xFF115E59); // Teal 800
  static const Color primaryContainer = Color(0xFFCCFBF1); // Teal 100

  static const Color accent = Color(0xFFD97706); // Warm Amber
  static const Color accentLight = Color(0xFFFBBF24); // Amber 400
  static const Color accentContainer = Color(0xFFFEF3C7); // Amber 100

  // Фон и карточки
  static const Color backgroundLight = Color(0xFFF8FAFC); // Slate 50
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color dividerLight = Color(0xFFE2E8F0); // Slate 200

  static const Color backgroundDark = Color(0xFF0F172A); // Slate 900
  static const Color surfaceDark = Color(0xFF1E293B); // Slate 800
  static const Color cardDark = Color(0xFF1E293B);
  static const Color dividerDark = Color(0xFF334155); // Slate 700

  // Текстовые цвета
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF64748B);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFF94A3B8);

  // Приоритеты дедлайнов
  static const Color priorityLow = Color(0xFF3B82F6); // Blue
  static const Color priorityMedium = Color(0xFFF59E0B); // Amber
  static const Color priorityHigh = Color(0xFFEF4444); // Red/Rose

  // Статусы
  static const Color statusInProgress = Color(0xFF3B82F6);
  static const Color statusCompleted = Color(0xFF10B981); // Emerald
  static const Color statusFailed = Color(0xFFEF4444); // Rose

  // Статусы синхронизации
  static const Color syncSynced = Color(0xFF10B981);
  static const Color syncPending = Color(0xFFF59E0B);
  static const Color syncError = Color(0xFFEF4444);

  // Палитра для цветов предметов (Subjects)
  static const List<String> subjectColorPalette = [
    '#0F766E', // Teal (Основной)
    '#0284C7', // Sky Blue
    '#6366F1', // Indigo
    '#8B5CF6', // Violet
    '#EC4899', // Pink
    '#F43F5E', // Rose
    '#D97706', // Amber
    '#059669', // Emerald
    '#475569', // Slate
  ];

  static Color parseHex(String? hexString, {Color defaultColor = primary}) {
    if (hexString == null || hexString.isEmpty) return defaultColor;
    final buffer = StringBuffer();
    if (hexString.length == 6 || hexString.length == 7) buffer.write('ff');
    buffer.write(hexString.replaceFirst('#', ''));
    try {
      return Color(int.parse(buffer.toString(), radix: 16));
    } catch (_) {
      return defaultColor;
    }
  }

  static String toHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  }
}
