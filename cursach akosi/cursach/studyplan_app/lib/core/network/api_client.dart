import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final dynamic details;

  ApiException(this.statusCode, this.message, [this.details]);

  /// Нет связи с сервером (офлайн, таймаут) — показываем сохранённые данные.
  bool get isNetworkError => statusCode == 503;

  @override
  String toString() => message;
}

class ApiClient {
  final http.Client _client = http.Client();
  String? _token;

  void setToken(String? token) {
    _token = token;
  }

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{
      if (json) 'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
    };
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Uri _uri(String path) => Uri.parse('${ApiConstants.baseUrl}$path');

  Future<bool> checkHealth() async {
    try {
      final res = await _client.get(_uri(ApiConstants.healthEndpoint)).timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Общая обёртка: сетевые ошибки превращаем в ApiException(503).
  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      final res = await request().timeout(timeout);
      return _handleResponse(res);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(503, 'Нет соединения с сервером');
    }
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body, {Duration? timeout}) {
    return _send(
      () => _client.post(_uri(path), headers: _headers(), body: jsonEncode(body)),
      timeout: timeout ?? const Duration(seconds: 15),
    );
  }

  Future<Map<String, dynamic>> get(String path, {Duration? timeout}) {
    return _send(
      () => _client.get(_uri(path), headers: _headers()),
      timeout: timeout ?? const Duration(seconds: 15),
    );
  }

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) {
    return _send(() => _client.patch(_uri(path), headers: _headers(), body: jsonEncode(body)));
  }

  Future<Map<String, dynamic>> delete(String path) {
    return _send(() => _client.delete(_uri(path), headers: _headers()));
  }

  /// Загрузка файла (multipart/form-data, поле [field]).
  Future<Map<String, dynamic>> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    String field = 'file',
  }) {
    return _send(() async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(json: false))
        ..files.add(http.MultipartFile.fromBytes(field, bytes, filename: fileName));
      return http.Response.fromStream(await _client.send(request));
    }, timeout: const Duration(minutes: 2));
  }

  /// Скачать файл целиком в память.
  Future<Uint8List> download(String path) async {
    try {
      final res = await _client.get(_uri(path), headers: _headers()).timeout(const Duration(minutes: 2));
      if (res.statusCode == 200) return res.bodyBytes;
      _handleResponse(res);
      throw ApiException(res.statusCode, 'Не удалось скачать файл');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(503, 'Нет соединения с сервером');
    }
  }

  Map<String, dynamic> _handleResponse(http.Response res) {
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      decoded = null;
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded};
    }

    // Сервер отвечает { error, details? }
    String message = 'Ошибка сервера (${res.statusCode})';
    if (decoded is Map) {
      message = (decoded['error'] ?? decoded['message'] ?? message).toString();
    }
    final details = decoded is Map ? (decoded['details'] ?? decoded['errors']) : null;
    throw ApiException(res.statusCode, message, details);
  }
}
