import 'dart:async';
import 'dart:isolate';

import 'worker/mqtt_worker.dart';
import 'worker/protocol.dart';

// UI side of one worker isolate: spawns it, forwards commands, exposes events
class MqttSession {
  MqttSession._(
    this._isolate,
    this._commands,
    this._events,
    this._exited,
    this._ports,
  );

  final Isolate _isolate;
  final SendPort _commands;
  final StreamController<WorkerEvent> _events;
  final Completer<void> _exited;
  final List<ReceivePort> _ports;
  bool _disposed = false;

  // Worker events, broadcast so several listeners can follow the session
  Stream<WorkerEvent> get events => _events.stream;

  // Completes when the isolate ends, on shutdown or after an uncaught error
  Future<void> get exited => _exited.future;

  // Spawn the worker and wait for its command port
  static Future<MqttSession> start() async {
    final uiPort = ReceivePort();
    final errorPort = ReceivePort();
    final exitPort = ReceivePort();
    final events = StreamController<WorkerEvent>.broadcast();
    final ready = Completer<SendPort>();
    final exited = Completer<void>();

    // Events from the worker: the first one is WorkerReady
    uiPort.listen((message) {
      // Handshake: keep the command port, do not forward
      if (message is WorkerReady) {
        if (!ready.isCompleted) {
          ready.complete(message.commandPort as SendPort);
        }
        return;
      }
      // Everything else goes to the listeners
      if (message is WorkerEvent) {
        events.add(message);
      }
    });

    // Uncaught error inside the isolate
    errorPort.listen((message) {
      final text = message.toString();
      if (!ready.isCompleted) {
        ready.completeError(StateError('Worker failed to start: $text'));
        return;
      }
      events.add(ErrorEvent(ErrorCode.unknown, 'Worker crashed', detail: text));
    });

    // Isolate ended
    exitPort.listen((_) {
      if (!exited.isCompleted) {
        exited.complete();
      }
    });

    final isolate = await Isolate.spawn(
      mqttWorkerMain,
      uiPort.sendPort,
      onError: errorPort.sendPort,
      onExit: exitPort.sendPort,
    );
    final commands = await ready.future.timeout(const Duration(seconds: 5));
    return MqttSession._(
      isolate,
      commands,
      events,
      exited,
      [uiPort, errorPort, exitPort],
    );
  }

  // Send a command to the worker
  void send(WorkerCommand command) {
    // Nothing is sent after dispose
    if (_disposed) {
      return;
    }
    _commands.send(command);
  }

  // Ask the worker to shut down, kill it if it does not exit within 2 s
  Future<void> dispose() async {
    // Idempotent
    if (_disposed) {
      return;
    }
    _disposed = true;
    _commands.send(const ShutdownCommand());
    try {
      await _exited.future.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _isolate.kill(priority: Isolate.immediate);
    }
    for (final port in _ports) {
      port.close();
    }
    await _events.close();
  }
}
