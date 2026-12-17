import 'dart:math';

import 'package:flutter/widgets.dart' show Key, SizedBox, ListView;
import 'package:flutter_test/flutter_test.dart';
import 'package:support_chat/app.dart';
import 'package:support_chat/services/chat_service.dart';
import 'package:support_chat/services/fake_api.dart';

ChatService fastService({
  double failureRate = 0,
  double slowChance = 0,
  int replyMin = 50,
  int replyMax = 80,
}) {
  return ChatService(
    api: FakeApi(failureRate: failureRate, random: Random(1)),
    random: Random(2),
    latencyMs: 10,
    replyDelay: (minMs: replyMin, maxMs: replyMax),
    sendTimeout: const Duration(milliseconds: 100),
    slowChance: slowChance,
  );
}

Future<void> openChat(WidgetTester tester, ChatService service) async {
  await tester.pumpWidget(ChatApp(service: service));
  await tester.pump(const Duration(milliseconds: 300)); // завантаження 10-210 мс
}

/// Знімаємо екран і закриваємо сервіс: після цього жодних таймерів лишитись не повинно.
Future<void> finish(WidgetTester tester, ChatService service) async {
  await tester.pumpWidget(const SizedBox());
  service.dispose();
}

Future<void> typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('input')), text);
  await tester.tap(find.byKey(const Key('send')));
  await tester.pump();
}

void main() {
  group('початкове завантаження', () {
    testWidgets('спочатку індикатор, потім історія й профіль оператора', (tester) async {
      final service = fastService();
      await tester.pumpWidget(ChatApp(service: service));
      expect(find.byKey(const Key('loading')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('loading')), findsNothing);
      expect(find.text('Олена'), findsOneWidget);
      expect(find.text('Служба підтримки'), findsOneWidget);
      expect(find.textContaining('Гарного дня'), findsOneWidget);
      await finish(tester, service);
    });

    testWidgets('помилка з кнопкою «Повторити», повтор вдається', (tester) async {
      final service = fastService(failureRate: 1);
      await openChat(tester, service);
      expect(find.byKey(const Key('error-text')), findsOneWidget);
      expect(find.byKey(const Key('messages')), findsNothing);

      service.api.failureRate = 0;
      await tester.tap(find.byKey(const Key('retry')));
      await tester.pump();
      expect(find.byKey(const Key('loading')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('messages')), findsOneWidget);
      await finish(tester, service);
    });

    testWidgets('порожня історія показує заглушку', (tester) async {
      final service = fastService()..clearHistory();
      await openChat(tester, service);
      expect(find.byKey(const Key('empty')), findsOneWidget);
      expect(find.byType(ListView), findsNothing);
      await finish(tester, service);
    });
  });

  group('надсилання', () {
    testWidgets('надсилається -> доставлено, оператор друкує і відповідає', (tester) async {
      final service = fastService(replyMin: 200, replyMax: 220);
      await openChat(tester, service);

      await typeAndSend(tester, 'Добрий день');
      expect(find.textContaining('надсилається'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('доставлено'), findsWidgets);
      expect(find.byKey(const Key('typing')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('typing')), findsNothing);
      expect(find.textContaining('Оператор друкує'), findsNothing);
      await finish(tester, service);
    });

    testWidgets('збій сервера: «не доставлено», повторна відправка працює', (tester) async {
      final service = fastService();
      await openChat(tester, service);

      service.api.failureRate = 1;
      await typeAndSend(tester, 'Алло');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('не доставлено'), findsOneWidget);

      service.api.failureRate = 0;
      await tester.tap(find.text('Надіслати ще раз'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('не доставлено'), findsNothing);
      expect(find.text('Надіслати ще раз'), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await finish(tester, service);
    });

    testWidgets('TimeoutException теж дає «не доставлено»', (tester) async {
      final service = fastService(slowChance: 1);
      await openChat(tester, service);

      await typeAndSend(tester, 'Є хтось?');
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.textContaining('не доставлено'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400)); // дочекатись "повільної" відповіді
      await finish(tester, service);
    });

    testWidgets('порожнє повідомлення не надсилається', (tester) async {
      final service = fastService();
      await openChat(tester, service);
      await typeAndSend(tester, '   ');
      expect(find.textContaining('надсилається'), findsNothing);
      await finish(tester, service);
    });
  });

  group('вихід з екрана', () {
    testWidgets('під час очікування відповіді: таймерів не лишається, помилок немає', (tester) async {
      final service = fastService(replyMin: 500, replyMax: 600);
      await openChat(tester, service);
      await typeAndSend(tester, 'Привіт');
      await tester.pump(const Duration(milliseconds: 50)); // доставлено, оператор друкує

      await finish(tester, service); // sервіс закрито, таймер відповіді скасовано
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  group('непрочитані', () {
    testWidgets('відповідь, що прийшла під час гортання вгору, додає до лічильника', (tester) async {
      final service = fastService(replyMin: 400, replyMax: 450);
      await openChat(tester, service);

      await typeAndSend(tester, 'Питання');
      await tester.pump(const Duration(milliseconds: 50)); // доставлено
      await tester.drag(find.byKey(const Key('messages')), const Offset(0, 500));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pump(const Duration(milliseconds: 500)); // оператор відповів
      expect(find.byKey(const Key('unread-count')), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('unread-button')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('unread-count')), findsNothing);
      await finish(tester, service);
    });
  });
}
