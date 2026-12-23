import 'dart:typed_data';

// Messages exchanged between the UI isolate and the MQTT worker isolate (phase-1 §6.3).
// Only plain data: everything here must be sendable through a SendPort.

// ─── Shared types ───────────────────────────────────────────────

// Connection life cycle (phase-1 §6.1)
enum ConnectionPhase { idle, connecting, connected, reconnecting, failed }

// Activity log severity
enum LogLevel { info, warning, error }

// One activity log line (phase-1 §3.6)
class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.message,
    this.detail,
  });

  final DateTime time;
  final LogLevel level;
  final String message;
  final String? detail;
}

// Readable error categories (phase-1 §6.2)
enum ErrorCode {
  hostNotFound,
  connectionRefused,
  notAuthorized,
  badCredentials,
  tlsHandshake,
  timeout,
  protocol,
  unknown,
}

// Fully resolved connection parameters, secrets included
class ConnectRequest {
  const ConnectRequest({
    required this.profileName,
    required this.url,
    required this.host,
    required this.port,
    required this.websocket,
    required this.tls,
    required this.validateCertificate,
    required this.clientId,
    required this.subscriptions,
    this.basePath,
    this.username,
    this.password,
    this.caCertificate,
    this.clientCertificate,
    this.clientKey,
  });

  final String profileName;
  final String url;
  final String host;
  final int port;
  final bool websocket;
  final bool tls;
  final bool validateCertificate;
  final String clientId;
  final List<({String topic, int qos})> subscriptions;
  final String? basePath;
  final String? username;
  final String? password;
  final Uint8List? caCertificate;
  final Uint8List? clientCertificate;
  final Uint8List? clientKey;
}

// One received message
class MqttMessageData {
  const MqttMessageData({
    required this.topic,
    required this.payload,
    required this.qos,
    required this.retain,
    required this.receivedAtMs,
    this.count = 1,
  });

  final String topic;
  final Uint8List payload;
  final int qos;
  final bool retain;
  final int receivedAtMs;

  // Messages this entry stands for: above 1 when coalescing kept only the latest of the topic
  final int count;

  // Same message standing for more arrivals
  MqttMessageData withCount(int value) {
    return MqttMessageData(
      topic: topic,
      payload: payload,
      qos: qos,
      retain: retain,
      receivedAtMs: receivedAtMs,
      count: value,
    );
  }
}

// ─── Commands: UI → worker ──────────────────────────────────────

sealed class WorkerCommand {
  const WorkerCommand();
}

class ConnectCommand extends WorkerCommand {
  const ConnectCommand(this.request);
  final ConnectRequest request;
}

class CancelCommand extends WorkerCommand {
  const CancelCommand();
}

class DisconnectCommand extends WorkerCommand {
  const DisconnectCommand();
}

class SubscribeCommand extends WorkerCommand {
  const SubscribeCommand(this.topic, this.qos);
  final String topic;
  final int qos;
}

class UnsubscribeCommand extends WorkerCommand {
  const UnsubscribeCommand(this.topic);
  final String topic;
}

class PublishCommand extends WorkerCommand {
  const PublishCommand(this.topic, this.payload, {this.qos = 0, this.retain = false});
  final String topic;
  final Uint8List payload;
  final int qos;
  final bool retain;
}

// UI has processed a batch: back-pressure acknowledgement
class AckBatchCommand extends WorkerCommand {
  const AckBatchCommand(this.batchId);
  final int batchId;
}

class ShutdownCommand extends WorkerCommand {
  const ShutdownCommand();
}

// ─── Events: worker → UI ────────────────────────────────────────

sealed class WorkerEvent {
  const WorkerEvent();
}

// First event sent by the worker: the port to send commands to (Object to stay sendable)
class WorkerReady extends WorkerEvent {
  const WorkerReady(this.commandPort);
  final Object commandPort;
}

class StateChanged extends WorkerEvent {
  const StateChanged(this.phase, {this.attempt = 0, this.nextRetryMs});
  final ConnectionPhase phase;

  // Reconnect attempt number (0 when not reconnecting)
  final int attempt;

  // Delay before the next reconnect attempt, when waiting
  final int? nextRetryMs;
}

class ErrorEvent extends WorkerEvent {
  const ErrorEvent(this.code, this.message, {this.detail});
  final ErrorCode code;
  final String message;
  final String? detail;
}

class SubscriptionResult extends WorkerEvent {
  const SubscriptionResult(this.topic, {required this.granted, this.grantedQos});
  final String topic;
  final bool granted;
  final int? grantedQos;
}

class MessageBatch extends WorkerEvent {
  const MessageBatch(this.batchId, this.messages, {this.coalescedCount = 0});
  final int batchId;
  final List<MqttMessageData> messages;

  // Messages dropped because only the latest per topic was kept
  final int coalescedCount;
}

class StatsEvent extends WorkerEvent {
  const StatsEvent({
    required this.messagesTotal,
    required this.topicCount,
    required this.messagesPerSecond,
    required this.coalescing,
  });
  final int messagesTotal;
  final int topicCount;
  final double messagesPerSecond;
  final bool coalescing;
}

class LogEvent extends WorkerEvent {
  const LogEvent(this.entry);
  final LogEntry entry;
}
