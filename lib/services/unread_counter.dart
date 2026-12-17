import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/message.dart';

/// Другий слухач того самого broadcast-потоку, що й список повідомлень.
/// Рахує повідомлення оператора, які прийшли, поки користувач гортав угору.
class UnreadCounter {
  UnreadCounter({required Stream<Message> source, required this.isAtBottom}) {
    _sub = source.listen((m) {
      if (m.fromOperator && !isAtBottom()) count.value++;
    });
  }

  final bool Function() isAtBottom;
  final ValueNotifier<int> count = ValueNotifier(0);
  late final StreamSubscription<Message> _sub;

  void reset() {
    if (count.value != 0) count.value = 0;
  }

  Future<void> dispose() async {
    await _sub.cancel();
    count.dispose();
  }
}
