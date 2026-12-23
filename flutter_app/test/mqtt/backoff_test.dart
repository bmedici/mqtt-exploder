import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/mqtt/worker/backoff.dart';

void main() {
  group('ReconnectBackoff', () {
    // Steps 1, 2, 4, 8, 16, then capped at 30 s
    test('delay sequence doubles then caps at 30 s', () {
      final backoff = ReconnectBackoff();
      final delays = <int>[];
      for (var i = 0; i < 8; i++) {
        delays.add(backoff.next().delayMs);
      }
      expect(delays, [1000, 2000, 4000, 8000, 16000, 30000, 30000, 30000]);
    });

    // Attempt numbers count up from 1
    test('next() numbers the attempts from 1', () {
      final backoff = ReconnectBackoff();
      expect(backoff.next().attempt, 1);
      expect(backoff.next().attempt, 2);
      expect(backoff.attempt, 2);
    });

    // Successful connection restarts the sequence
    test('reset() starts again at 1 s', () {
      final backoff = ReconnectBackoff();
      backoff.next();
      backoff.next();
      backoff.next();
      backoff.reset();
      expect(backoff.attempt, 0);
      final first = backoff.next();
      expect(first.attempt, 1);
      expect(first.delayMs, 1000);
    });

    // Static lookup used by the worker
    test('delayMsFor rejects attempt numbers below 1', () {
      expect(() => ReconnectBackoff.delayMsFor(0), throwsArgumentError);
      expect(ReconnectBackoff.delayMsFor(100), 30000);
    });
  });
}
