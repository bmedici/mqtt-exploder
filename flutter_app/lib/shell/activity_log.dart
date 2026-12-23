import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../mqtt/worker/protocol.dart';

// In-memory activity log, ring buffer of the last 1000 entries (phase-1 §3.6)
class ActivityLog extends Notifier<List<LogEntry>> {
  static const capacity = 1000;

  @override
  List<LogEntry> build() => const [];

  // Append an entry, dropping the oldest beyond capacity
  void add(LogEntry entry) {
    final next = [...state, entry];
    if (next.length > capacity) {
      next.removeRange(0, next.length - capacity);
    }
    state = next;
  }

  void info(String message, {String? detail}) {
    add(LogEntry(time: DateTime.now(), level: LogLevel.info, message: message, detail: detail));
  }

  void warning(String message, {String? detail}) {
    add(LogEntry(time: DateTime.now(), level: LogLevel.warning, message: message, detail: detail));
  }

  void error(String message, {String? detail}) {
    add(LogEntry(time: DateTime.now(), level: LogLevel.error, message: message, detail: detail));
  }

  void clear() {
    state = const [];
  }

  // Whole log as readable text, for the Copy button
  String asText() {
    final buffer = StringBuffer();
    for (final e in state) {
      buffer.writeln('${formatLogTime(e.time)}  ${e.level.name.toUpperCase().padRight(7)}  ${e.message}');
      if (e.detail != null) {
        buffer.writeln('    ${e.detail}');
      }
    }
    return buffer.toString();
  }
}

final activityLogProvider = NotifierProvider<ActivityLog, List<LogEntry>>(ActivityLog.new);

// HH:mm:ss.SSS
String formatLogTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final ms = t.millisecond.toString().padLeft(3, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.$ms';
}
