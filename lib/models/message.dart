import 'package:material_ui/material_ui.dart';

enum MessageStatus { sending, delivered, failed }

@immutable
class Message {
  const Message({
    required this.id,
    required this.text,
    required this.fromOperator,
    required this.time,
    this.status = MessageStatus.delivered,
  });

  final int id;
  final String text;
  final bool fromOperator;
  final DateTime time;
  final MessageStatus status;

  Message copyWith({MessageStatus? status}) => Message(
        id: id,
        text: text,
        fromOperator: fromOperator,
        time: time,
        status: status ?? this.status,
      );
}

@immutable
class OperatorProfile {
  const OperatorProfile({required this.name, required this.role});

  final String name;
  final String role;
}

/// Результат початкового завантаження: історія і профіль приходять разом.
@immutable
class ChatBootstrap {
  const ChatBootstrap({required this.history, required this.profile});

  final List<Message> history;
  final OperatorProfile profile;
}
