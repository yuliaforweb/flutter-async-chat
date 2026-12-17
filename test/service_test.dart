import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:support_chat/models/message.dart';
import 'package:support_chat/services/chat_service.dart';
import 'package:support_chat/services/fake_api.dart';
import 'package:support_chat/services/unread_counter.dart';

ChatService quick({double failureRate = 0, double slowChance = 0}) => ChatService(
      api: FakeApi(failureRate: failureRate, random: Random(1)),
      random: Random(2),
      latencyMs: 5,
      replyDelay: (minMs: 20, maxMs: 30),
      sendTimeout: const Duration(milliseconds: 50),
      slowChance: slowChance,
    );

Message msg(int id, {bool op = false}) =>
    Message(id: id, text: 't$id', fromOperator: op, time: DateTime(2026));

void main() {
  group('FakeApi', () {
    test('при failureRate 0 ніколи не падає', () async {
      final api = FakeApi(failureRate: 0);
      for (var i = 0; i < 20; i++) {
        expect(await api.request(() => i, delayMs: 1), i);
      }
    });

    test('при failureRate 1 падає завжди', () async {
      final api = FakeApi(failureRate: 1);
      expect(api.request(() => 1, delayMs: 1), throwsStateError);
    });
  });

  group('ChatService', () {
    test('loadInitial повертає історію й профіль', () async {
      final s = quick();
      final data = await s.loadInitial();
      expect(data.history, isNotEmpty);
      expect(data.profile.name, 'Олена');
      s.dispose();
    });

    test('loadInitial падає, якщо збій', () async {
      final s = quick(failureRate: 1);
      // (f1, f2).wait збирає помилки в ParallelWaitError
      await expectLater(s.loadInitial(), throwsA(isA<ParallelWaitError>()));
      s.dispose();
    });

    test('send при повільній відповіді кидає TimeoutException', () async {
      final s = quick(slowChance: 1);
      await expectLater(s.send(msg(1)), throwsA(isA<TimeoutException>()));
      s.dispose();
    });

    test('після send оператор відповідає через incoming', () async {
      final s = quick();
      final reply = s.incoming.first;
      await s.send(msg(1));
      final m = await reply.timeout(const Duration(seconds: 1));
      expect(m.fromOperator, isTrue);
      s.dispose();
    });

    test('typing: true, потім false', () async {
      final s = quick();
      final events = <bool>[];
      s.typing.listen(events.add);
      await s.send(msg(1));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(events, [true, false]);
      s.dispose();
    });

    test('dispose скасовує відповідь, що ще не прийшла', () async {
      final s = quick();
      var got = 0;
      s.incoming.listen((_) => got++);
      await s.send(msg(1));
      s.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(got, 0);
    });
  });

  group('broadcast', () {
    test('два слухачі отримують те саме повідомлення', () async {
      final s = quick();
      final a = <int>[];
      final b = <int>[];
      s.incoming.listen((m) => a.add(m.id));
      s.incoming.listen((m) => b.add(m.id));
      await s.send(msg(1));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(a, hasLength(1));
      expect(b, a);
      s.dispose();
    });

    test('звичайний StreamController не дає підписатись вдруге', () {
      final c = StreamController<int>();
      c.stream.listen((_) {});
      expect(() => c.stream.listen((_) {}), throwsStateError);
      c.close();
    });
  });

  group('UnreadCounter', () {
    test('рахує лише повідомлення оператора, коли не внизу', () async {
      final c = StreamController<Message>.broadcast();
      var bottom = false;
      final counter = UnreadCounter(source: c.stream, isAtBottom: () => bottom);

      c.add(msg(1, op: true));
      c.add(msg(2)); // своє не рахуємо
      await Future<void>.delayed(Duration.zero);
      expect(counter.count.value, 1);

      bottom = true;
      c.add(msg(3, op: true));
      await Future<void>.delayed(Duration.zero);
      expect(counter.count.value, 1);

      counter.reset();
      expect(counter.count.value, 0);
      await counter.dispose();
      await c.close();
    });
  });
}
