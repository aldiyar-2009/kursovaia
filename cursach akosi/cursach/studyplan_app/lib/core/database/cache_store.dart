import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';

/// Запись кэша: данные + время, когда они были получены с сервера.
class CachedValue<T> {
  final T value;
  final DateTime updatedAt;
  const CachedValue(this.value, this.updatedAt);
}

/// Ключ-значение поверх таблицы cache (JSON). Используется для офлайн-режима:
/// сначала пробуем сервер, при ошибке сети — показываем сохранённое.
class CacheStore {
  final DatabaseHelper _dbHelper;

  CacheStore({DatabaseHelper? dbHelper}) : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<void> put(String key, Object? value) async {
    final db = await _dbHelper.database;
    await db.insert(
      'cache',
      {'key': key, 'value': jsonEncode(value), 'updated_at': DateTime.now().toUtc().toIso8601String()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<CachedValue<dynamic>?> get(String key) async {
    final db = await _dbHelper.database;
    final rows = await db.query('cache', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return CachedValue(
      jsonDecode(rows.first['value'] as String),
      DateTime.parse(rows.first['updated_at'] as String),
    );
  }

  Future<void> remove(String key) async {
    final db = await _dbHelper.database;
    await db.delete('cache', where: 'key = ?', whereArgs: [key]);
  }

  /// Удалить все ключи с префиксом (например, 'group:' при выходе из группы).
  Future<void> removePrefix(String prefix) async {
    final db = await _dbHelper.database;
    await db.delete('cache', where: 'key LIKE ?', whereArgs: ['$prefix%']);
  }
}
