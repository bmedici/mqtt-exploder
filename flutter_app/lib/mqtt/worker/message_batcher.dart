import 'protocol.dart';

// Batches received messages for the UI and coalesces them when the UI falls behind (phase-1 §6.3)
class MessageBatcher {
  MessageBatcher({this.maxBatchSize = 5000, this.maxUnacknowledged = 3});

  // Pending size that triggers an immediate flush
  final int maxBatchSize;

  // Unacknowledged batches that switch the batcher to coalescing
  final int maxUnacknowledged;

  // Normal mode: every message in arrival order
  final List<MqttMessageData> _pending = [];

  // Coalescing mode: only the latest message per topic
  final Map<String, MqttMessageData> _latest = {};

  // Batch ids sent and not yet acknowledged by the UI
  final Set<int> _outstanding = {};

  bool _coalescing = false;
  int _nextBatchId = 0;

  // Messages replaced since the last batch was emitted
  int _droppedSinceBatch = 0;

  // Messages replaced during the current coalescing episode
  int _episodeDropped = 0;

  // Messages replaced during the last finished coalescing episode
  int _lastEpisodeDropped = 0;

  bool get coalescing => _coalescing;

  int get outstandingCount => _outstanding.length;

  // Messages waiting to be sent
  int get pendingCount {
    if (_coalescing) {
      return _latest.length;
    }
    return _pending.length;
  }

  // Messages replaced in the current episode, 0 outside coalescing
  int get episodeCoalesced {
    if (_coalescing) {
      return _episodeDropped;
    }
    return 0;
  }

  // Messages replaced in the last coalescing episode, for the "Back to normal" log line
  int get lastEpisodeCoalesced => _lastEpisodeDropped;

  // Add one message; returns a batch when the size limit triggers a flush
  MessageBatch? add(MqttMessageData message) {
    // Coalescing: keep only the latest message per topic
    if (_coalescing) {
      _keepLatest(message);
      return null;
    }
    _pending.add(message);

    // Size limit reached
    if (_pending.length >= maxBatchSize) {
      return flush();
    }
    return null;
  }

  // Flush buffered messages, called every 100 ms; returns null when there is nothing to send
  MessageBatch? flush() {
    // UI is behind: hold messages back and coalesce
    if (_outstanding.length >= maxUnacknowledged) {
      // Entering only when there is something to hold back
      if (!_coalescing && _pending.isNotEmpty) {
        _enterCoalescing();
      }
      return null;
    }

    // Coalescing ends: send the latest message per topic
    if (_coalescing) {
      final messages = _latest.values.toList();
      _latest.clear();
      _coalescing = false;
      _lastEpisodeDropped = _episodeDropped;
      _episodeDropped = 0;

      // Nothing left to send
      if (messages.isEmpty) {
        return null;
      }
      return _emit(messages);
    }

    // Normal mode: send everything pending
    if (_pending.isEmpty) {
      return null;
    }
    final messages = List<MqttMessageData>.of(_pending);
    _pending.clear();
    return _emit(messages);
  }

  // Acknowledgement from the UI; unknown ids are ignored
  void ack(int batchId) {
    _outstanding.remove(batchId);
  }

  // Switch to coalescing, folding pending messages into the per-topic map
  void _enterCoalescing() {
    _coalescing = true;
    _episodeDropped = 0;
    for (final message in _pending) {
      _keepLatest(message);
    }
    _pending.clear();
  }

  // Keep the newest message of a topic; it carries the count of the ones it replaces
  void _keepLatest(MqttMessageData message) {
    // Topic not held yet
    final held = _latest[message.topic];
    if (held == null) {
      _latest[message.topic] = message;
      return;
    }

    // Topic already held: the held payload is dropped, its arrivals are kept in the count
    _droppedSinceBatch++;
    _episodeDropped++;
    _latest[message.topic] = message.withCount(held.count + message.count);
  }

  // Register a batch as sent and waiting for acknowledgement
  MessageBatch _emit(List<MqttMessageData> messages) {
    _nextBatchId++;
    _outstanding.add(_nextBatchId);
    final dropped = _droppedSinceBatch;
    _droppedSinceBatch = 0;
    return MessageBatch(_nextBatchId, messages, coalescedCount: dropped);
  }
}
