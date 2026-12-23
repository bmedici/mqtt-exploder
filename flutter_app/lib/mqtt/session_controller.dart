import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connections/model/connection_profile.dart';
import '../shell/activity_log.dart';
import 'mqtt_session.dart';
import 'session_state.dart';
import 'worker/protocol.dart';

// Owns the worker session and turns its events into SessionState (phase-1 §6)
class SessionController extends Notifier<SessionState> {
  // Worker isolate, started on first connect
  MqttSession? _session;
  Future<void>? _starting;
  StreamSubscription<WorkerEvent>? _eventSub;

  // Message batches forwarded to the message list
  final StreamController<MessageBatch> _batches = StreamController<MessageBatch>.broadcast();

  @override
  SessionState build() {
    // Tear the worker down with the provider
    ref.onDispose(_teardown);
    return const SessionState();
  }

  // Batches of received messages, acknowledged as soon as they are forwarded
  Stream<MessageBatch> get batches => _batches.stream;

  // Connect to a profile; ignored with a log line when a session is already running
  Future<void> connect(ConnectionProfile profile) async {
    // Only one session at a time
    if (state.isActive || state.isBusy) {
      ref.read(activityLogProvider.notifier).warning('Already connected: disconnect first');
      return;
    }

    // Reset the view for the new session
    state = SessionState(
      phase: ConnectionPhase.connecting,
      profileId: profile.id,
      profileName: profile.displayName,
      url: profile.url,
      connectingSince: DateTime.now(),
    );
    ref.read(activityLogProvider.notifier).info('Connect requested: ${profile.displayName} (${profile.url})');

    // Start the worker if needed, then send the request
    try {
      await _ensureSession();
    } catch (error) {
      state = state.copyWith(
        phase: ConnectionPhase.failed,
        error: ErrorEvent(ErrorCode.unknown, 'Worker failed to start', detail: error.toString()),
      );
      return;
    }
    _session?.send(ConnectCommand(_buildRequest(profile)));
  }

  // Stop a connection attempt in progress
  void cancel() {
    _session?.send(const CancelCommand());
  }

  // Close an established session, keep the worker alive
  Future<void> disconnect() async {
    _session?.send(const DisconnectCommand());
  }

  // Publish one message on the current session
  void publish(String topic, Uint8List payload, {int qos = 0, bool retain = false}) {
    // Only while connected
    if (!state.isConnected) {
      ref.read(activityLogProvider.notifier).warning('Cannot publish to $topic: not connected');
      return;
    }
    _session?.send(PublishCommand(topic, payload, qos: qos, retain: retain));
  }

  // Stop the worker for good (2 s max), used by the app on exit
  Future<void> shutdown() async {
    final session = _session;
    _session = null;
    await _eventSub?.cancel();
    _eventSub = null;
    if (session != null) {
      await session.dispose();
    }
    state = const SessionState();
  }

  // Start the worker once; concurrent callers share the same start
  Future<void> _ensureSession() async {
    // Already running
    if (_session != null) {
      return;
    }

    // Start in progress
    final pending = _starting;
    if (pending != null) {
      return pending;
    }

    // Spawn and subscribe to the events
    _starting = _startSession();
    try {
      await _starting;
    } finally {
      _starting = null;
    }
  }

  Future<void> _startSession() async {
    final session = await MqttSession.start();
    _session = session;
    _eventSub = session.events.listen(_onEvent);
    session.exited.then((_) => _onWorkerExited(session));
  }

  // Worker ended on its own: report the failure and forget it so the next connect spawns a new one
  void _onWorkerExited(MqttSession session) {
    // Intentional shutdown or already replaced
    if (!identical(_session, session)) {
      return;
    }
    _eventSub?.cancel();
    _eventSub = null;
    _session = null;
    session.dispose();
    ref.read(activityLogProvider.notifier).error('MQTT worker stopped unexpectedly', detail: state.error?.detail);

    // Nothing in progress: keep the current state
    if (!state.isBusy && !state.isActive) {
      return;
    }
    final error = state.error ?? const ErrorEvent(ErrorCode.unknown, 'Worker crashed');
    state = state.copyWith(phase: ConnectionPhase.failed, error: error, clearNextRetryAt: true);
  }

  // Map one worker event to state, batches or the activity log
  void _onEvent(WorkerEvent event) {
    switch (event) {
      case StateChanged change:
        _onStateChanged(change);
      case ErrorEvent error:
        state = state.copyWith(error: error);
      case SubscriptionResult result:
        _onSubscriptionResult(result);
      case MessageBatch batch:
        _onBatch(batch);
      case StatsEvent stats:
        state = state.copyWith(
          messagesTotal: stats.messagesTotal,
          topicCount: stats.topicCount,
          messagesPerSecond: stats.messagesPerSecond,
          coalescing: stats.coalescing,
        );
      case LogEvent log:
        ref.read(activityLogProvider.notifier).add(log.entry);
      case WorkerReady():
        // Handshake already handled by MqttSession
        return;
    }
  }

  // Phase changes and their timestamps
  void _onStateChanged(StateChanged change) {
    final now = DateTime.now();
    switch (change.phase) {
      case ConnectionPhase.connecting:
        state = state.copyWith(phase: ConnectionPhase.connecting, connectingSince: now, clearNextRetryAt: true);
      case ConnectionPhase.connected:
        state = state.copyWith(
          phase: ConnectionPhase.connected,
          connectedSince: now,
          attempt: 0,
          clearNextRetryAt: true,
          clearError: true,
          grantedTopics: const [],
          rejectedTopics: const [],
        );
      case ConnectionPhase.reconnecting:
        _onReconnecting(change, now);
      case ConnectionPhase.failed:
        state = state.copyWith(phase: ConnectionPhase.failed, clearNextRetryAt: true);
      case ConnectionPhase.idle:
        // Keep the last error and profile, drop the live timestamps
        state = SessionState(
          profileId: state.profileId,
          profileName: state.profileName,
          url: state.url,
          error: state.error,
          reconnectCount: state.reconnectCount,
          batchCount: state.batchCount,
        );
    }
  }

  // Reconnect attempt: count the episode on its first attempt, set the next retry time
  void _onReconnecting(StateChanged change, DateTime now) {
    var reconnects = state.reconnectCount;
    if (change.attempt == 1) {
      reconnects++;
    }
    DateTime? retryAt;
    if (change.nextRetryMs != null) {
      retryAt = now.add(Duration(milliseconds: change.nextRetryMs!));
    }
    state = state.copyWith(
      phase: ConnectionPhase.reconnecting,
      attempt: change.attempt,
      nextRetryAt: retryAt,
      clearNextRetryAt: retryAt == null,
      reconnectCount: reconnects,
    );
  }

  // Granted and refused topics, shown in the subscriptions list
  void _onSubscriptionResult(SubscriptionResult result) {
    if (result.granted) {
      state = state.copyWith(grantedTopics: [...state.grantedTopics, result.topic]);
      return;
    }
    state = state.copyWith(rejectedTopics: [...state.rejectedTopics, result.topic]);
  }

  // Forward a batch to the message list, then acknowledge it so the worker keeps sending
  void _onBatch(MessageBatch batch) {
    state = state.copyWith(
      batchCount: state.batchCount + 1,
      lastBatchSize: batch.messages.length,
    );
    _batches.add(batch);
    _session?.send(AckBatchCommand(batch.batchId));
  }

  // Build the worker request from the profile, normalizing empty fields
  ConnectRequest _buildRequest(ConnectionProfile profile) {
    final isWebSocket = profile.protocol == MqttProtocol.ws;
    return ConnectRequest(
      profileName: profile.displayName,
      url: profile.url,
      host: profile.host,
      port: profile.port,
      websocket: isWebSocket,
      tls: profile.tls,
      validateCertificate: profile.validateCertificate,
      clientId: _nonEmpty(profile.clientId) ?? _randomClientId(),
      subscriptions: [for (final sub in profile.subscriptions) (topic: sub.topic, qos: sub.qos)],
      basePath: profile.basePath,
      username: _nonEmpty(profile.username),
      password: _nonEmpty(profile.password),
      caCertificate: profile.caCertificate?.bytes,
      clientCertificate: profile.clientCertificate?.bytes,
      clientKey: profile.clientKey?.bytes,
    );
  }

  // Stop everything when the provider is disposed
  void _teardown() {
    _eventSub?.cancel();
    _eventSub = null;
    final session = _session;
    _session = null;
    session?.dispose();
    _batches.close();
  }
}

// Null for missing or blank text, the value otherwise
String? _nonEmpty(String? value) {
  if (value == null) {
    return null;
  }
  if (value.trim().isEmpty) {
    return null;
  }
  return value;
}

// Client id "mqtt-exploder-" plus 8 random hex characters
String _randomClientId() {
  final random = Random.secure();
  final buffer = StringBuffer('mqtt-exploder-');
  for (var i = 0; i < 8; i++) {
    buffer.write(random.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

final sessionControllerProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
