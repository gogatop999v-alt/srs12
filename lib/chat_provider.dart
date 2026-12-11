import 'package:flutter/foundation.dart';
import 'api_service.dart';
import 'models.dart';

enum UiStatus { empty, loading, success, error, offline, timeout }

class ChatProvider extends ChangeNotifier {
  ChatProvider(this.api) {
    _resetId();
  }
  final ApiService api;

  final List<ChatMessage> messages = [];
  List<ConversationSummary> history = [];
  bool historyLoading = false;
  String historyError = '';

  String conversationId = '';
  String role = 'assistant';
  bool isSending = false;
  String errorMessage = '';
  UiStatus status = UiStatus.empty;

  void _resetId() => conversationId = 'conv_${DateTime.now().millisecondsSinceEpoch}';

  void setRole(String r) {
    if (messages.isEmpty) {
      role = r;
      notifyListeners();
    }
  }

  void startNewChat() {
    if (isSending) return;
    messages.clear();
    role = 'assistant';
    errorMessage = '';
    status = UiStatus.empty;
    _resetId();
    notifyListeners();
  }

  Future<void> openConversation(String id) async {
    if (isSending) return;
    status = UiStatus.loading;
    messages.clear();
    notifyListeners();
    try {
      final c = await api.fetchConversation(id);
      conversationId = id;
      role = c.role;
      messages.addAll(c.messages);
      status = messages.isEmpty ? UiStatus.empty : UiStatus.success;
      errorMessage = '';
    } on AppError catch (e) {
      _setError(e);
    }
    notifyListeners();
  }

  /// Возвращает false, если отправка не началась (пустой текст / уже идёт запрос).
  Future<bool> send(String text) async {
    text = text.trim();
    if (text.isEmpty || isSending) return false;
    final userMsg = ChatMessage(role: 'user', content: text);
    messages.add(userMsg);
    await _run(userMsg);
    return true;
  }

  Future<void> retry() async {
    if (isSending) return;
    final idx = messages.lastIndexWhere((m) => m.failed);
    if (idx == -1) return;
    await _run(messages[idx]);
  }

  Future<void> _run(ChatMessage userMsg) async {
    final ai = ChatMessage(role: 'assistant', content: '');
    messages.add(ai);
    isSending = true;
    userMsg.failed = false;
    errorMessage = '';
    status = UiStatus.loading;
    notifyListeners();
    try {
      await for (final d in api.streamChat(message: userMsg.content, conversationId: conversationId, role: role)) {
        ai.content += d;
        notifyListeners();
      }
      if (ai.content.isEmpty) throw AppError(ErrorKind.server, 'Пустой ответ от AI');
      status = UiStatus.success;
    } on AppError catch (e) {
      messages.remove(ai);
      userMsg.failed = true; // сообщение сохраняется, можно повторить
      _setError(e);
    } finally {
      isSending = false;
      notifyListeners();
    }
  }

  void _setError(AppError e) {
    errorMessage = e.message;
    status = switch (e.kind) {
      ErrorKind.offline => UiStatus.offline,
      ErrorKind.timeout => UiStatus.timeout,
      ErrorKind.server => UiStatus.error,
    };
  }

  Future<void> loadHistory() async {
    historyLoading = true;
    historyError = '';
    notifyListeners();
    try {
      history = await api.fetchConversations();
    } on AppError catch (e) {
      historyError = e.message;
    }
    historyLoading = false;
    notifyListeners();
  }

  Future<void> deleteConversation(String id) async {
    try {
      await api.deleteConversation(id);
      history.removeWhere((c) => c.id == id);
      if (id == conversationId) startNewChat();
    } on AppError catch (e) {
      historyError = e.message;
    }
    notifyListeners();
  }
}
