import 'package:material_ui/material_ui.dart';

import '../models/message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message, this.onRetry});

  final Message message;
  final VoidCallback? onRetry;

  String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = !message.fromOperator;
    final bg = mine ? scheme.primaryContainer : scheme.surfaceContainerHighest;
    final fg = mine ? scheme.onPrimaryContainer : scheme.onSurface;

    final statusText = switch (message.status) {
      MessageStatus.sending => 'надсилається…',
      MessageStatus.delivered => 'доставлено',
      MessageStatus.failed => 'не доставлено',
    };

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(message.text, style: TextStyle(color: fg)),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mine ? '${_time(message.time)} · $statusText' : _time(message.time),
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: message.status == MessageStatus.failed ? scheme.error : fg.withValues(alpha: 0.7)),
                  ),
                  if (mine && message.status == MessageStatus.failed && onRetry != null)
                    TextButton(
                      key: Key('retry-${message.id}'),
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Надіслати ще раз'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
