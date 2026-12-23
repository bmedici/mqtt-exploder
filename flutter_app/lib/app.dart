import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_commands.dart';
import 'connections/state/connections_controller.dart';
import 'connections/ui/connection_home.dart';
import 'debug/raw_messages.dart';
import 'mqtt/session_controller.dart';
import 'mqtt/session_state.dart';
import 'mqtt/worker/protocol.dart';
import 'settings/preferences_dialog.dart';
import 'shell/command_palette.dart';
import 'shell/debug_panel.dart';
import 'shell/layout_state.dart';
import 'shell/main_shell.dart';
import 'shell/placeholders.dart';
import 'shell/status_bar.dart';
import 'theme/app_theme.dart';
import 'tree/topic_tree_controller.dart';
import 'tree/tree_pane.dart';

// Root application: themes follow the system
class MqttExploderApp extends ConsumerWidget {
  const MqttExploderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MQTT Exploder',
      themeMode: ThemeMode.system,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      home: const _HomeShell(),
    );
  }
}

// Home route: macOS menus around the main shell, connection home while no session is open
class _HomeShell extends ConsumerStatefulWidget {
  const _HomeShell();

  @override
  ConsumerState<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<_HomeShell> {
  // ⌘Q, Dock Quit and closing the window all come through here
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    // Load profiles for the connection home
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(connectionsControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // Save everything and close the session before the app ends
  Future<AppExitResponse> _onExitRequested() async {
    await shutdownCleanly(ref);
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    // No session open: the connection home replaces the tree
    final showHome = ref.watch(sessionControllerProvider.select(_showsHome));
    // Window title follows the session's profile
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      updateWindowTitle(next);
    });
    // Keep the raw message buffer alive even while the debug panel is closed
    ref.listen(rawMessagesProvider, (previous, next) {});
    // Keep the topic tree fed whatever is on screen
    ref.listen(topicTreeProvider, (previous, next) {});
    return PlatformMenuBar(
      menus: _menus(context, ref),
      child: Scaffold(
        body: MainShell(
          home: const ConnectionHome(),
          showHome: showHome,
          treeArea: const TreePane(),
          sidePanel: const SidePanelPlaceholder(),
          onOpenPalette: () => showCommandPalette(context, ref),
          statusBar: const StatusBar(),
          logPanel: const DebugPanel(),
        ),
      ),
    );
  }
}

// Menu bar content (phase-1 §3.2)
List<PlatformMenu> _menus(BuildContext context, WidgetRef ref) {
  final layout = ref.read(layoutProvider.notifier);
  return [
    // Application menu
    PlatformMenu(
      label: 'MQTT Exploder',
      menus: [
        PlatformMenuItem(
          label: 'About MQTT Exploder',
          onSelected: () => showAboutDialog(
            context: context,
            applicationName: 'MQTT Exploder',
            applicationVersion: '1.0.0',
          ),
        ),
        PlatformMenuItemGroup(
          members: [
            PlatformMenuItem(
              label: 'Preferences…',
              shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
              onSelected: () => showPreferencesDialog(context),
            ),
          ],
        ),
        const PlatformMenuItemGroup(
          members: [PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hide)],
        ),
        const PlatformMenuItemGroup(
          members: [PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit)],
        ),
      ],
    ),
    // Edit menu: Flutter has no provided items for these, so they run the text intent on the focused field
    PlatformMenu(
      label: 'Edit',
      menus: [
        PlatformMenuItem(
          label: 'Undo',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyZ, meta: true),
          onSelected: () => _editAction(const UndoTextIntent(SelectionChangedCause.keyboard)),
        ),
        PlatformMenuItem(
          label: 'Redo',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true),
          onSelected: () => _editAction(const RedoTextIntent(SelectionChangedCause.keyboard)),
        ),
        PlatformMenuItemGroup(
          members: [
            PlatformMenuItem(
              label: 'Cut',
              shortcut: const SingleActivator(LogicalKeyboardKey.keyX, meta: true),
              onSelected: () => _editAction(CopySelectionTextIntent.cut(SelectionChangedCause.keyboard)),
            ),
            PlatformMenuItem(
              label: 'Copy',
              shortcut: const SingleActivator(LogicalKeyboardKey.keyC, meta: true),
              onSelected: () => _editAction(CopySelectionTextIntent.copy),
            ),
            PlatformMenuItem(
              label: 'Paste',
              shortcut: const SingleActivator(LogicalKeyboardKey.keyV, meta: true),
              onSelected: () => _editAction(const PasteTextIntent(SelectionChangedCause.keyboard)),
            ),
            PlatformMenuItem(
              label: 'Select All',
              shortcut: const SingleActivator(LogicalKeyboardKey.keyA, meta: true),
              onSelected: () => _editAction(const SelectAllTextIntent(SelectionChangedCause.keyboard)),
            ),
          ],
        ),
      ],
    ),
    // View menu: palette and panels
    PlatformMenu(
      label: 'View',
      menus: [
        PlatformMenuItem(
          label: 'Command Palette…',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyK, meta: true),
          onSelected: () => showCommandPalette(context, ref),
        ),
        PlatformMenuItem(
          label: 'Toggle Side Panel',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyS, meta: true, alt: true),
          onSelected: layout.toggleSidePanel,
        ),
        PlatformMenuItem(
          label: 'Activity Log',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyL, meta: true, shift: true),
          onSelected: layout.toggleLog,
        ),
      ],
    ),
    // Connection menu
    PlatformMenu(
      label: 'Connection',
      menus: [
        PlatformMenuItem(
          label: 'Edit Connections…',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyO, meta: true, shift: true),
          onSelected: () => manageConnections(ref, context),
        ),
        PlatformMenuItem(
          label: 'Disconnect',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true),
          onSelected: _disconnectAction(ref),
        ),
      ],
    ),
    // Window menu
    const PlatformMenu(
      label: 'Window',
      menus: [
        PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
        PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
      ],
    ),
  ];
}

// Home shows when idle, failed, or during a first attempt never connected yet (spec 02-connections §5)
bool _showsHome(SessionState session) {
  // Idle or failed: no session to show
  if (session.phase == ConnectionPhase.idle || session.phase == ConnectionPhase.failed) {
    return true;
  }
  // First attempt: nothing received yet
  if (session.phase == ConnectionPhase.connecting && session.connectedSince == null) {
    return true;
  }
  return false;
}

// Disconnect is enabled only while a session is active
VoidCallback? _disconnectAction(WidgetRef ref) {
  // Not connected: item disabled
  if (!canDisconnect(ref)) {
    return null;
  }
  return () => disconnect(ref);
}

// Run a text editing intent on the focused field
void _editAction(Intent intent) {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  // Nothing focused: nothing to edit
  if (focusContext == null) {
    return;
  }
  Actions.maybeInvoke(focusContext, intent);
}
