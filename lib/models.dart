class ChatMessage {
  ChatMessage({required this.role, required this.content, DateTime? time, this.failed = false})
      : time = time ?? DateTime.now();
  final String role; // user | assistant
  String content;
  final DateTime time;
  bool failed;
  bool get isUser => role == 'user';

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        role: j['role'],
        content: j['content'],
        time: DateTime.tryParse(j['time'] ?? '')?.toLocal(),
      );
}

class ConversationSummary {
  ConversationSummary({required this.id, required this.title, required this.role, required this.createdAt, required this.count});
  final String id, title, role;
  final DateTime createdAt;
  final int count;

  factory ConversationSummary.fromJson(Map<String, dynamic> j) => ConversationSummary(
        id: j['id'],
        title: j['title'],
        role: j['role'],
        createdAt: DateTime.parse(j['createdAt']).toLocal(),
        count: j['messageCount'],
      );
}

const Map<String, String> kRoles = {
  'assistant': 'Помощник',
  'teacher': 'Преподаватель',
  'programmer': 'Программист',
  'translator': 'Переводчик',
  'consultant': 'Консультант',
};

String fmtTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String fmtDateTime(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}.${t.year} ${fmtTime(t)}';
