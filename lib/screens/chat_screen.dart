import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../chat_provider.dart';
import '../models.dart';
import 'history_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final p = context.read<ChatProvider>();
    final text = _ctrl.text;
    if (text.trim().isEmpty || p.isSending) return;
    _ctrl.clear(); // сообщение сохранено в списке; при ошибке его можно повторить
    p.send(text);
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ChatProvider>();
    _scrollDown();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мой AI-помощник'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Роль AI',
            enabled: p.messages.isEmpty,
            icon: const Icon(Icons.psychology_alt_outlined),
            onSelected: p.setRole,
            itemBuilder: (_) => kRoles.entries
                .map((e) => CheckedPopupMenuItem(value: e.key, checked: p.role == e.key, child: Text(e.value)))
                .toList(),
          ),
          IconButton(
            tooltip: 'Новый чат',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: p.isSending ? null : p.startNewChat,
          ),
          IconButton(
            tooltip: 'История',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Роль: ${kRoles[p.role]}', style: Theme.of(context).textTheme.labelMedium),
          ),
        ),
      ),
      body: Column(
        children: [
          _StatusBanner(p: p),
          Expanded(child: _body(p)),
          _inputBar(p),
        ],
      ),
    );
  }

  Widget _body(ChatProvider p) {
    if (p.messages.isEmpty) {
      if (p.status == UiStatus.loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          const Text('Сообщений пока нет.\nЗадайте свой первый вопрос!', textAlign: TextAlign.center),
        ]),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(12),
      itemCount: p.messages.length,
      itemBuilder: (_, i) => _Bubble(m: p.messages[i], typing: p.isSending && i == p.messages.length - 1 && p.messages[i].content.isEmpty),
    );
  }

  Widget _inputBar(ChatProvider p) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _ctrl,
                enabled: !p.isSending,
                minLines: 1,
                maxLines: 5,
                maxLength: 4000,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(hintText: 'Введите сообщение…', counterText: '', border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))), contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: p.isSending ? null : _send,
              icon: p.isSending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
            ),
          ]),
        ),
      );
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.p});
  final ChatProvider p;
  @override
  Widget build(BuildContext context) {
    final s = p.status;
    if (s != UiStatus.error && s != UiStatus.offline && s != UiStatus.timeout) return const SizedBox.shrink();
    final (icon, text) = switch (s) {
      UiStatus.offline => (Icons.wifi_off, 'Нет интернета. ${p.errorMessage}'),
      UiStatus.timeout => (Icons.timer_off_outlined, p.errorMessage),
      _ => (Icons.error_outline, p.errorMessage),
    };
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(children: [
          Icon(icon, color: cs.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: cs.onErrorContainer))),
          if (p.messages.any((m) => m.failed))
            TextButton(onPressed: p.isSending ? null : p.retry, child: const Text('Повторить')),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.typing});
  final ChatMessage m;
  final bool typing;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = m.failed ? cs.errorContainer : (m.isUser ? cs.primary : cs.surfaceContainerHighest);
    final fg = m.failed ? cs.onErrorContainer : (m.isUser ? cs.onPrimary : cs.onSurface);
    return Align(
      alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          if (typing)
            Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text('AI печатает…', style: TextStyle(color: fg)),
            ])
          else
            SelectableText(m.content, style: TextStyle(color: fg)),
          const SizedBox(height: 2),
          Text(m.failed ? 'Не отправлено · ${fmtTime(m.time)}' : fmtTime(m.time), style: TextStyle(fontSize: 11, color: fg.withOpacity(0.7))),
        ]),
      ),
    );
  }
}
