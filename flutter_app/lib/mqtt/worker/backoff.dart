import 'dart:math';

// Reconnect delay policy: 1, 2, 4, 8, 16, then 30 s capped, unlimited attempts (phase-1 §6.2)
class ReconnectBackoff {
  ReconnectBackoff();

  // Delay steps in seconds, the last one is the cap
  static const List<int> delaysSeconds = [1, 2, 4, 8, 16, 30];

  // Number of the last attempt started, 0 after reset
  int _attempt = 0;

  int get attempt => _attempt;

  // Delay in milliseconds before the given attempt (1-based), capped at the last step
  static int delayMsFor(int attempt) {
    // Reject attempt numbers that have no delay
    if (attempt < 1) {
      throw ArgumentError.value(attempt, 'attempt', 'must be at least 1');
    }
    final index = min(attempt - 1, delaysSeconds.length - 1);
    return delaysSeconds[index] * 1000;
  }

  // Start the next attempt and return its number and delay
  ({int attempt, int delayMs}) next() {
    _attempt++;
    return (attempt: _attempt, delayMs: delayMsFor(_attempt));
  }

  // Back to the first step after a successful connection
  void reset() {
    _attempt = 0;
  }
}
