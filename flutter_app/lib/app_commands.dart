import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'connections/state/connections_controller.dart';
import 'connections/ui/connection_dialog.dart';
import 'mqtt/session_controller.dart';
import 'mqtt/session_state.dart';
import 'shell/layout_state.dart';

// Guards against stacking two connection dialogs
bool _connectionDialogOpen = false;

// Opens the connections window (Connection menu, ⌘K)
Future<void> manageConnections(WidgetRef ref, BuildContext context) async {
  // Already on screen
  if (_connectionDialogOpen) {
    return;
  }
  _connectionDialogOpen = true;
  try {
    await showConnectionDialog(context);
  } finally {
    _connectionDialogOpen = false;
  }
}

// Disconnects the active session, or cancels an attempt in progress (Connection menu, ⌘⇧D)
void disconnect(WidgetRef ref) {
  final session = ref.read(sessionControllerProvider);
  final controller = ref.read(sessionControllerProvider.notifier);
  // Attempt in progress: stop it
  if (session.isBusy) {
    controller.cancel();
    return;
  }
  controller.disconnect();
}

// True while a session is active or being opened; enables the Disconnect menu item
bool canDisconnect(WidgetRef ref) {
  final session = ref.read(sessionControllerProvider);
  return session.isActive || session.isBusy;
}

// Label of the disconnect button for a session state
String disconnectLabel(SessionState session) {
  // Attempt in progress
  if (session.isBusy) {
    return 'Cancel';
  }
  return 'Disconnect';
}

// Window title: app name, then the session's profile while one is open
void updateWindowTitle(SessionState session) {
  final window = WindowManager.instance.getCurrent();
  // No native window
  if (window == null) {
    return;
  }
  String title = 'MQTT Exploder';
  // Session open or opening: show its profile
  if ((session.isActive || session.isBusy) && session.profileName != null) {
    title = 'MQTT Exploder — ${session.profileName}';
  }
  window.title = title;
}

// Longest wait for the MQTT session to close on exit
const Duration _sessionShutdownTimeout = Duration(seconds: 2);

// Exit sequence: window bounds and layout, pending profile edits, then the MQTT session
Future<void> shutdownCleanly(WidgetRef ref) async {
  final layout = ref.read(layoutProvider.notifier);
  // Current bounds, in case the last move is still in its debounce
  final window = WindowManager.instance.getCurrent();
  if (window != null) {
    layout.setWindowBounds(window.bounds.toRect());
  }
  await layout.saveNow();
  await ref.read(connectionsControllerProvider.notifier).flush();
  // Disconnect and stop the worker, without blocking the exit
  try {
    await ref.read(sessionControllerProvider.notifier).shutdown().timeout(_sessionShutdownTimeout);
  } catch (_) {
    // Timed out: the process ends anyway
  }
}
