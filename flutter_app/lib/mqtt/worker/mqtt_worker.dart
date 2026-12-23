import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mqtt_client/mqtt_client.dart' as mqtt;
import 'package:mqtt_client/mqtt_server_client.dart' as mqtt;

import 'backoff.dart';
import 'connection_helpers.dart';
import 'error_mapping.dart';
import 'message_batcher.dart';
import 'protocol.dart';
import 'rate_meter.dart';

// Isolate entry point: owns the MQTT client, talks to the UI only through ports (phase-1 §6)
void mqttWorkerMain(SendPort uiPort) {
  final worker = _MqttWorker(uiPort);
  worker.start();
}

class _MqttWorker {
  _MqttWorker(this._uiPort);

  final SendPort _uiPort;
  final ReceivePort _commandPort = ReceivePort();
  final MessageBatcher _batcher = MessageBatcher();
  final RateMeter _rate = RateMeter();
  final ReconnectBackoff _backoff = ReconnectBackoff();

  // Current client and its subscription handles, keyed by topic
  mqtt.MqttServerClient? _client;
  final Map<String, mqtt.Subscription?> _subscriptions = {};
  StreamSubscription<dynamic>? _updatesSub;

  // Bumped on every connect, cancel and disconnect: stale callbacks compare and stop
  int _generation = 0;
  bool _connected = false;
  ConnectRequest? _request;

  Timer? _batchTimer;
  Timer? _statsTimer;
  Timer? _retryTimer;

  // Coalescing state seen by the last log line, to log only transitions
  bool _lastCoalescing = false;

  // Counters of the current connection
  int _messagesTotal = 0;
  final Set<String> _topics = {};

  // Start listening to commands and run the periodic timers
  void start() {
    _commandPort.listen(_handleCommand);
    _uiPort.send(WorkerReady(_commandPort.sendPort));
    _batchTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _onBatchTick());
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) => _onStatsTick());
  }

  // Dispatch one command from the UI
  void _handleCommand(Object? message) {
    // Ignore anything that is not a command
    if (message is! WorkerCommand) {
      return;
    }
    switch (message) {
      case ConnectCommand():
        _connect(message.request);
      case CancelCommand():
        _cancel();
      case DisconnectCommand():
        _disconnect();
      case SubscribeCommand():
        _subscribe(message.topic, message.qos);
      case UnsubscribeCommand():
        _unsubscribe(message.topic);
      case PublishCommand():
        _publish(message);
      case AckBatchCommand():
        _batcher.ack(message.batchId);
      case ShutdownCommand():
        _shutdown();
    }
  }

  // Start a new connection, replacing any previous one
  void _connect(ConnectRequest request) {
    _closeClient();
    _generation++;
    _retryTimer?.cancel();
    _backoff.reset();
    _request = request;
    _emitState(ConnectionPhase.connecting);
    _connectOnce(_generation, request, reconnecting: false);
  }

  // One connection attempt; on failure either report (first attempt) or schedule a retry
  Future<void> _connectOnce(int generation, ConnectRequest request, {required bool reconnecting}) async {
    final error = await _tryConnect(generation, request);

    // Cancelled or replaced while connecting
    if (generation != _generation) {
      return;
    }

    // Connected
    if (error == null) {
      _onConnected();
      return;
    }

    // First attempt failed: report and stop
    if (!reconnecting) {
      _emitError(error);
      _emitState(ConnectionPhase.failed);
      return;
    }

    // Reconnect attempt failed: keep trying
    _log(LogLevel.warning, 'Reconnect failed: ${error.message}', detail: error.detail);
    _scheduleRetry(generation, request);
  }

  // Build a client, connect and subscribe; returns null on success, the mapped error otherwise
  Future<MappedError?> _tryConnect(int generation, ConnectRequest request) async {
    _logOpening(request);

    // Build the client: a rejected certificate or key throws here
    final mqtt.MqttServerClient client;
    try {
      client = _buildClient(request, generation);
    } catch (error) {
      return mapCertificateError(error);
    }
    _client = client;
    try {
      await client.connect(request.username, request.password).timeout(
            const Duration(seconds: connectTimeoutSeconds),
          );
    } catch (error) {
      final returnCode = client.connectionStatus?.returnCode;
      _closeOwnClient(generation, client);
      return mapConnectionError(error, returnCode: returnCode);
    }

    // Cancelled or replaced while connecting: drop this client only
    if (generation != _generation) {
      _closeOwnClient(generation, client);
      return null;
    }

    // Subscribe to the profile topics on every connection
    for (final sub in request.subscriptions) {
      _subscribeTopic(client, sub.topic, sub.qos);
    }

    // Start receiving messages
    _updatesSub?.cancel();
    _updatesSub = client.updates?.listen((batch) => _onUpdates(batch));
    return null;
  }

  // Create the client with TCP, WebSocket or TLS settings from the request
  mqtt.MqttServerClient _buildClient(ConnectRequest request, int generation) {
    final address = buildServerAddress(request);
    final client = mqtt.MqttServerClient.withPort(
      address,
      request.clientId,
      request.port,
      maxConnectionAttempts: 1,
    );
    client.keepAlivePeriod = 60;
    client.setProtocolV311();
    client.connectTimeoutPeriod = connectTimeoutSeconds * 1000;
    client.connectionTimeout = connectTimeoutSeconds * 1000;
    client.autoReconnect = false;

    // WebSocket transport
    if (request.websocket) {
      client.useWebSocket = true;
    }

    // TLS: wss needs the alternate implementation to honour our security context
    if (request.tls) {
      client.securityContext = _securityContext(request);
      if (request.websocket) {
        client.useAlternateWebSocketImplementation = true;
      } else {
        client.secure = true;
      }
    }

    // Accept any certificate when validation is off (Object parameter also matches the library cast)
    if (!request.validateCertificate) {
      client.onBadCertificate = (Object _) => true;
    }

    // Subscription results come back by topic
    client.onSubscribed = (topic) => _onSubscribed(generation, topic);
    client.onSubscribeFail = (topic) => _onSubscribeFail(generation, topic);
    client.onDisconnected = () => _onDisconnected(generation);
    return client;
  }

  // Trusted CA and client identity from the profile
  SecurityContext _securityContext(ConnectRequest request) {
    final context = SecurityContext(withTrustedRoots: true);

    // Extra trusted CA
    final ca = request.caCertificate;
    if (ca != null) {
      context.setTrustedCertificatesBytes(certificateToPem(ca));
    }

    // Client certificate and key
    final certificate = request.clientCertificate;
    if (certificate != null) {
      context.useCertificateChainBytes(certificateToPem(certificate));
    }
    final key = request.clientKey;
    if (key != null) {
      context.usePrivateKeyBytes(key);
    }
    return context;
  }

  // Connection established: reset counters and backoff, announce, start timers
  void _onConnected() {
    _connected = true;
    _backoff.reset();
    _messagesTotal = 0;
    _topics.clear();
    _rate.reset();
    _emitState(ConnectionPhase.connected);
    _log(LogLevel.info, 'Connected');
  }

  // Connection dropped by the broker or the network
  void _onDisconnected(int generation) {
    // Ignore callbacks from a previous connection or from a solicited disconnect
    if (generation != _generation) {
      return;
    }
    if (!_connected) {
      return;
    }
    _connected = false;
    _updatesSub?.cancel();
    _updatesSub = null;
    _log(LogLevel.warning, 'Connection lost (broker or network closed the socket)');
    final request = _request;
    if (request == null) {
      return;
    }
    _scheduleRetry(generation, request);
  }

  // Schedule the next reconnect attempt with backoff
  void _scheduleRetry(int generation, ConnectRequest request) {
    _closeClient();
    final next = _backoff.next();
    _emitState(ConnectionPhase.reconnecting, attempt: next.attempt, nextRetryMs: next.delayMs);
    _log(LogLevel.info, 'Reconnecting in ${next.delayMs ~/ 1000} s (attempt ${next.attempt})');
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(milliseconds: next.delayMs), () {
      // Cancelled meanwhile
      if (generation != _generation) {
        return;
      }
      _connectOnce(generation, request, reconnecting: true);
    });
  }

  // Subscribe one topic; the result arrives later through onSubscribed/onSubscribeFail
  void _subscribeTopic(mqtt.MqttServerClient client, String topic, int qos) {
    final batch = mqtt.BatchSubscription(topic, _qosOf(qos));
    try {
      _subscriptions[topic] = client.subscribeBatch([batch]);
    } catch (error) {
      _log(LogLevel.warning, 'Subscribe failed: $topic', detail: error.toString());
    }
  }

  // UI request to subscribe while connected
  void _subscribe(String topic, int qos) {
    final client = _client;
    if (client == null || !_connected) {
      _log(LogLevel.warning, 'Cannot subscribe to $topic: not connected');
      return;
    }
    _subscribeTopic(client, topic, qos);
  }

  // UI request to unsubscribe
  void _unsubscribe(String topic) {
    final client = _client;
    if (client == null || !_connected) {
      return;
    }
    client.unsubscribe(topic);
    _subscriptions.remove(topic);
    _log(LogLevel.info, 'Unsubscribed from $topic');
  }

  // UI request to publish one message
  void _publish(PublishCommand command) {
    // Only while connected
    final client = _client;
    if (client == null || !_connected) {
      _log(LogLevel.warning, 'Cannot publish to ${command.topic}: not connected');
      return;
    }

    // Copy the payload into the client's buffer type
    final builder = mqtt.MqttClientPayloadBuilder();
    builder.payload!.addAll(command.payload);

    // Send, and report the outcome
    try {
      client.publishMessage(command.topic, _qosOf(command.qos), builder.payload!, retain: command.retain);
      _log(LogLevel.info, 'Published ${command.payload.length} bytes to ${command.topic}');
    } catch (error) {
      _log(LogLevel.error, 'Publish failed: ${command.topic}', detail: error.toString());
    }
  }

  // Broker granted the subscription: report the QoS the broker actually granted
  void _onSubscribed(int generation, String topic) {
    if (generation != _generation) {
      return;
    }
    final granted = _subscriptions[topic]?.qos.index;
    _send(SubscriptionResult(topic, granted: true, grantedQos: granted));
    _log(LogLevel.info, 'Subscribed to $topic', detail: 'granted QoS ${granted ?? 'unknown'}');
  }

  // Broker refused the subscription
  void _onSubscribeFail(int generation, String topic) {
    if (generation != _generation) {
      return;
    }
    _send(SubscriptionResult(topic, granted: false));
    _log(LogLevel.warning, 'Subscription refused: $topic');
  }

  // Received publish packets: count them and hand them to the batcher
  void _onUpdates(List<mqtt.MqttReceivedMessage<mqtt.MqttMessage>> received) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in received) {
      final payload = item.payload;
      if (payload is! mqtt.MqttPublishMessage) {
        continue;
      }
      final header = payload.header;
      final message = MqttMessageData(
        topic: item.topic,
        payload: Uint8List.fromList(payload.payload.message),
        qos: header?.qos.index ?? 0,
        retain: header?.retain ?? false,
        receivedAtMs: now,
      );
      _messagesTotal++;
      _topics.add(item.topic);
      _rate.record(now);
      final batch = _batcher.add(message);
      _syncCoalescing();
      if (batch != null) {
        _send(batch);
      }
    }
  }

  // Flush every 100 ms and log coalescing transitions
  void _onBatchTick() {
    final batch = _batcher.flush();
    _syncCoalescing();
    if (batch != null) {
      _send(batch);
    }
  }

  // Log entering and leaving coalescing mode, once per transition
  void _syncCoalescing() {
    final now = _batcher.coalescing;
    if (now == _lastCoalescing) {
      return;
    }
    _lastCoalescing = now;
    if (now) {
      _log(LogLevel.warning, 'UI is behind: coalescing messages per topic');
      return;
    }
    _log(LogLevel.info, 'Back to normal', detail: '${_batcher.lastEpisodeCoalesced} messages coalesced');
  }

  // Counters for the status bar, once per second
  void _onStatsTick() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _send(
      StatsEvent(
        messagesTotal: _messagesTotal,
        topicCount: _topics.length,
        messagesPerSecond: _rate.perSecond(now),
        coalescing: _batcher.coalescing,
      ),
    );
  }

  // User cancels a connection attempt or an active session
  void _cancel() {
    _generation++;
    _retryTimer?.cancel();
    _log(LogLevel.info, 'Connection cancelled');
    _closeClient();
    _emitState(ConnectionPhase.idle);
  }

  // User disconnects an established session
  void _disconnect() {
    _generation++;
    _retryTimer?.cancel();
    _log(LogLevel.info, 'Disconnect requested');
    _closeClient();
    _emitState(ConnectionPhase.idle);
    _log(LogLevel.info, 'Disconnected');
  }

  // Close the isolate: stop timers, close the socket, exit
  void _shutdown() {
    _generation++;
    _retryTimer?.cancel();
    _batchTimer?.cancel();
    _statsTimer?.cancel();
    _closeClient();
    _commandPort.close();
    Isolate.exit();
  }

  // Close the socket of the current client, ignoring errors on a dead one
  void _closeClient() {
    _connected = false;
    _updatesSub?.cancel();
    _updatesSub = null;
    _subscriptions.clear();
    final client = _client;
    _client = null;
    if (client == null) {
      return;
    }
    try {
      client.disconnect();
    } catch (_) {
      // Already closed by the library
    }
  }

  // Close a client of a given attempt without touching a newer one
  void _closeOwnClient(int generation, mqtt.MqttServerClient client) {
    // Still the current attempt: full close
    if (generation == _generation && identical(_client, client)) {
      _closeClient();
      return;
    }

    // Stale attempt: close its socket only
    try {
      client.disconnect();
    } catch (_) {
      // Already closed by the library
    }
  }

  // Log the target before opening the socket
  void _logOpening(ConnectRequest request) {
    if (request.websocket) {
      _log(LogLevel.info, 'Opening WebSocket to ${request.url}');
      return;
    }
    if (request.tls) {
      _log(LogLevel.info, 'Opening TLS connection to ${request.host}:${request.port}');
      return;
    }
    _log(LogLevel.info, 'Opening TCP socket to ${request.host}:${request.port}');
  }

  // Report a failure of the first attempt
  void _emitError(MappedError error) {
    _send(ErrorEvent(error.code, error.message, detail: error.detail));
    _log(LogLevel.error, error.message, detail: error.detail);
  }

  // Phase change for the UI
  void _emitState(ConnectionPhase phase, {int attempt = 0, int? nextRetryMs}) {
    _send(StateChanged(phase, attempt: attempt, nextRetryMs: nextRetryMs));
  }

  // Activity log line, English text
  void _log(LogLevel level, String message, {String? detail}) {
    final entry = LogEntry(time: DateTime.now(), level: level, message: message, detail: detail);
    _send(LogEvent(entry));
  }

  void _send(WorkerEvent event) {
    _uiPort.send(event);
  }
}

// Map the phase-1 QoS integer to the library enum (0 to 2)
mqtt.MqttQos _qosOf(int qos) {
  switch (qos) {
    case 1:
      return mqtt.MqttQos.atLeastOnce;
    case 2:
      return mqtt.MqttQos.exactlyOnce;
    default:
      return mqtt.MqttQos.atMostOnce;
  }
}
