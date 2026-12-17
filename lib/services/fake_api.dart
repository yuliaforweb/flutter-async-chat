import 'dart:math';

/// Імітація мережі: затримка і керована частота збоїв.
/// failureRate можна міняти на льоту, щоб на захисті показати помилку без зміни коду віджетів.
class FakeApi {
  FakeApi({this.failureRate = 0.2, Random? random}) : _random = random ?? Random();

  /// Від 0 (ніколи не падає) до 1 (падає завжди).
  double failureRate;
  final Random _random;

  Future<T> request<T>(T Function() respond, {int delayMs = 800}) async {
    await Future<void>.delayed(Duration(milliseconds: delayMs));
    if (_random.nextDouble() < failureRate) {
      throw StateError('Сервер недоступний');
    }
    return respond();
  }
}
