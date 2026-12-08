import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class FileStorageService {
  static const String attachmentsDirName = 'studyplan_attachments';

  Future<Directory> _getStorageDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDir.path, attachmentsDirName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Сохранить файл в изолированную директорию приложения
  /// Возвращает относительный путь
  Future<String> saveLocalFile({
    required String sourceFilePath,
    required String fileName,
  }) async {
    final storageDir = await _getStorageDirectory();
    final uniquePrefix = DateTime.now().millisecondsSinceEpoch;
    final sanitizedFileName = '${uniquePrefix}_${p.basename(fileName)}';
    final destinationPath = p.join(storageDir.path, sanitizedFileName);

    final sourceFile = File(sourceFilePath);
    await sourceFile.copy(destinationPath);

    return sanitizedFileName; // Сохраняем относительный путь
  }

  /// Получить абсолютный путь к файлу по относительному
  Future<String> getAbsolutePath(String relativePath) async {
    final storageDir = await _getStorageDirectory();
    return p.join(storageDir.path, relativePath);
  }

  /// Проверить существование файла
  Future<bool> fileExists(String relativePath) async {
    final fullPath = await getAbsolutePath(relativePath);
    return File(fullPath).exists();
  }

  /// Удалить локальный файл
  Future<void> deleteFile(String relativePath) async {
    final fullPath = await getAbsolutePath(relativePath);
    final file = File(fullPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Определить тип файла по расширению
  static String detectFileType(String fileName) {
    final ext = p.extension(fileName).toLowerCase().replaceAll('.', '');
    if (['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext)) return 'image';
    if (ext == 'pdf') return 'pdf';
    if (['doc', 'docx', 'txt', 'rtf'].contains(ext)) return 'doc';
    return 'other';
  }
}
