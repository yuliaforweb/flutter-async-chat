import 'package:material_ui/material_ui.dart';

import 'screens/chat_screen.dart';
import 'services/chat_service.dart';

class ChatApp extends StatelessWidget {
  const ChatApp({super.key, this.service});

  final ChatService? service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Чат підтримки',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: ChatScreen(service: service),
    );
  }
}
