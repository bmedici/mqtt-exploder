import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/mqtt/worker/message_batcher.dart';
import 'package:mqtt_exploder/mqtt/worker/protocol.dart';

// Build a message on a topic with a sequence payload
MqttMessageData msg(String topic, [int seq = 0]) {
  return MqttMessageData(
    topic: topic,
    payload: Uint8List.fromList([seq]),
    qos: 0,
    retain: false,
    receivedAtMs: 0,
  );
}

void main() {
  group('MessageBatcher flush', () {
    // Size limit returns a batch right away
    test('size flush at maxBatchSize returns a batch', () {
      final batcher = MessageBatcher(maxBatchSize: 3);
      expect(batcher.add(msg('a')), isNull);
      expect(batcher.add(msg('b')), isNull);
      final batch = batcher.add(msg('c'));
      expect(batch, isNotNull);
      expect(batch!.messages.length, 3);
      expect(batch.coalescedCount, 0);
    });

    // Timer tick sends what is pending, nothing when empty
    test('manual flush sends pending messages and returns null when empty', () {
      final batcher = MessageBatcher();
      expect(batcher.flush(), isNull);
      batcher.add(msg('a'));
      batcher.add(msg('b'));
      final batch = batcher.flush();
      expect(batch?.messages.map((m) => m.topic).toList(), ['a', 'b']);
      expect(batcher.flush(), isNull);
    });

    // Batch ids increase and each batch waits for its ack
    test('every batch is outstanding until acknowledged', () {
      final batcher = MessageBatcher();
      batcher.add(msg('a'));
      final first = batcher.flush();
      batcher.add(msg('b'));
      final second = batcher.flush();
      expect(second!.batchId, first!.batchId + 1);
      expect(batcher.outstandingCount, 2);
      batcher.ack(first.batchId);
      batcher.ack(second.batchId);
      expect(batcher.outstandingCount, 0);
    });
  });

  group('MessageBatcher coalescing', () {
    // Three unacknowledged batches: the UI is behind
    test('enters coalescing when three batches are unacknowledged', () {
      final batcher = MessageBatcher();
      for (var i = 0; i < 3; i++) {
        batcher.add(msg('t$i'));
        batcher.flush();
      }
      expect(batcher.coalescing, isFalse);
      batcher.add(msg('late'));
      expect(batcher.flush(), isNull);
      expect(batcher.coalescing, isTrue);
    });

    // Only the latest message per topic is kept, the replaced ones are counted
    test('keeps the latest per topic and counts replacements', () {
      final batcher = MessageBatcher();
      for (var i = 0; i < 3; i++) {
        batcher.add(msg('t$i'));
        batcher.flush();
      }
      batcher.flush();
      batcher.add(msg('x', 1));
      batcher.add(msg('x', 2));
      batcher.add(msg('y', 1));
      batcher.flush();
      expect(batcher.coalescing, isTrue);
      expect(batcher.pendingCount, 2);
      expect(batcher.episodeCoalesced, 1);

      // Ack one batch: the UI catches up and coalescing ends
      batcher.ack(1);
      final batch = batcher.flush();
      expect(batcher.coalescing, isFalse);
      expect(batch, isNotNull);
      expect(batch!.messages.length, 2);
      final x = batch.messages.firstWhere((m) => m.topic == 'x');
      expect(x.payload.first, 2);
      // The kept message still counts every arrival of its topic
      expect(x.count, 2);
      expect(batch.messages.firstWhere((m) => m.topic == 'y').count, 1);
      expect(batch.coalescedCount, 1);
      expect(batcher.lastEpisodeCoalesced, 1);
    });

    // Memory stays bounded by the number of topics, not by the message count
    test('memory is bounded by distinct topics while coalescing', () {
      final batcher = MessageBatcher(maxBatchSize: 5000);
      for (var i = 0; i < 3; i++) {
        batcher.add(msg('t$i'));
        batcher.flush();
      }
      batcher.flush();
      for (var i = 0; i < 20000; i++) {
        batcher.add(msg('topic${i % 10}', i));
      }
      batcher.flush();
      expect(batcher.coalescing, isTrue);
      expect(batcher.pendingCount, 10);
      expect(batcher.episodeCoalesced, 19990);
    });

    // Leaving coalescing sends the held latest messages, then nothing more
    test('leaving coalescing sends the held messages once', () {
      final batcher = MessageBatcher();
      for (var i = 0; i < 3; i++) {
        batcher.add(msg('t$i'));
        batcher.flush();
      }
      batcher.add(msg('late'));
      batcher.flush();
      expect(batcher.coalescing, isTrue);
      batcher.ack(1);
      final batch = batcher.flush();
      expect(batch, isNotNull);
      expect(batcher.coalescing, isFalse);
      expect(batcher.flush(), isNull);
    });
  });
}
