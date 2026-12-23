import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../mqtt/session_controller.dart';
import '../mqtt/worker/protocol.dart';

// Longest payload text kept per message in the debug list
const int _payloadPreviewMax = 500;

// One received message, ready to display
class RawMessage {
  const RawMessage({
    required this.time,
    required this.topic,
    required this.payload,
    required this.size,
    required this.qos,
    required this.retain,
  });

  final DateTime time;
  final String topic;
  final String payload;
  final int size;
  final int qos;
  final bool retain;
}

// Debug list of the last received messages (ring buffer), fed by the session batches
class RawMessages extends Notifier<List<RawMessage>> {
  static const capacity = 2000;

  @override
  List<RawMessage> build() {
    // Follow the batches for the provider's lifetime
    final sub = ref.read(sessionControllerProvider.notifier).batches.listen(_onBatch);
    ref.onDispose(sub.cancel);
    return const [];
  }

  // Append a batch, dropping the oldest beyond capacity
  void _onBatch(MessageBatch batch) {
    // Empty batch: nothing to show
    if (batch.messages.isEmpty) {
      return;
    }
    final next = [...state];
    for (final m in batch.messages) {
      next.add(_toRaw(m));
    }
    if (next.length > capacity) {
      next.removeRange(0, next.length - capacity);
    }
    state = next;
  }

  void clear() {
    state = const [];
  }

  // Whole list as text, for the Copy button
  String asText() {
    final buffer = StringBuffer();
    for (final m in state) {
      buffer.writeln('${m.time.toIso8601String()}  ${m.topic}  ${m.payload}');
    }
    return buffer.toString();
  }
}

// Decode the payload as UTF-8 text, or hex when it is binary
RawMessage _toRaw(MqttMessageData m) {
  return RawMessage(
    time: DateTime.fromMillisecondsSinceEpoch(m.receivedAtMs),
    topic: m.topic,
    payload: payloadPreview(m.payload),
    size: m.payload.length,
    qos: m.qos,
    retain: m.retain,
  );
}

// Text preview of a payload: UTF-8 when printable, hex otherwise, truncated
String payloadPreview(List<int> bytes) {
  // Empty payload (deleted retained message)
  if (bytes.isEmpty) {
    return '<empty>';
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  String preview = text;
  // Binary content: show hex bytes
  if (_isBinary(text)) {
    preview = _hex(bytes);
  }
  // Long payload: cut and mark it
  if (preview.length > _payloadPreviewMax) {
    preview = '${preview.substring(0, _payloadPreviewMax)}…';
  }
  return preview.replaceAll('\n', '⏎');
}

// Replacement characters or control codes (other than tab/newline) mean binary
bool _isBinary(String text) {
  for (final unit in text.codeUnits) {
    // Malformed UTF-8 sequence
    if (unit == 0xFFFD) {
      return true;
    }
    // Control character other than tab, LF, CR
    if (unit < 0x20 && unit != 0x09 && unit != 0x0A && unit != 0x0D) {
      return true;
    }
  }
  return false;
}

// Space separated hex bytes, limited to what the preview can show
String _hex(List<int> bytes) {
  final buffer = StringBuffer('hex: ');
  final count = bytes.length.clamp(0, _payloadPreviewMax ~/ 3);
  for (var i = 0; i < count; i++) {
    buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    buffer.write(' ');
  }
  return buffer.toString().trimRight();
}

final rawMessagesProvider = NotifierProvider<RawMessages, List<RawMessage>>(RawMessages.new);
