import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../mqtt/session_controller.dart';
import '../mqtt/session_state.dart';
import '../mqtt/worker/protocol.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'activity_log.dart';
import 'layout_state.dart';

// Number of message-rate samples kept for the sparkline (one per second)
const int _sparklineCapacity = 60;

// Bottom status bar: state and URL, live telemetry, Debug toggle with error badge (spec 01-interface §5)
class StatusBar extends ConsumerStatefulWidget {
  const StatusBar({super.key});

  @override
  ConsumerState<StatusBar> createState() => _StatusBarState();
}

class _StatusBarState extends ConsumerState<StatusBar> {
  // Message rate, one sample per second while a session is active
  final List<double> _samples = [];
  Timer? _ticker;

  // Error count when the log was last opened; badge counts errors after it
  int _errorsAtOpen = 0;

  @override
  void initState() {
    super.initState();
    _errorsAtOpen = _countErrors(ref.read(activityLogProvider));
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _sample());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  // Append the current rate while a session is active
  void _sample() {
    final session = ref.read(sessionControllerProvider);
    // No session: nothing to sample
    if (!session.isActive) {
      return;
    }
    setState(() {
      _samples.add(session.messagesPerSecond);
      // Keep only the last samples
      if (_samples.length > _sparklineCapacity) {
        _samples.removeAt(0);
      }
    });
  }

  // Errors that arrived since the log was last opened; none while it is open
  int _unseenErrors(bool logOpen, int errors) {
    // Log open: nothing is unseen
    if (logOpen) {
      return 0;
    }
    final unseen = errors - _errorsAtOpen;
    // Log trimmed below the baseline: nothing new
    if (unseen < 0) {
      return 0;
    }
    return unseen;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final logOpen = ref.watch(layoutProvider.select((l) => l.logOpen));
    final errors = ref.watch(activityLogProvider.select(_countErrors));
    final colors = Theme.of(context).extension<AppColors>()!;

    // New session: start its sparkline from scratch
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      // Only the moment a new attempt starts
      if (next.phase != ConnectionPhase.connecting ||
          previous?.phase == ConnectionPhase.connecting) {
        return;
      }
      _samples.clear();
    });

    // Opening the log resets the error baseline
    ref.listen<bool>(layoutProvider.select((l) => l.logOpen), (previous, next) {
      // Only when the log is opened
      if (!next) {
        return;
      }
      _errorsAtOpen = _countErrors(ref.read(activityLogProvider));
    });

    return Container(
      height: Tokens.statusBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.sunken,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: DefaultTextStyle(
        style: TextStyle(
          fontSize: 12,
          color: colors.muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        child: Row(
          children: [
            // Left: state, URL, error, telemetry
            Expanded(
              child: Row(
                children: [
                  _StateDot(color: _dotColor(session.phase, colors)),
                  const SizedBox(width: 6),
                  Text(_phaseLabel(session)),
                  ..._urlAndError(session, colors),
                  ..._telemetry(session, colors),
                ],
              ),
            ),
            // Right: Debug toggle
            _DebugButton(
              open: logOpen,
              unseenErrors: _unseenErrors(logOpen, errors),
              colors: colors,
              onPressed: () => ref.read(layoutProvider.notifier).toggleLog(),
            ),
          ],
        ),
      ),
    );
  }

  // Broker URL and last error, when there is any
  List<Widget> _urlAndError(SessionState session, AppColors colors) {
    final widgets = <Widget>[];
    final url = session.url;
    // Broker URL
    if (url != null) {
      widgets.add(const SizedBox(width: 10));
      widgets.add(
        Flexible(
          child: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
    }
    final error = session.error;
    // Last error while not connected
    if (error != null && !session.isConnected) {
      widgets.add(const SizedBox(width: 10));
      widgets.add(
        Flexible(
          child: Text(
            error.message,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: colors.error),
          ),
        ),
      );
    }
    return widgets;
  }

  // Subscriptions, refused chip, sparkline, rate, total and coalescing chip, only in a session
  List<Widget> _telemetry(SessionState session, AppColors colors) {
    // Outside a session there is no telemetry
    if (!session.isActive) {
      return const [];
    }
    final widgets = <Widget>[
      const SizedBox(width: 14),
      Text(_subscriptionsLabel(session.grantedTopics.length)),
    ];
    // Refused subscriptions
    if (session.rejectedTopics.isNotEmpty) {
      widgets.add(const SizedBox(width: 6));
      widgets.add(
        _Chip(
          label: '${session.rejectedTopics.length} refused',
          color: colors.warn,
        ),
      );
    }
    widgets.add(const SizedBox(width: 14));
    widgets.add(_Sparkline(samples: _samples, color: colors.activity));
    widgets.add(const SizedBox(width: 6));
    widgets.add(
      Text('${formatCount(session.messagesPerSecond.round())} msg/s'),
    );
    widgets.add(const SizedBox(width: 14));
    widgets.add(Text('${formatCount(session.messagesTotal)} messages'));
    // Worker keeps only the latest message per topic
    if (session.coalescing) {
      widgets.add(const SizedBox(width: 8));
      widgets.add(
        _Chip(
          label: 'Coalescing',
          color: colors.warn,
          tooltip: 'Showing the latest value per topic while traffic is high',
        ),
      );
    }
    return widgets;
  }
}

// Number of error entries in the activity log
int _countErrors(List<LogEntry> log) {
  var count = 0;
  for (final entry in log) {
    // Only error-level entries
    if (entry.level == LogLevel.error) {
      count++;
    }
  }
  return count;
}

// Words shown for each phase
String _phaseLabel(SessionState session) {
  switch (session.phase) {
    case ConnectionPhase.idle:
      return 'Not connected';
    case ConnectionPhase.connecting:
      return 'Connecting…';
    case ConnectionPhase.connected:
      return 'Connected';
    case ConnectionPhase.reconnecting:
      return 'Connection lost, reconnecting (attempt ${session.attempt})…';
    case ConnectionPhase.failed:
      return 'Connection failed';
  }
}

// Dot color for each phase
Color _dotColor(ConnectionPhase phase, AppColors colors) {
  switch (phase) {
    case ConnectionPhase.connected:
      return colors.ok;
    case ConnectionPhase.connecting:
    case ConnectionPhase.reconnecting:
      return colors.warn;
    case ConnectionPhase.failed:
      return colors.error;
    case ConnectionPhase.idle:
      return colors.faint;
  }
}

// Subscription count with singular and plural
String _subscriptionsLabel(int count) {
  // Single subscription
  if (count == 1) {
    return '1 subscription';
  }
  return '$count subscriptions';
}

// Thousands separated by a thin space (U+2009), e.g. 53 210
String formatCount(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    // Group boundary every three digits from the right
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(' ');
    }
    buffer.write(digits[i]);
  }
  // Negative values keep their sign
  if (value < 0) {
    return '-$buffer';
  }
  return buffer.toString();
}

// Small colored dot for the connection phase
class _StateDot extends StatelessWidget {
  const _StateDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

// Stadium chip with a tinted background, optional tooltip
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, this.tooltip});

  final String label;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.14),
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final message = tooltip;
    // No tooltip text: the chip alone
    if (message == null) {
      return chip;
    }
    return Tooltip(message: message, child: chip);
  }
}

// Message-rate sparkline, newest sample on the right
class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.samples, required this.color});

  final List<double> samples;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 14,
      child: CustomPaint(
        painter: _SparklinePainter(List.unmodifiable(samples), color),
      ),
    );
  }
}

// Draws the samples as a polyline scaled to their peak
class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.samples, this.color);

  final List<double> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // A line needs two points
    if (samples.length < 2) {
      return;
    }
    // Peak of the window, flat at zero when there is no traffic
    var peak = 0.0;
    for (final sample in samples) {
      if (sample > peak) {
        peak = sample;
      }
    }
    if (peak <= 0) {
      peak = 1;
    }
    final step = size.width / (_sparklineCapacity - 1);
    final first = _sparklineCapacity - samples.length;
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final x = (first + i) * step;
      final y = (size.height - 1) * (1 - samples[i] / peak) + 0.5;
      // First point starts the line
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return true;
  }
}

// Debug toggle with a red count of errors since the log was last opened
class _DebugButton extends StatelessWidget {
  const _DebugButton({
    required this.open,
    required this.unseenErrors,
    required this.colors,
    required this.onPressed,
  });

  final bool open;
  final int unseenErrors;
  final AppColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Debug panel (⌘⇧L)',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: _labelColor(colors),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 20),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            onPressed: onPressed,
            icon: const Icon(Icons.terminal_rounded, size: 14),
            label: const Text('Debug'),
          ),
          // Badge only while the log is closed and errors are waiting
          if (unseenErrors > 0 && !open)
            Positioned(
              right: -2,
              top: -3,
              child: _CountBadge(count: unseenErrors, color: colors.error),
            ),
        ],
      ),
    );
  }

  // Label color: ink while the log is open, muted otherwise
  Color _labelColor(AppColors colors) {
    // Log open: stronger label
    if (open) {
      return colors.ink;
    }
    return colors.muted;
  }
}

// Small error disc with a white count
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        _label(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // Count shown in the disc, capped at 99+
  String _label() {
    // Above the cap
    if (count > 99) {
      return '99+';
    }
    return '$count';
  }
}
