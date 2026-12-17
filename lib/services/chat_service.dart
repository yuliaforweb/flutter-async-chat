import 'dart:async';
import 'dart:math';

import '../models/message.dart';
import 'fake_api.dart';

/// Уся "серверна" частина чату. Віджети нічого не знають про таймери й затримки.
class ChatService {
  ChatService({
    FakeApi? api,
    Random? random,
    this.latencyMs = 800,
    this.replyDelay = const (minMs: 2000, maxMs: 5000),
    this.sendTimeout = const Duration(seconds: 3),
    this.slowChance = 0.1,
  })  : api = api ?? FakeApi(),
        _random = random ?? Random();

  final FakeApi api;
  final Random _random;

  /// Затримка "мережі" для кожного запиту.
  final int latencyMs;

  /// Як довго "оператор друкує" перед відповіддю.
  final ({int minMs, int maxMs}) replyDelay;

  /// Скільки чекаємо на підтвердження надсилання.
  final Duration sendTimeout;

  /// Імовірність, що сервер відповість задовго і надсилання впаде по тайм-ауту.
  double slowChance;

  /// Вхідні повідомлення оператора. broadcast, бо слухачів двоє: список і лічильник.
  final _incoming = StreamController<Message>.broadcast();
  Stream<Message> get incoming => _incoming.stream;

  final _typing = StreamController<bool>.broadcast();
  Stream<bool> get typing => _typing.stream;

  final List<Timer> _replyTimers = [];
  int _pendingReplies = 0;
  int _nextId = 100;
  bool _disposed = false;

  final List<Message> _history = _seedHistory();

  int nextId() => _nextId++;

  Future<List<Message>> loadHistory() =>
      api.request(() => List<Message>.unmodifiable(_history), delayMs: latencyMs);

  Future<OperatorProfile> loadOperator() => api.request(
        () => const OperatorProfile(name: 'Олена', role: 'Служба підтримки'),
        delayMs: latencyMs + 200,
      );

  /// Історія і профіль вантажаться паралельно, разом не довше 3 с.
  Future<ChatBootstrap> loadInitial() async {
    final (history, profile) =
        await (loadHistory(), loadOperator()).wait.timeout(const Duration(seconds: 3));
    return ChatBootstrap(history: history, profile: profile);
  }

  /// Сервер "приймає" повідомлення. Помилка або тайм-аут - кидаємо назад викликачу.
  Future<void> send(Message message) async {
    final slow = _random.nextDouble() < slowChance;
    await api
        .request(() => message, delayMs: slow ? sendTimeout.inMilliseconds * 3 : latencyMs)
        .timeout(sendTimeout);
    if (_disposed) return;
    _history.add(message.copyWith(status: MessageStatus.delivered));
    _scheduleReply();
  }

  void clearHistory() => _history.clear();

  void _scheduleReply() {
    _pendingReplies++;
    _typing.add(true);
    final span = replyDelay.maxMs - replyDelay.minMs;
    final ms = replyDelay.minMs + (span <= 0 ? 0 : _random.nextInt(span));
    late final Timer timer;
    timer = Timer(Duration(milliseconds: ms), () {
      _replyTimers.remove(timer);
      if (_disposed) return;
      _pendingReplies--;
      if (_pendingReplies == 0) _typing.add(false);
      final reply = Message(
        id: nextId(),
        text: _answers[_random.nextInt(_answers.length)],
        fromOperator: true,
        time: DateTime.now(),
      );
      _history.add(reply);
      _incoming.add(reply);
    });
    _replyTimers.add(timer);
  }

  /// Скасовує таймери відповідей і закриває потоки. Викликати з dispose() екрана.
  void dispose() {
    _disposed = true;
    for (final t in _replyTimers) {
      t.cancel();
    }
    _replyTimers.clear();
    _incoming.close();
    _typing.close();
  }

  static const _answers = [
    'Добре, зараз перевірю.',
    'Дякую, що написали. Уточніть, будь ласка, номер замовлення.',
    'Так, це можна вирішити. Дайте мені хвилинку.',
    'Перепрошую за незручності, вже дивлюсь.',
    'Передала ваше питання колегам, відповімо найближчим часом.',
  ];

  static List<Message> _seedHistory() {
    final base = DateTime.now().subtract(const Duration(days: 1));
    const lines = [
      (true, 'Вітаю! Це служба підтримки, чим можу допомогти?'),
      (false, 'Добрий день, не приходить лист для скидання пароля.'),
      (true, 'Перевірте, будь ласка, папку «Спам».'),
      (false, 'Перевірила, там порожньо.'),
      (true, 'А на яку пошту реєструвались?'),
      (false, 'На ту, що з @ukr.net.'),
      (true, 'Бачу вашу адресу. Надішлю лист ще раз.'),
      (false, 'Дякую!'),
      (true, 'Лист надіслано, він має прийти за кілька хвилин.'),
      (false, 'Прийшов, усе вийшло.'),
      (true, 'Чудово, радо допомогла.'),
      (false, 'Гарного дня!'),
      (true, 'І вам! Пишіть, якщо ще щось знадобиться.'),
    ];
    return [
      for (var i = 0; i < lines.length; i++)
        Message(
          id: i + 1,
          text: lines[i].$2,
          fromOperator: lines[i].$1,
          time: base.add(Duration(minutes: i * 2)),
        ),
    ];
  }
}
