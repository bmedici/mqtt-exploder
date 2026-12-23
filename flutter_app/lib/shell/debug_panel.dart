import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../debug/raw_messages.dart';
import '../mqtt/worker/protocol.dart';
import '../theme/app_theme.dart';
import 'activity_log.dart';

// Monospace text used by both lists
const TextStyle _mono = TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 12);

// Bottom debug zone: raw received messages and the activity log, newest at the bottom
class DebugPanel extends ConsumerStatefulWidget {
  const DebugPanel({super.key});

  @override
  ConsumerState<DebugPanel> createState() => _DebugPanelState();
}

class _DebugPanelState extends ConsumerState<DebugPanel> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final messageCount = ref.watch(rawMessagesProvider.select((list) => list.length));
    final logCount = ref.watch(activityLogProvider.select((list) => list.length));
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: tabs on the left, actions on the right
          Container(
            height: 32,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.divider))),
            child: Row(
              children: [
                TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  tabs: [
                    Tab(height: 32, text: 'Messages ($messageCount)'),
                    Tab(height: 32, text: 'Activity log ($logCount)'),
                  ],
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Copy',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: _copy,
                ),
                IconButton(
                  tooltip: 'Clear',
                  iconSize: 16,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _clear,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          // Lists
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const [_MessageList(), _LogList()],
            ),
          ),
        ],
      ),
    );
  }

  // Copy the visible tab to the clipboard
  void _copy() {
    String text = ref.read(activityLogProvider.notifier).asText();
    // Messages tab
    if (_tabs.index == 0) {
      text = ref.read(rawMessagesProvider.notifier).asText();
    }
    Clipboard.setData(ClipboardData(text: text));
  }

  // Empty the visible tab
  void _clear() {
    // Messages tab
    if (_tabs.index == 0) {
      ref.read(rawMessagesProvider.notifier).clear();
      return;
    }
    ref.read(activityLogProvider.notifier).clear();
  }
}

// Raw messages: time, topic, flags, payload; reversed so the newest stays in view
class _MessageList extends ConsumerWidget {
  const _MessageList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(rawMessagesProvider);
    final colors = Theme.of(context).extension<AppColors>()!;
    final topicColor = Theme.of(context).colorScheme.primary;
    // Nothing received yet
    if (messages.isEmpty) {
      return Center(child: Text('No message received', style: TextStyle(color: colors.textSecondary)));
    }
    return SelectionArea(
      child: ListView.builder(
        reverse: true,
        itemCount: messages.length,
        itemExtent: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemBuilder: (context, index) {
          final m = messages[messages.length - 1 - index];
          return Text.rich(
            TextSpan(
              style: _mono,
              children: [
                TextSpan(text: '${formatLogTime(m.time)}  ', style: TextStyle(color: colors.textSecondary)),
                TextSpan(text: m.topic, style: TextStyle(color: topicColor, fontWeight: FontWeight.w600)),
                TextSpan(text: '  ${_flags(m)}  ', style: TextStyle(color: colors.textSecondary)),
                TextSpan(text: m.payload),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
        },
      ),
    );
  }

  // QoS, retain and size, e.g. "q1 R 42 B"
  String _flags(RawMessage m) {
    final buffer = StringBuffer('q${m.qos}');
    // Retained message
    if (m.retain) {
      buffer.write(' R');
    }
    buffer.write(' ${m.size} B');
    return buffer.toString();
  }
}

// Activity log: time, level, message and detail
class _LogList extends ConsumerWidget {
  const _LogList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(activityLogProvider);
    final colors = Theme.of(context).extension<AppColors>()!;
    // Empty log
    if (entries.isEmpty) {
      return Center(child: Text('No activity', style: TextStyle(color: colors.textSecondary)));
    }
    return SelectionArea(
      child: ListView.builder(
        reverse: true,
        itemCount: entries.length,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemBuilder: (context, index) {
          final e = entries[entries.length - 1 - index];
          final levelColor = _levelColor(e.level, colors);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text.rich(
              TextSpan(
                style: _mono,
                children: [
                  TextSpan(text: '${formatLogTime(e.time)}  ', style: TextStyle(color: colors.textSecondary)),
                  TextSpan(text: e.level.name.toUpperCase().padRight(8), style: TextStyle(color: levelColor)),
                  TextSpan(text: e.message),
                  if (e.detail != null) TextSpan(text: '  ${e.detail}', style: TextStyle(color: colors.textSecondary)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Info neutral, warning orange, error red
  Color? _levelColor(LogLevel level, AppColors colors) {
    switch (level) {
      case LogLevel.info:
        return colors.textSecondary;
      case LogLevel.warning:
        return colors.warning;
      case LogLevel.error:
        return colors.stateOffline;
    }
  }
}
