import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../chat_provider.dart';
import '../models.dart';
import 'admin_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ChatProvider>().loadHistory());
  }

  Future<void> _adminDialog() async {
    final c = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Панель администратора'),
        content: TextField(controller: c, obscureText: true, decoration: const InputDecoration(labelText: 'Ключ администратора')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Войти')),
        ],
      ),
    );
    if (key != null && key.isNotEmpty && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => AdminScreen(adminKey: key)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ChatProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('История диалогов'), actions: [
        IconButton(icon: const Icon(Icons.admin_panel_settings_outlined), tooltip: 'Администратор', onPressed: _adminDialog),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Новый чат'),
        onPressed: () {
          p.startNewChat();
          Navigator.pop(context);
        },
      ),
      body: RefreshIndicator(onRefresh: p.loadHistory, child: _content(p)),
    );
  }

  Widget _content(ChatProvider p) {
    if (p.historyLoading && p.history.isEmpty) return const Center(child: CircularProgressIndicator());
    if (p.historyError.isNotEmpty && p.history.isEmpty) {
      return ListView(children: [
        Padding(padding: const EdgeInsets.all(32), child: Column(children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 8),
          Text(p.historyError, textAlign: TextAlign.center),
          TextButton(onPressed: p.loadHistory, child: const Text('Повторить')),
        ])),
      ]);
    }
    if (p.history.isEmpty) {
      return ListView(children: const [Padding(padding: EdgeInsets.all(48), child: Center(child: Text('Диалогов пока нет')))]);
    }
    return ListView.separated(
      itemCount: p.history.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final c = p.history[i];
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.chat_outlined)),
          title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${fmtDateTime(c.createdAt)} · ${kRoles[c.role] ?? c.role} · ${c.count} сообщ.'),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Удалить диалог?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Удалить')),
                  ],
                ),
              );
              if (ok == true) p.deleteConversation(c.id);
            },
          ),
          onTap: () async {
            Navigator.pop(context);
            await p.openConversation(c.id);
          },
        );
      },
    );
  }
}
