// Messages per second, averaged over the last completed seconds (phase-1 §6.3 Stats)
class RateMeter {
  RateMeter({this.windowSeconds = 5});

  // Averaging window in seconds
  final int windowSeconds;

  // Message count per second index (epoch seconds)
  final Map<int, int> _counts = {};

  // Count one message received at the given time (epoch milliseconds)
  void record(int nowMs) {
    final second = nowMs ~/ 1000;
    _counts[second] = (_counts[second] ?? 0) + 1;
    _prune(second);
  }

  // Average over the window, excluding the second still filling
  double perSecond(int nowMs) {
    final current = nowMs ~/ 1000;
    _prune(current);
    var total = 0;
    for (var second = current - windowSeconds; second < current; second++) {
      total += _counts[second] ?? 0;
    }
    return total / windowSeconds;
  }

  void reset() {
    _counts.clear();
  }

  // Drop seconds older than the window
  void _prune(int currentSecond) {
    final oldest = currentSecond - windowSeconds;
    _counts.removeWhere((second, _) => second < oldest);
  }
}
