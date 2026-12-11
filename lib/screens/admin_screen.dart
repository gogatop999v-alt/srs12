import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../chat_provider.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key, required this.adminKey});
  final String adminKey;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ChatProvider>().api;
    return Scaffold(
      appBar: AppBar(title: const Text('Статистика')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: api.fetchStats(adminKey),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          final s = snap.data!;
          final perUser = Map<String, dynamic>.from(s['messagesPerUser'] ?? {});
          Widget tile(String t, Object v, IconData i) => Card(child: ListTile(leading: Icon(i), title: Text(t), trailing: Text('$v', style: Theme.of(context).textTheme.titleLarge)));
          return ListView(padding: const EdgeInsets.all(12), children: [
            tile('Запросов к AI', s['requests'], Icons.bolt),
            tile('Ошибок', s['errors'], Icons.error_outline),
            tile('Диалогов', s['conversations'], Icons.chat),
            tile('Активных пользователей', s['activeUsers'], Icons.people_outline),
            tile('Токенов (вход / выход)', '${s['promptTokens']} / ${s['completionTokens']}', Icons.token),
            tile('Расходы на API', '\$${s['costUsd']}', Icons.attach_money),
            const Padding(padding: EdgeInsets.fromLTRB(8, 16, 8, 4), child: Text('Сообщений по пользователям')),
            ...perUser.entries.map((e) => ListTile(dense: true, title: Text(e.key), trailing: Text('${e.value}'))),
          ]);
        },
      ),
    );
  }
}
