import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../mqtt/session_controller.dart';

const TextStyle _mono = TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 12);

// Publish tab: topic and UTF-8 payload, sent with QoS 0 and no retain
class PublishPanel extends ConsumerStatefulWidget {
  const PublishPanel({super.key});

  @override
  ConsumerState<PublishPanel> createState() => _PublishPanelState();
}

class _PublishPanelState extends ConsumerState<PublishPanel> with AutomaticKeepAliveClientMixin {
  final TextEditingController _topic = TextEditingController();
  final TextEditingController _payload = TextEditingController();

  // Keep the typed text when switching tabs
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // Rebuild to refresh the button and the topic error
    _topic.addListener(_refresh);
  }

  @override
  void dispose() {
    _topic.dispose();
    _payload.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final connected = ref.watch(sessionControllerProvider.select((s) => s.isConnected));
    final topicError = _topicError(_topic.text);
    final canPublish = connected && _topic.text.isNotEmpty && topicError == null;
    return CallbackShortcuts(
      bindings: {
        // ⌘↩ / Ctrl+↩ publishes from either field
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () => _publishIf(canPublish),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () => _publishIf(canPublish),
      },
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Topic
            TextField(
              controller: _topic,
              style: _mono,
              decoration: InputDecoration(
                labelText: 'Topic',
                hintText: 'home/livingroom/lamp/set',
                errorText: topicError,
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            // Payload
            Expanded(
              child: TextField(
                controller: _payload,
                style: _mono,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  labelText: 'Payload',
                  alignLabelWithHint: true,
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Publish button, with the reason when disabled
            Row(
              children: [
                Expanded(child: Text(_hint(connected), style: Theme.of(context).textTheme.bodySmall)),
                FilledButton.icon(
                  onPressed: _onPressed(canPublish),
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text('Publish'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Button callback, null to disable it
  VoidCallback? _onPressed(bool canPublish) {
    if (!canPublish) {
      return null;
    }
    return _publish;
  }

  // Shortcut entry point: ignored when publishing is not possible
  void _publishIf(bool canPublish) {
    if (!canPublish) {
      return;
    }
    _publish();
  }

  // Send the message; fields are kept for a quick resend
  void _publish() {
    final payload = Uint8List.fromList(utf8.encode(_payload.text));
    ref.read(sessionControllerProvider.notifier).publish(_topic.text, payload);
  }
}

// Line under the payload
String _hint(bool connected) {
  if (!connected) {
    return 'Connect to a broker to publish';
  }
  return 'QoS 0, not retained  ·  ⌘↩ to publish';
}

// Topic rules for publishing: no wildcards, no NUL
String? _topicError(String topic) {
  // Empty: no error shown, the button stays disabled
  if (topic.isEmpty) {
    return null;
  }

  // Wildcards are for subscriptions only
  if (topic.contains('+') || topic.contains('#')) {
    return 'Wildcards (+, #) are not allowed when publishing';
  }

  // NUL is forbidden by the MQTT spec
  if (topic.contains('\u0000')) {
    return 'Topic contains a NUL character';
  }
  return null;
}
