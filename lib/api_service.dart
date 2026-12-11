import 'dart:convert';
import 'package:dio/dio.dart';
import 'config.dart';
import 'models.dart';

enum ErrorKind { offline, timeout, server }

class AppError implements Exception {
  AppError(this.kind, this.message);
  final ErrorKind kind;
  final String message;
  @override
  String toString() => message;
}

class ApiService {
  ApiService(String userId)
      : _dio = Dio(BaseOptions(
          baseUrl: kBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 60),
          headers: {'x-user-id': userId},
        ));
  final Dio _dio;

  AppError _map(Object e) {
    if (e is AppError) return e;
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return AppError(ErrorKind.timeout, 'Превышено время ожидания ответа сервера');
        case DioExceptionType.connectionError:
          return AppError(ErrorKind.offline, 'Нет подключения к интернету или серверу');
        case DioExceptionType.badResponse:
          final code = e.response?.statusCode;
          if (code == 429) return AppError(ErrorKind.server, 'Слишком много запросов. Подождите минуту.');
          if (code == 400) return AppError(ErrorKind.server, 'Некорректный запрос');
          if (code == 401) return AppError(ErrorKind.server, 'Неверный ключ доступа');
          return AppError(ErrorKind.server, 'Ошибка сервера ($code). Попробуйте позже.');
        default:
          return AppError(ErrorKind.server, 'Не удалось выполнить запрос');
      }
    }
    return AppError(ErrorKind.server, 'Неизвестная ошибка');
  }

  /// Streaming-ответ (SSE): возвращает фрагменты текста по мере поступления.
  Stream<String> streamChat({required String message, required String conversationId, required String role}) async* {
    try {
      final res = await _dio.post<ResponseBody>(
        '/api/chat/stream',
        data: {'message': message, 'conversationId': conversationId, 'role': role},
        options: Options(responseType: ResponseType.stream, headers: {'Accept': 'text/event-stream'}),
      );
      final lines = res.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data: ')) continue;
        final j = jsonDecode(line.substring(6)) as Map<String, dynamic>;
        if (j['error'] != null) throw AppError(ErrorKind.server, j['error'].toString());
        if (j['delta'] != null) yield j['delta'] as String;
        if (j['done'] == true) return;
      }
    } catch (e) {
      throw _map(e);
    }
  }

  Future<List<ConversationSummary>> fetchConversations() async {
    try {
      final r = await _dio.get('/api/conversations');
      return (r.data['conversations'] as List).map((e) => ConversationSummary.fromJson(e)).toList();
    } catch (e) {
      throw _map(e);
    }
  }

  Future<({String role, List<ChatMessage> messages})> fetchConversation(String id) async {
    try {
      final r = await _dio.get('/api/conversations/$id');
      return (
        role: r.data['role'] as String,
        messages: (r.data['messages'] as List).map((e) => ChatMessage.fromJson(e)).toList(),
      );
    } catch (e) {
      throw _map(e);
    }
  }

  Future<void> deleteConversation(String id) async {
    try {
      await _dio.delete('/api/conversations/$id');
    } catch (e) {
      throw _map(e);
    }
  }

  Future<Map<String, dynamic>> fetchStats(String adminKey) async {
    try {
      final r = await _dio.get('/api/admin/stats', options: Options(headers: {'x-admin-key': adminKey}));
      return Map<String, dynamic>.from(r.data);
    } catch (e) {
      throw _map(e);
    }
  }
}
