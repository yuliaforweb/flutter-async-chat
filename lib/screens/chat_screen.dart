import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/message.dart';
import '../services/chat_service.dart';
import '../services/unread_counter.dart';
import '../widgets/message_bubble.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.service});

  /// У тестах підставляємо швидкий сервіс. Якщо не передали, екран створює свій і сам закриває.
  final ChatService? service;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatService _service = widget.service ?? ChatService();
  late Future<ChatBootstrap> _initial = _load();

  final _messages = <Message>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();

  // два слухачі одного broadcast-потоку: цей оновлює список, UnreadCounter - лічильник
  late final StreamSubscription<Message> _incomingSub;
  late final UnreadCounter _unread;

  @override
  void initState() {
    super.initState();
    _incomingSub = _service.incoming.listen((m) {
      if (!mounted) return;
      setState(() => _messages.add(m));
    });
    _unread = UnreadCounter(source: _service.incoming, isAtBottom: _atBottom);
    _scroll.addListener(() {
      if (_atBottom()) _unread.reset();
    });
  }

  @override
  void dispose() {
    _incomingSub.cancel();
    _unread.dispose();
    _scroll.dispose();
    _input.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  // список перевернутий, тому "внизу" - це offset близько нуля
  bool _atBottom() => !_scroll.hasClients || _scroll.offset < 48;

  Future<ChatBootstrap> _load() async {
    final data = await _service.loadInitial();
    if (!mounted) return data;
    _messages
      ..clear()
      ..addAll(data.history);
    return data;
  }

  void _reload() {
    setState(() {
      _initial = _load();
    });
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    _unread.reset();
  }

  void _setStatus(int id, MessageStatus status) {
    final i = _messages.indexWhere((m) => m.id == id);
    if (i == -1) return;
    setState(() => _messages[i] = _messages[i].copyWith(status: status));
  }

  Future<void> _send({Message? retry}) async {
    final text = retry?.text ?? _input.text.trim();
    if (text.isEmpty) return;

    final message = retry?.copyWith(status: MessageStatus.sending) ??
        Message(
          id: _service.nextId(),
          text: text,
          fromOperator: false,
          time: DateTime.now(),
          status: MessageStatus.sending,
        );

    if (retry == null) {
      setState(() => _messages.add(message));
      _input.clear();
    } else {
      _setStatus(retry.id, MessageStatus.sending);
    }
    _scrollToBottom();

    try {
      await _service.send(message);
      if (!mounted) return;
      _setStatus(message.id, MessageStatus.delivered);
    } on TimeoutException {
      if (!mounted) return;
      _setStatus(message.id, MessageStatus.failed);
    } on StateError {
      if (!mounted) return;
      _setStatus(message.id, MessageStatus.failed);
    }
  }

  void _setFailureRate(double rate) {
    _service.api.failureRate = rate;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Частота збоїв: ${(rate * 100).round()} %')));
  }

  void _clearHistory() {
    _service.clearHistory();
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<ChatBootstrap>(
          future: _initial,
          builder: (context, snap) {
            final p = snap.data?.profile;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p?.name ?? 'Підтримка', style: const TextStyle(fontSize: 18)),
                if (p != null) Text(p.role, style: Theme.of(context).textTheme.labelSmall),
              ],
            );
          },
        ),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: _unread.count,
            builder: (context, count, _) => Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Badge(
                isLabelVisible: count > 0,
                label: Text('$count', key: const Key('unread-count')),
                child: IconButton(
                  key: const Key('unread-button'),
                  icon: const Icon(Icons.mark_chat_unread_outlined),
                  tooltip: 'Нові повідомлення',
                  onPressed: _scrollToBottom,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('menu'),
            onSelected: (v) {
              if (v == 'clear') {
                _clearHistory();
              } else {
                _setFailureRate(double.parse(v));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'clear', child: Text('Очистити історію')),
              PopupMenuItem(value: '0.0', child: Text('Збої сервера: 0 %')),
              PopupMenuItem(value: '0.2', child: Text('Збої сервера: 20 %')),
              PopupMenuItem(value: '0.5', child: Text('Збої сервера: 50 %')),
              PopupMenuItem(value: '1.0', child: Text('Збої сервера: 100 %')),
            ],
          ),
        ],
      ),
      body: FutureBuilder<ChatBootstrap>(
        future: _initial,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(key: Key('loading')));
          }
          if (snap.hasError) {
            return _ErrorView(error: snap.error!, onRetry: _reload);
          }
          return _body();
        },
      ),
    );
  }

  Widget _body() {
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? const _EmptyView()
              : ListView.builder(
                  key: const Key('messages'),
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _messages.length,
                  itemBuilder: (context, i) {
                    final m = _messages[_messages.length - 1 - i];
                    return MessageBubble(
                      key: ValueKey('msg-${m.id}'),
                      message: m,
                      onRetry: () => _send(retry: m),
                    );
                  },
                ),
        ),
        StreamBuilder<bool>(
          stream: _service.typing,
          initialData: false,
          builder: (context, snap) {
            if (snap.data != true) return const SizedBox(height: 24);
            return SizedBox(
              height: 24,
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Оператор друкує…',
                    key: const Key('typing'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
              ),
            );
          },
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('input'),
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Повідомлення',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('send'),
                  onPressed: () => _send(),
                  icon: const Icon(Icons.send),
                  tooltip: 'Надіслати',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = error is TimeoutException ? 'Сервер відповідає надто довго' : 'Не вдалося завантажити чат';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 56, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(text, key: const Key('error-text')),
            const SizedBox(height: 12),
            FilledButton(key: const Key('retry'), onPressed: onRetry, child: const Text('Повторити')),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const Key('empty'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            const Text('Повідомлень поки немає.\nНапишіть щось першою, оператор відповість.',
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
